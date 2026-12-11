import assert from "node:assert/strict";
import { test } from "node:test";
import { normalizeArabic, searchTerms } from "../src/lib/arabic.ts";
import { makeWorld } from "./helpers.ts";

// Placeholder reference rows written for the test (not Quran or hadith text).
async function seed(w: Awaited<ReturnType<typeof makeWorld>>) {
  const add = w.db.raw.prepare("INSERT INTO ref_ayah (surah, ayah, text, text_normalized) VALUES (?, ?, ?, ?)");
  add.run(1, 1, "نَصُّ ٱلِاخْتِبَارِ الأَوَّلُ", normalizeArabic("نَصُّ ٱلِاخْتِبَارِ الأَوَّلُ"));
  add.run(1, 2, "سَطْرُ الصَّلَاةِ الثَّانِي", normalizeArabic("سَطْرُ الصَّلَاةِ الثَّانِي"));
  w.db.raw.exec("INSERT INTO ref_ayah_fts(ref_ayah_fts) VALUES('rebuild')");
  w.db.raw.prepare("INSERT INTO ref_hadith (id, language, title, text, text_normalized, grade, attribution) VALUES (?, ?, ?, ?, ?, ?, ?)")
    .run(42, "ar", "عنوان", "نص حديث للاختبار عن الصلاة", normalizeArabic("نص حديث للاختبار عن الصلاة"), "صحيح", "اختبار");
}

async function enable(w: Awaited<ReturnType<typeof makeWorld>>) {
  await w.call("PUT", "/admin/api/flags/assistant", { as: "owner@test", body: { enabled: true } });
}

async function token(w: Awaited<ReturnType<typeof makeWorld>>) {
  return (await (await w.call("POST", "/v1/assistant/token", { body: {} })).json()).token as string;
}

test("normalizer and search terms", () => {
  assert.equal(normalizeArabic("إِنَّ ٱللَّهَ"), "ان الله");
  assert.equal(normalizeArabic("مُوسَىٰ"), "موسي");
  assert.equal(normalizeArabic("رَحْمَةٌ"), "رحمه");
  assert.deepEqual(searchTerms("ما فضل الصلاة؟"), ["فضل", "الصلاه"]);
});

test("the assistant is off until its flag is on", async () => {
  const w = await makeWorld();
  const r = await w.call("POST", "/v1/assistant/ask", { body: { question: "x", language: "ar" } });
  assert.equal((await r.json()).error, "assistant_disabled");
});

test("a token is required", async () => {
  const w = await makeWorld();
  await enable(w);
  const r = await w.call("POST", "/v1/assistant/ask", { body: { question: "x" }, headers: { Authorization: "Bearer nope" } });
  assert.equal(r.status, 401);
});

test("citations are replaced with stored text and unverifiable ones are dropped", async () => {
  const w = await makeWorld();
  await seed(w);
  await enable(w);
  const t = await token(w);
  w.ai.reply = JSON.stringify({
    explanation: "شرح مختصر",
    refused: false,
    citations: [
      { kind: "quran", reference: "1:1-2" },
      { kind: "quran", reference: "99:999" },
      { kind: "hadith", reference: "42" },
      { kind: "hadith", reference: "7" },
      { kind: "quran", reference: "not a ref" },
    ],
  });
  const r = await w.call("POST", "/v1/assistant/ask", { body: { question: "ما فضل الصلاة؟", language: "ar" },
    headers: { Authorization: `Bearer ${t}` } });
  assert.equal(r.status, 200);
  const a = await r.json();
  assert.equal(a.explanation, "شرح مختصر");
  assert.equal(a.refused, false);
  assert.ok(a.notice.length > 0);
  assert.deepEqual(a.citations.map((c: { reference: string }) => c.reference), ["1:1-2", "42"]);
  assert.equal(a.citations[0].text, "نَصُّ ٱلِاخْتِبَارِ الأَوَّلُ سَطْرُ الصَّلَاةِ الثَّانِي");
  assert.equal(a.citations[1].grade, "صحيح");
  assert.ok(a.citations.every((c: { verified: boolean }) => c.verified));
  // Retrieval found the matching sources and passed them to the model.
  assert.match(w.ai.calls[0], /\[quran 1:2\]/);
  assert.match(w.ai.calls[0], /\[hadith 42\]/);
});

test("a declined answer comes back as refused", async () => {
  const w = await makeWorld();
  await enable(w);
  const t = await token(w);
  w.ai.reply = null;
  const a = await (await w.call("POST", "/v1/assistant/ask", { body: { question: "سؤال" }, headers: { Authorization: `Bearer ${t}` } })).json();
  assert.equal(a.refused, true);
  assert.deepEqual(a.citations, []);
});

test("questions are rate limited per token", async () => {
  const w = await makeWorld();
  await enable(w);
  const t = await token(w);
  w.ai.reply = JSON.stringify({ explanation: "x", refused: false, citations: [] });
  let last = 0;
  for (let i = 0; i < 21; i++) {
    last = (await w.call("POST", "/v1/assistant/ask", { body: { question: "سؤال" }, headers: { Authorization: `Bearer ${t}` } })).status;
  }
  assert.equal(last, 429);
});
