import assert from "node:assert/strict";
import { test } from "node:test";
import { makeWorld } from "./helpers.ts";

test("health and default config", async () => {
  const w = await makeWorld();
  assert.equal((await w.call("GET", "/health")).status, 200);
  const cfg = await (await w.call("GET", "/v1/config")).json();
  assert.deepEqual(cfg, { configVersion: 1, flags: {}, values: {}, minSupportedVersion: null });
});

test("flag and value changes reach the app config and bump its version", async () => {
  const w = await makeWorld();
  let r = await w.call("PUT", "/admin/api/flags/assistant", { as: "owner@test", body: { enabled: true, rolloutPercent: 25, minAppVersion: "1.2" } });
  assert.equal(r.status, 200);
  r = await w.call("PUT", "/admin/api/values/support_email_hint", { as: "owner@test", body: { value: "x" } });
  assert.equal(r.status, 200);
  const cfg = await (await w.call("GET", "/v1/config")).json();
  assert.equal(cfg.configVersion, 3);
  assert.deepEqual(cfg.flags.assistant, { enabled: true, rolloutPercent: 25, minAppVersion: "1.2" });
  assert.equal(cfg.values.support_email_hint, "x");
});

test("editors can't change flags", async () => {
  const w = await makeWorld();
  const r = await w.call("PUT", "/admin/api/flags/x", { as: "editor@test", body: { enabled: true } });
  assert.equal(r.status, 403);
});

test("announcements appear only once published, with dates the app can decode", async () => {
  const w = await makeWorld();
  const created = await w.call("POST", "/admin/api/announcements", { as: "editor@test",
    body: { titleAr: "ع", titleEn: "T", bodyAr: "نص", bodyEn: "Body", expiresAt: "2027-01-01T00:00:00Z" } });
  assert.equal(created.status, 201);
  const { id } = await created.json();
  assert.deepEqual(await (await w.call("GET", "/v1/announcements")).json(), []);
  assert.equal((await w.call("POST", `/admin/api/announcements/${id}/publish`, { as: "editor@test" })).status, 403);
  assert.equal((await w.call("POST", `/admin/api/announcements/${id}/publish`, { as: "reviewer@test" })).status, 200);
  const list = await (await w.call("GET", "/v1/announcements")).json();
  assert.equal(list.length, 1);
  assert.equal(list[0].titleEn, "T");
  assert.match(list[0].publishedAt, /^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/);
  assert.equal(list[0].expiresAt, "2027-01-01T00:00:00Z");
});

test("diagnostics are stored and validated", async () => {
  const w = await makeWorld();
  let r = await w.call("POST", "/v1/diagnostics", { body: { appVersion: "1.0", os: "iOS 18", kind: "metrickit-diagnostic", report: "{}" } });
  assert.deepEqual(await r.json(), { ok: true });
  r = await w.call("POST", "/v1/diagnostics", { body: { appVersion: "1.0" } });
  assert.equal(r.status, 400);
});

test("no manifest before anything is published; unknown routes 404", async () => {
  const w = await makeWorld();
  assert.equal((await w.call("GET", "/v1/content/manifest")).status, 404);
  assert.equal((await w.call("GET", "/nope")).status, 404);
});
