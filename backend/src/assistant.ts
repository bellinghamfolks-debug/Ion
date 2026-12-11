import type { AIClient, Env } from "./env.ts";
import { remoteConfig } from "./content.ts";
import { searchTerms } from "./lib/arabic.ts";
import { HttpError, isoDate, readJson, requireString, sha256Hex } from "./lib/http.ts";
import { clientKey, rateLimit } from "./lib/ratelimit.ts";
import { countUsage } from "./lib/usage.ts";

export interface Citation {
  kind: "quran" | "hadith"; reference: string; source: string;
  text: string | null; grade: string | null; verified: boolean;
}
export interface Answer { explanation: string; citations: Citation[]; notice: string | null; refused: boolean }

const NOTICE = {
  ar: "هذا شرح مولَّد آليًا من مصادر موثقة، وليس فتوى. للأحكام الخاصة بحالتك اسأل أهل العلم.",
  en: "This is an AI-generated explanation based on verified sources, not a fatwa. For rulings on your own situation, ask a qualified scholar.",
};

export const ANSWER_SCHEMA = {
  type: "object",
  additionalProperties: false,
  required: ["explanation", "citations", "refused"],
  properties: {
    explanation: { type: "string" },
    refused: { type: "boolean" },
    citations: {
      type: "array",
      items: {
        type: "object",
        additionalProperties: false,
        required: ["kind", "reference"],
        properties: {
          kind: { type: "string", enum: ["quran", "hadith"] },
          reference: { type: "string" },
        },
      },
    },
  },
} as const;

export function systemPrompt(language: "ar" | "en"): string {
  return [
    "You explain Islamic topics for users of a prayer app. You are not a mufti and you don't issue fatwas.",
    "Use only the numbered sources given in the user message. Each source is a Quran ayah (reference like 2:255)",
    "or a hadith from HadeethEnc.com (reference is its numeric id).",
    "Rules:",
    "- Never quote Quran or hadith text in your explanation; cite it by reference in `citations` and the app shows the verified text.",
    "- Never cite or mention a hadith, narration or scholar's statement that isn't in the given sources.",
    "- If the sources don't answer the question, say so plainly and keep the explanation short.",
    "- If the question asks for a ruling on the user's personal situation (divorce, inheritance shares, oaths, medical or legal cases),",
    "  or for a disputed ruling, set refused to true and explain briefly that a qualified scholar should be asked.",
    "- Mention where scholars differ instead of picking a side, when the sources show a difference.",
    `- Write the explanation in ${language === "ar" ? "Arabic" : "English"}, in plain language, at most 180 words.`,
    "Return JSON matching the schema.",
  ].join("\n");
}

interface Retrieved { ayahs: { surah: number; ayah: number; text: string }[]; hadith: { id: number; title: string; text: string; grade: string }[] }

export async function retrieve(env: Env, question: string, language: "ar" | "en"): Promise<Retrieved> {
  const terms = searchTerms(question);
  if (terms.length === 0) return { ayahs: [], hadith: [] };
  const match = terms.map((t) => `"${t.replace(/"/g, "")}"*`).join(" OR ");
  const ayahs = await env.DB.prepare(`
    SELECT a.surah, a.ayah, a.text FROM ref_ayah_fts f JOIN ref_ayah a ON a.rowid = f.rowid
    WHERE ref_ayah_fts MATCH ? ORDER BY rank LIMIT 8`).bind(match).all<{ surah: number; ayah: number; text: string }>();
  const like = terms.slice(0, 4);
  const where = like.map(() => "text_normalized LIKE ?").join(" OR ");
  const hadith = await env.DB.prepare(
    `SELECT id, title, text, grade FROM ref_hadith WHERE language = ? AND (${where}) LIMIT 5`,
  ).bind(language, ...like.map((t) => `%${t}%`)).all<{ id: number; title: string; text: string; grade: string }>();
  return { ayahs: ayahs.results, hadith: hadith.results };
}

export function userPrompt(question: string, r: Retrieved): string {
  const lines = ["Question:", question, "", "Sources:"];
  r.ayahs.forEach((a) => lines.push(`[quran ${a.surah}:${a.ayah}] ${a.text}`));
  r.hadith.forEach((h) => lines.push(`[hadith ${h.id}] (${h.grade}) ${h.title}: ${h.text}`));
  if (r.ayahs.length === 0 && r.hadith.length === 0) lines.push("(none found)");
  return lines.join("\n");
}

/** Replaces every citation with text from the reference tables; drops anything that can't be verified. */
export async function verifyCitations(env: Env, raw: unknown, language: "ar" | "en"): Promise<Citation[]> {
  if (!Array.isArray(raw)) return [];
  const out: Citation[] = [];
  const seen = new Set<string>();
  for (const c of raw.slice(0, 8)) {
    if (!c || typeof c !== "object") continue;
    const kind = (c as { kind?: unknown }).kind;
    const reference = String((c as { reference?: unknown }).reference ?? "").trim();
    if (seen.has(`${kind}:${reference}`)) continue;
    seen.add(`${kind}:${reference}`);
    if (kind === "quran") {
      const m = /^(\d{1,3}):(\d{1,3})(?:-(\d{1,3}))?$/.exec(reference);
      if (!m) continue;
      const surah = +m[1], from = +m[2], to = m[3] ? +m[3] : from;
      if (surah < 1 || surah > 114 || to < from || to - from > 20) continue;
      const rows = await env.DB.prepare("SELECT ayah, text FROM ref_ayah WHERE surah = ? AND ayah BETWEEN ? AND ? ORDER BY ayah")
        .bind(surah, from, to).all<{ ayah: number; text: string }>();
      if (rows.results.length !== to - from + 1) continue;
      out.push({ kind: "quran", reference, source: "Tanzil", text: rows.results.map((r) => r.text).join(" "),
        grade: null, verified: true });
    } else if (kind === "hadith") {
      if (!/^\d{1,7}$/.test(reference)) continue;
      const row = await env.DB.prepare(
        "SELECT text, grade, language FROM ref_hadith WHERE id = ? AND language IN (?, 'ar') ORDER BY language = ? DESC LIMIT 1",
      ).bind(+reference, language, language).first<{ text: string; grade: string }>();
      if (!row) continue;
      out.push({ kind: "hadith", reference, source: "HadeethEnc.com", text: row.text, grade: row.grade, verified: true });
    }
  }
  return out;
}

export async function issueToken(request: Request, env: Env, now: Date): Promise<Response> {
  await rateLimit(env.DB, `token:${await clientKey(request, env.IP_HASH_SALT)}`, 10, 86_400, now);
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  const token = [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
  await env.DB.prepare("INSERT INTO assistant_tokens (token_hash, created_at) VALUES (?, ?)")
    .bind(await sha256Hex(token), isoDate(now)).run();
  return Response.json({ token });
}

export async function ask(request: Request, env: Env, ai: AIClient | null | undefined, now: Date): Promise<Answer> {
  const config = await remoteConfig(env);
  if (!config.flags.assistant?.enabled) throw new HttpError(503, "assistant_disabled");
  if (!ai) throw new HttpError(503, "assistant_unavailable");

  const auth = request.headers.get("Authorization") ?? "";
  const token = auth.startsWith("Bearer ") ? auth.slice(7).trim() : "";
  if (!/^[0-9a-f]{64}$/.test(token)) throw new HttpError(401, "invalid_token");
  const tokenHash = await sha256Hex(token);
  const row = await env.DB.prepare("SELECT disabled FROM assistant_tokens WHERE token_hash = ?").bind(tokenHash).first<{ disabled: number }>();
  if (!row || row.disabled) throw new HttpError(401, "invalid_token");

  await rateLimit(env.DB, `ask:h:${tokenHash.slice(0, 24)}`, 20, 3600, now);
  await rateLimit(env.DB, `ask:d:${tokenHash.slice(0, 24)}`, 60, 86_400, now);
  await rateLimit(env.DB, `ask:ip:${await clientKey(request, env.IP_HASH_SALT)}`, 150, 86_400, now);

  const body = await readJson(request, 8 * 1024);
  const question = requireString(body, "question", 800).trim();
  const language: "ar" | "en" = body.language === "en" ? "en" : "ar";
  await env.DB.prepare("UPDATE assistant_tokens SET last_used_at = ? WHERE token_hash = ?").bind(isoDate(now), tokenHash).run();
  await countUsage(env.DB, "assistant.ask", now);

  const sources = await retrieve(env, question, language);
  const reply = await ai.complete(systemPrompt(language), userPrompt(question, sources), ANSWER_SCHEMA);
  if (reply === null) {
    return { explanation: "", citations: [], notice: NOTICE[language], refused: true };
  }
  let parsed: { explanation?: unknown; citations?: unknown; refused?: unknown };
  try {
    parsed = JSON.parse(reply);
  } catch {
    throw new HttpError(502, "assistant_bad_reply");
  }
  const explanation = typeof parsed.explanation === "string" ? parsed.explanation.slice(0, 4000) : "";
  return {
    explanation,
    citations: await verifyCitations(env, parsed.citations, language),
    notice: NOTICE[language],
    refused: parsed.refused === true,
  };
}
