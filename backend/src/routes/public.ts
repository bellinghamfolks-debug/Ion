import type { Deps, Env } from "../env.ts";
import { ask, issueToken } from "../assistant.ts";
import { latestManifest, remoteConfig } from "../content.ts";
import { HttpError, isoDate, json, readJson, requireString } from "../lib/http.ts";
import { clientKey, rateLimit } from "../lib/ratelimit.ts";
import { countUsage } from "../lib/usage.ts";

export async function handlePublic(request: Request, env: Env, url: URL, deps: Deps): Promise<Response | null> {
  const now = deps.now?.() ?? new Date();
  const path = url.pathname;
  const method = request.method;

  if (path === "/health" && method === "GET") return json({ ok: true });

  if (path === "/v1/config" && method === "GET") {
    await countUsage(env.DB, "config.fetch", now);
    return json(await remoteConfig(env), 200, { "Cache-Control": "public, max-age=300" });
  }

  if (path === "/v1/announcements" && method === "GET") {
    const nowIso = isoDate(now);
    const { results } = await env.DB.prepare(`
      SELECT id, title_ar, title_en, body_ar, body_en, published_at, expires_at FROM announcements
      WHERE status = 'published' AND published_at <= ? AND (expires_at IS NULL OR expires_at > ?)
      ORDER BY published_at DESC LIMIT 20`).bind(nowIso, nowIso).all<Record<string, string | null>>();
    return json(results.map((r) => ({
      id: r.id, titleAr: r.title_ar, titleEn: r.title_en, bodyAr: r.body_ar, bodyEn: r.body_en,
      publishedAt: r.published_at, expiresAt: r.expires_at,
    })), 200, { "Cache-Control": "public, max-age=600" });
  }

  if (path === "/v1/content/manifest" && method === "GET") {
    const manifest = await latestManifest(env);
    if (!manifest) throw new HttpError(404, "no_manifest", "Nothing has been published yet");
    return json(manifest, 200, { "Cache-Control": "public, max-age=600" });
  }

  if (path.startsWith("/v1/content/files/") && method === "GET") {
    const key = decodeURIComponent(path.slice("/v1/content/files/".length));
    // Only files of published versions are served, never drafts awaiting review.
    const published = await env.DB.prepare("SELECT 1 AS ok FROM content_versions WHERE r2_key = ? AND status IN ('published','archived')")
      .bind(key).first();
    if (!published) throw new HttpError(404, "not_found");
    const object = await env.CONTENT.get(key);
    if (!object) throw new HttpError(404, "not_found");
    await countUsage(env.DB, "content.download", now);
    return new Response(object.body, {
      headers: { "Content-Type": "application/octet-stream", "Content-Length": String(object.size),
        "Cache-Control": "public, max-age=31536000, immutable", ...(object.httpEtag ? { ETag: object.httpEtag } : {}) },
    });
  }

  if (path === "/v1/diagnostics" && method === "POST") {
    await rateLimit(env.DB, `diag:${await clientKey(request, env.IP_HASH_SALT)}`, 30, 3600, now);
    const body = await readJson(request, 256 * 1024);
    await env.DB.prepare("INSERT INTO diagnostics (received_at, app_version, os, kind, report) VALUES (?, ?, ?, ?, ?)")
      .bind(isoDate(now), requireString(body, "appVersion", 32), requireString(body, "os", 128),
        requireString(body, "kind", 64), requireString(body, "report", 200_000)).run();
    return json({ ok: true });
  }

  if (path === "/v1/assistant/token" && method === "POST") return issueToken(request, env, now);

  if (path === "/v1/assistant/ask" && method === "POST") {
    return json(await ask(request, env, deps.ai, now));
  }

  return null;
}
