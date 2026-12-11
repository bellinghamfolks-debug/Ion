import assert from "node:assert/strict";
import { test } from "node:test";
import { fromBase64, sha256Hex } from "../src/lib/http.ts";
import { makeWorld } from "./helpers.ts";

const file = new TextEncoder().encode(JSON.stringify({ version: 2, categories: [] }));

async function createItem(w: Awaited<ReturnType<typeof makeWorld>>) {
  const r = await w.call("POST", "/admin/api/items", { as: "editor@test",
    body: { key: "adhkar.json", kind: "json", title: "Adhkar", license: "Hisn al-Muslim references" } });
  assert.equal(r.status, 201);
  return (await r.json()).id as string;
}

test("sign-in is required and only listed admins get in", async () => {
  const w = await makeWorld();
  assert.equal((await w.call("GET", "/admin/api/me")).status, 401);
  assert.equal((await w.call("GET", "/admin/api/me", { as: "stranger@test" })).status, 403);
  const me = await (await w.call("GET", "/admin/api/me", { as: "viewer@test" })).json();
  assert.deepEqual(me.permissions, ["read"]);
});

test("cross-site writes are refused", async () => {
  const w = await makeWorld();
  const r = await w.call("POST", "/admin/api/items", { as: "editor@test", headers: { Origin: "https://evil.test" },
    body: { key: "a.json", kind: "json", title: "A" } });
  assert.equal(r.status, 403);
});

test("content goes draft, review by someone else, publish, then a signed manifest the app can verify", async () => {
  const w = await makeWorld();
  const itemId = await createItem(w);
  assert.equal((await w.call("PUT", `/admin/api/items/${itemId}/versions`, { as: "viewer@test", raw: file })).status, 403);
  const up = await w.call("PUT", `/admin/api/items/${itemId}/versions`, { as: "editor@test", raw: file, headers: { "X-Notes": "first" } });
  assert.equal(up.status, 201);
  const { id: versionId, version, sha256 } = await up.json();
  assert.equal(version, 1);
  assert.equal(sha256, await sha256Hex(file));

  // Drafts are never downloadable.
  const r2Key = [...w.r2.objects.keys()][0];
  assert.equal((await w.call("GET", `/v1/content/files/${r2Key}`)).status, 404);

  assert.equal((await w.call("POST", `/admin/api/versions/${versionId}/approve`, { as: "reviewer@test", body: {} })).status, 409);
  assert.equal((await w.call("POST", `/admin/api/versions/${versionId}/submit`, { as: "editor@test" })).status, 200);
  assert.equal((await w.call("POST", `/admin/api/versions/${versionId}/approve`, { as: "editor@test", body: {} })).status, 403);
  assert.equal((await w.call("POST", `/admin/api/versions/${versionId}/publish`, { as: "reviewer@test" })).status, 409);
  assert.equal((await w.call("POST", `/admin/api/versions/${versionId}/approve`, { as: "reviewer@test", body: { note: "checked" } })).status, 200);
  const pub = await w.call("POST", `/admin/api/versions/${versionId}/publish`, { as: "reviewer2@test" });
  assert.equal(pub.status, 200);
  assert.equal((await pub.json()).manifestVersion, 1);

  const envelope = await (await w.call("GET", "/v1/content/manifest")).json();
  assert.equal(envelope.keyID, "k1");
  const payload = fromBase64(envelope.payload);
  const key = await crypto.subtle.importKey("raw", w.publicKey, { name: "Ed25519" }, false, ["verify"]);
  assert.ok(await crypto.subtle.verify({ name: "Ed25519" }, key, fromBase64(envelope.signature), payload));
  const tampered = payload.slice(); tampered[5] ^= 1;
  assert.ok(!(await crypto.subtle.verify({ name: "Ed25519" }, key, fromBase64(envelope.signature), tampered)));

  const manifest = JSON.parse(new TextDecoder().decode(payload));
  assert.match(manifest.generatedAt, /Z$/);
  assert.doesNotMatch(manifest.generatedAt, /\.\d{3}Z$/);
  assert.equal(manifest.items.length, 1);
  const item = manifest.items[0];
  assert.deepEqual({ key: item.key, version: item.version, sha256: item.sha256, bytes: item.bytes, kind: item.kind },
    { key: "adhkar.json", version: 1, sha256, bytes: file.byteLength, kind: "json" });

  const path = new URL(item.url).pathname;
  const dl = await w.call("GET", path);
  assert.equal(dl.status, 200);
  assert.equal(await sha256Hex(new Uint8Array(await dl.arrayBuffer())), sha256);

  const auditLog = await (await w.call("GET", "/admin/api/audit", { as: "owner@test" })).json();
  const actions = auditLog.map((a: { action: string }) => a.action);
  for (const a of ["item.create", "version.upload", "version.submit", "version.approve", "version.publish", "manifest.sign"]) {
    assert.ok(actions.includes(a), a);
  }
});

test("the uploader can't approve their own version, even as owner", async () => {
  const w = await makeWorld();
  const itemId = await createItem(w);
  const { id } = await (await w.call("PUT", `/admin/api/items/${itemId}/versions`, { as: "owner@test", raw: file })).json();
  await w.call("POST", `/admin/api/versions/${id}/submit`, { as: "owner@test" });
  const r = await w.call("POST", `/admin/api/versions/${id}/approve`, { as: "owner@test", body: {} });
  assert.equal(r.status, 403);
  assert.equal((await r.json()).error, "self_review");
});

test("uploads are checked by kind and versions must increase", async () => {
  const w = await makeWorld();
  const itemId = await createItem(w);
  const bad = await w.call("PUT", `/admin/api/items/${itemId}/versions`, { as: "editor@test", raw: new TextEncoder().encode("{oops") });
  assert.equal((await bad.json()).error, "invalid_json_file");
  await w.call("PUT", `/admin/api/items/${itemId}/versions`, { as: "editor@test", raw: file, headers: { "X-Version": "2026121101" } });
  const lower = await w.call("PUT", `/admin/api/items/${itemId}/versions`, { as: "editor@test", raw: file, headers: { "X-Version": "5" } });
  assert.equal((await lower.json()).error, "invalid_version");
  const db = await w.call("POST", "/admin/api/items", { as: "editor@test", body: { key: "quran.sqlite", kind: "database", title: "Quran" } });
  const dbId = (await db.json()).id;
  const notDb = await w.call("PUT", `/admin/api/items/${dbId}/versions`, { as: "editor@test", raw: file });
  assert.equal((await notDb.json()).error, "not_a_sqlite_file");
});

test("owners manage roles but the last owner stays", async () => {
  const w = await makeWorld();
  assert.equal((await w.call("PUT", "/admin/api/users/new@example.org", { as: "editor@test", body: { role: "viewer" } })).status, 403);
  assert.equal((await w.call("PUT", "/admin/api/users/new@example.org", { as: "owner@test", body: { role: "editor", displayName: "New" } })).status, 200);
  const self = await w.call("PUT", "/admin/api/users/owner@test", { as: "owner@test", body: { role: "viewer" } });
  assert.equal((await self.json()).error, "cannot_demote_self");
  const users = await (await w.call("GET", "/admin/api/users", { as: "viewer@test" })).json();
  assert.ok(users.some((u: { email: string; role: string }) => u.email === "new@example.org" && u.role === "editor"));
});

test("dashboard files are served from /admin with a strict content policy", async () => {
  const w = await makeWorld();
  const seen: string[] = [];
  w.env.ASSETS = { fetch: async (r: Request) => { seen.push(new URL(r.url).pathname); return new Response("ok", { headers: { "Content-Type": "text/html" } }); } };
  const r = await w.call("GET", "/admin/app.js");
  assert.equal(r.status, 200);
  assert.match(r.headers.get("Content-Security-Policy") ?? "", /script-src 'self'/);
  await w.call("GET", "/admin");
  assert.deepEqual(seen, ["/app.js", "/"]);
});

test("Arabic upload notes arrive percent-encoded and are stored as text", async () => {
  const w = await makeWorld();
  const itemId = await createItem(w);
  await w.call("PUT", `/admin/api/items/${itemId}/versions`, { as: "editor@test", raw: file,
    headers: { "X-Notes": encodeURIComponent("مراجعة الأذكار") } });
  const versions = await (await w.call("GET", `/admin/api/items/${itemId}/versions`, { as: "viewer@test" })).json();
  assert.equal(versions[0].notes, "مراجعة الأذكار");
});
