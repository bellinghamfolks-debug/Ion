import type { Deps, Env } from "../env.ts";
import { bumpConfigStatement, invalidateConfig, remoteConfig, signNewManifest } from "../content.ts";
import { audit, auditStatement } from "../lib/audit.ts";
import { requireAdmin, type AdminUser } from "../lib/auth.ts";
import { HttpError, isoDate, json, readJson, requireString, sha256Hex, uuid } from "../lib/http.ts";
import { assertCan, isRole, permissionsOf } from "../lib/rbac.ts";

const MAX_UPLOAD = 95 * 1024 * 1024;
const KEY_PATTERN = /^[a-z0-9][a-z0-9._\/-]{0,120}$/;

type Route = (ctx: Ctx, params: string[]) => Promise<Response>;
interface Ctx { request: Request; env: Env; user: AdminUser; now: Date; url: URL }

const routes: Array<[string, RegExp, Route]> = [];
function on(method: string, pattern: string, handler: Route) {
  routes.push([method, new RegExp(`^/admin/api${pattern}$`), handler]);
}

export async function handleAdmin(request: Request, env: Env, url: URL, deps: Deps): Promise<Response | null> {
  if (!url.pathname.startsWith("/admin/api/")) return null;
  // Browsers send Origin on cross-site writes; refuse them (CSRF guard on top of Access cookies).
  const origin = request.headers.get("Origin");
  if (request.method !== "GET" && origin && origin !== url.origin) throw new HttpError(403, "bad_origin");
  const user = await requireAdmin(request, env, deps.verifyAccess);
  const ctx: Ctx = { request, env, user, now: deps.now?.() ?? new Date(), url };
  for (const [method, re, handler] of routes) {
    const m = re.exec(url.pathname);
    if (m && method === request.method) return handler(ctx, m.slice(1).map(decodeURIComponent));
  }
  throw new HttpError(404, "not_found");
}

// ---------------------------------------------------------------- me
on("GET", "/me", async ({ user }) => json({ ...user, permissions: permissionsOf(user.role) }));

// ---------------------------------------------------------------- content items
on("GET", "/items", async ({ env, user }) => {
  assertCan(user.role, "read");
  const { results } = await env.DB.prepare(`
    SELECT i.*, (SELECT MAX(version) FROM content_versions v WHERE v.item_id = i.id AND v.status = 'published') AS published_version,
      (SELECT COUNT(*) FROM content_versions v WHERE v.item_id = i.id AND v.status = 'in_review') AS pending_reviews
    FROM content_items i ORDER BY i.key`).all();
  return json(results);
});

on("POST", "/items", async ({ request, env, user, now }) => {
  assertCan(user.role, "content.write");
  const body = await readJson(request);
  const key = requireString(body, "key", 120);
  if (!KEY_PATTERN.test(key)) throw new HttpError(400, "invalid_key", "Use lowercase letters, digits, dots, dashes and slashes");
  const kind = requireString(body, "kind", 16);
  if (!["json", "database", "sound"].includes(kind)) throw new HttpError(400, "invalid_kind");
  const id = uuid();
  try {
    await env.DB.batch([
      env.DB.prepare("INSERT INTO content_items (id, key, kind, title, license, source_url, created_at, created_by) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
        .bind(id, key, kind, requireString(body, "title", 200), requireString(body, "license", 500, true),
          requireString(body, "sourceUrl", 500, true), isoDate(now), user.email),
      auditStatement(env.DB, user, "item.create", "content_item", id, { key, kind }, now),
    ]);
  } catch (e) {
    if (String(e).includes("UNIQUE")) throw new HttpError(409, "duplicate_key");
    throw e;
  }
  return json({ id }, 201);
});

on("GET", "/items/([^/]+)/versions", async ({ env, user }, [id]) => {
  assertCan(user.role, "read");
  const { results } = await env.DB.prepare("SELECT * FROM content_versions WHERE item_id = ? ORDER BY version DESC").bind(id).all();
  return json(results);
});

// Upload a new draft: raw bytes in the body, optional X-Version and X-Notes headers.
on("PUT", "/items/([^/]+)/versions", async ({ request, env, user, now }, [id]) => {
  assertCan(user.role, "content.write");
  const item = await env.DB.prepare("SELECT id, key, kind FROM content_items WHERE id = ?").bind(id)
    .first<{ id: string; key: string; kind: string }>();
  if (!item) throw new HttpError(404, "item_not_found");
  const declared = Number(request.headers.get("Content-Length") ?? "0");
  if (declared > MAX_UPLOAD) throw new HttpError(413, "payload_too_large");
  const data = await request.arrayBuffer();
  if (data.byteLength === 0) throw new HttpError(400, "empty_upload");
  if (data.byteLength > MAX_UPLOAD) throw new HttpError(413, "payload_too_large");
  if (item.kind === "json") {
    try { JSON.parse(new TextDecoder().decode(data)); } catch { throw new HttpError(400, "invalid_json_file"); }
  }
  if (item.kind === "database" && new TextDecoder().decode(data.slice(0, 15)) !== "SQLite format 3") {
    throw new HttpError(400, "not_a_sqlite_file");
  }
  const last = await env.DB.prepare("SELECT MAX(version) AS v FROM content_versions WHERE item_id = ?").bind(id).first<{ v: number | null }>();
  const requested = request.headers.get("X-Version");
  const version = requested ? parseInt(requested, 10) : (last?.v ?? 0) + 1;
  if (!Number.isSafeInteger(version) || version <= (last?.v ?? 0)) {
    throw new HttpError(400, "invalid_version", "The version must be a whole number above the latest one");
  }
  const sha256 = await sha256Hex(data);
  const r2Key = `items/${item.key}/${version}/${sha256.slice(0, 16)}`;
  await env.CONTENT.put(r2Key, data, { httpMetadata: { contentType: "application/octet-stream" } });
  const versionId = uuid();
  // The dashboard percent-encodes notes so non-ASCII text fits in a header.
  const rawNotes = request.headers.get("X-Notes") ?? "";
  let notes = rawNotes;
  try { notes = decodeURIComponent(rawNotes); } catch { /* keep as sent */ }
  notes = notes.slice(0, 1000);
  await env.DB.batch([
    env.DB.prepare(`INSERT INTO content_versions (id, item_id, version, status, r2_key, sha256, bytes, notes, created_by, created_at)
      VALUES (?, ?, ?, 'draft', ?, ?, ?, ?, ?, ?)`).bind(versionId, id, version, r2Key, sha256, data.byteLength, notes, user.email, isoDate(now)),
    auditStatement(env.DB, user, "version.upload", "content_version", versionId, { key: item.key, version, sha256, bytes: data.byteLength }, now),
  ]);
  return json({ id: versionId, version, sha256, bytes: data.byteLength }, 201);
});

async function loadVersion(env: Env, id: string) {
  const v = await env.DB.prepare("SELECT v.*, i.key FROM content_versions v JOIN content_items i ON i.id = v.item_id WHERE v.id = ?")
    .bind(id).first<{ id: string; item_id: string; version: number; status: string; created_by: string; submitted_by: string | null; key: string }>();
  if (!v) throw new HttpError(404, "version_not_found");
  return v;
}

on("POST", "/versions/([^/]+)/submit", async ({ env, user, now }, [id]) => {
  assertCan(user.role, "content.write");
  const v = await loadVersion(env, id);
  if (v.status !== "draft" && v.status !== "rejected") throw new HttpError(409, "invalid_state", `Version is ${v.status}`);
  await env.DB.batch([
    env.DB.prepare("UPDATE content_versions SET status = 'in_review', submitted_by = ?, submitted_at = ? WHERE id = ?").bind(user.email, isoDate(now), id),
    auditStatement(env.DB, user, "version.submit", "content_version", id, { key: v.key, version: v.version }, now),
  ]);
  return json({ ok: true, status: "in_review" });
});

async function review(ctx: Ctx, id: string, decision: "approved" | "rejected") {
  const { env, user, now, request } = ctx;
  assertCan(user.role, "content.review");
  const v = await loadVersion(env, id);
  if (v.status !== "in_review") throw new HttpError(409, "invalid_state", `Version is ${v.status}`);
  if (v.created_by === user.email || v.submitted_by === user.email) {
    throw new HttpError(403, "self_review", "Someone other than the uploader has to review this version");
  }
  const body = await readJson(request);
  const note = requireString(body, "note", 2000, decision === "approved");
  await env.DB.batch([
    env.DB.prepare("UPDATE content_versions SET status = ?, reviewed_by = ?, reviewed_at = ?, review_note = ? WHERE id = ?")
      .bind(decision, user.email, isoDate(now), note, id),
    auditStatement(env.DB, user, decision === "approved" ? "version.approve" : "version.reject", "content_version", id,
      { key: v.key, version: v.version, note }, now),
  ]);
  return json({ ok: true, status: decision });
}
on("POST", "/versions/([^/]+)/approve", (ctx, [id]) => review(ctx, id, "approved"));
on("POST", "/versions/([^/]+)/reject", (ctx, [id]) => review(ctx, id, "rejected"));

on("POST", "/versions/([^/]+)/publish", async ({ env, user, now }, [id]) => {
  assertCan(user.role, "content.publish");
  const v = await loadVersion(env, id);
  if (v.status !== "approved") throw new HttpError(409, "invalid_state", "Only approved versions can be published");
  await env.DB.batch([
    env.DB.prepare("UPDATE content_versions SET status = 'archived' WHERE item_id = ? AND status = 'published'").bind(v.item_id),
    env.DB.prepare("UPDATE content_versions SET status = 'published', published_by = ?, published_at = ? WHERE id = ?").bind(user.email, isoDate(now), id),
    auditStatement(env.DB, user, "version.publish", "content_version", id, { key: v.key, version: v.version }, now),
  ]);
  const manifest = await signNewManifest(env, user.email, now);
  await audit(env.DB, user, "manifest.sign", "manifest", String(manifest.manifestVersion), { items: manifest.itemCount }, now);
  return json({ ok: true, manifestVersion: manifest.manifestVersion });
});

on("POST", "/manifest/rebuild", async ({ env, user, now }) => {
  assertCan(user.role, "content.publish");
  const manifest = await signNewManifest(env, user.email, now);
  await audit(env.DB, user, "manifest.sign", "manifest", String(manifest.manifestVersion), { items: manifest.itemCount }, now);
  return json({ ok: true, manifestVersion: manifest.manifestVersion, items: manifest.itemCount });
});

on("GET", "/manifests", async ({ env, user }) => {
  assertCan(user.role, "read");
  const { results } = await env.DB.prepare("SELECT version, key_id, created_by, created_at FROM manifests ORDER BY version DESC LIMIT 20").all();
  return json(results);
});

// ---------------------------------------------------------------- flags and config
on("GET", "/config", async ({ env, user }) => {
  assertCan(user.role, "read");
  const flags = await env.DB.prepare("SELECT * FROM flags ORDER BY key").all();
  const values = await env.DB.prepare("SELECT * FROM config_values ORDER BY key").all();
  return json({ live: await remoteConfig(env), flags: flags.results, values: values.results });
});

on("PUT", "/flags/([a-zA-Z0-9_.-]{1,64})", async ({ request, env, user, now }, [key]) => {
  assertCan(user.role, "config.write");
  const body = await readJson(request);
  const rollout = Number(body.rolloutPercent ?? 100);
  if (!Number.isInteger(rollout) || rollout < 0 || rollout > 100) throw new HttpError(400, "invalid_rollout");
  const minApp = requireString(body, "minAppVersion", 32, true) || null;
  if (minApp && !/^\d+(\.\d+){0,3}$/.test(minApp)) throw new HttpError(400, "invalid_version");
  await env.DB.batch([
    env.DB.prepare(`INSERT INTO flags (key, enabled, rollout_percent, min_app_version, description, updated_by, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT(key) DO UPDATE SET enabled = excluded.enabled, rollout_percent = excluded.rollout_percent,
      min_app_version = excluded.min_app_version, description = excluded.description, updated_by = excluded.updated_by, updated_at = excluded.updated_at`)
      .bind(key, body.enabled ? 1 : 0, rollout, minApp, requireString(body, "description", 500, true), user.email, isoDate(now)),
    bumpConfigStatement(env),
    auditStatement(env.DB, user, "flag.set", "flag", key, { enabled: !!body.enabled, rollout, minApp }, now),
  ]);
  await invalidateConfig(env);
  return json({ ok: true });
});

on("DELETE", "/flags/([a-zA-Z0-9_.-]{1,64})", async ({ env, user, now }, [key]) => {
  assertCan(user.role, "config.write");
  await env.DB.batch([
    env.DB.prepare("DELETE FROM flags WHERE key = ?").bind(key), bumpConfigStatement(env),
    auditStatement(env.DB, user, "flag.delete", "flag", key, {}, now),
  ]);
  await invalidateConfig(env);
  return json({ ok: true });
});

on("PUT", "/values/([a-zA-Z0-9_.-]{1,64})", async ({ request, env, user, now }, [key]) => {
  assertCan(user.role, "config.write");
  const value = requireString(await readJson(request), "value", 4000, true);
  await env.DB.batch([
    env.DB.prepare(`INSERT INTO config_values (key, value, updated_by, updated_at) VALUES (?, ?, ?, ?)
      ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_by = excluded.updated_by, updated_at = excluded.updated_at`)
      .bind(key, value, user.email, isoDate(now)),
    bumpConfigStatement(env),
    auditStatement(env.DB, user, "value.set", "config_value", key, { value }, now),
  ]);
  await invalidateConfig(env);
  return json({ ok: true });
});

on("DELETE", "/values/([a-zA-Z0-9_.-]{1,64})", async ({ env, user, now }, [key]) => {
  assertCan(user.role, "config.write");
  await env.DB.batch([
    env.DB.prepare("DELETE FROM config_values WHERE key = ?").bind(key), bumpConfigStatement(env),
    auditStatement(env.DB, user, "value.delete", "config_value", key, {}, now),
  ]);
  await invalidateConfig(env);
  return json({ ok: true });
});

on("PUT", "/min-version", async ({ request, env, user, now }) => {
  assertCan(user.role, "config.write");
  const v = requireString(await readJson(request), "minSupportedVersion", 32, true) || null;
  if (v && !/^\d+(\.\d+){0,3}$/.test(v)) throw new HttpError(400, "invalid_version");
  await env.DB.batch([
    env.DB.prepare("UPDATE config_meta SET min_supported_version = ?, config_version = config_version + 1 WHERE id = 1").bind(v),
    auditStatement(env.DB, user, "config.min_version", "config", "min_supported_version", { value: v }, now),
  ]);
  await invalidateConfig(env);
  return json({ ok: true });
});

// ---------------------------------------------------------------- announcements
function announcementFields(body: Record<string, unknown>) {
  const expires = requireString(body, "expiresAt", 40, true) || null;
  if (expires && Number.isNaN(Date.parse(expires))) throw new HttpError(400, "invalid_date");
  return {
    titleAr: requireString(body, "titleAr", 200), titleEn: requireString(body, "titleEn", 200),
    bodyAr: requireString(body, "bodyAr", 4000), bodyEn: requireString(body, "bodyEn", 4000),
    expiresAt: expires ? isoDate(new Date(expires)) : null,
  };
}

on("GET", "/announcements", async ({ env, user }) => {
  assertCan(user.role, "read");
  return json((await env.DB.prepare("SELECT * FROM announcements ORDER BY created_at DESC LIMIT 100").all()).results);
});

on("POST", "/announcements", async ({ request, env, user, now }) => {
  assertCan(user.role, "announcements.write");
  const f = announcementFields(await readJson(request));
  const id = uuid();
  await env.DB.batch([
    env.DB.prepare(`INSERT INTO announcements (id, title_ar, title_en, body_ar, body_en, status, expires_at, created_by, created_at, updated_at)
      VALUES (?, ?, ?, ?, ?, 'draft', ?, ?, ?, ?)`).bind(id, f.titleAr, f.titleEn, f.bodyAr, f.bodyEn, f.expiresAt, user.email, isoDate(now), isoDate(now)),
    auditStatement(env.DB, user, "announcement.create", "announcement", id, { titleEn: f.titleEn }, now),
  ]);
  return json({ id }, 201);
});

on("PUT", "/announcements/([^/]+)", async ({ request, env, user, now }, [id]) => {
  assertCan(user.role, "announcements.write");
  const f = announcementFields(await readJson(request));
  const res = await env.DB.prepare(`UPDATE announcements SET title_ar = ?, title_en = ?, body_ar = ?, body_en = ?, expires_at = ?, updated_at = ?
    WHERE id = ? AND status = 'draft'`).bind(f.titleAr, f.titleEn, f.bodyAr, f.bodyEn, f.expiresAt, isoDate(now), id).run();
  if (!res.meta?.changes) throw new HttpError(409, "not_editable", "Only drafts can be edited");
  await audit(env.DB, user, "announcement.edit", "announcement", id, {}, now);
  return json({ ok: true });
});

on("POST", "/announcements/([^/]+)/(publish|archive)", async ({ env, user, now }, [id, action]) => {
  assertCan(user.role, "announcements.publish");
  const sql = action === "publish"
    ? "UPDATE announcements SET status = 'published', published_at = ?, updated_at = ? WHERE id = ? AND status = 'draft'"
    : "UPDATE announcements SET status = 'archived', updated_at = ? WHERE id = ? AND status != 'archived'";
  const stmt = action === "publish" ? env.DB.prepare(sql).bind(isoDate(now), isoDate(now), id) : env.DB.prepare(sql).bind(isoDate(now), id);
  const res = await stmt.run();
  if (!res.meta?.changes) throw new HttpError(409, "invalid_state");
  await audit(env.DB, user, `announcement.${action}`, "announcement", id, {}, now);
  return json({ ok: true });
});

// ---------------------------------------------------------------- users
on("GET", "/users", async ({ env, user }) => {
  assertCan(user.role, "read");
  return json((await env.DB.prepare("SELECT email, display_name, role, disabled, created_at, created_by FROM admin_users ORDER BY email").all()).results);
});

on("PUT", "/users/([^/]+)", async ({ request, env, user, now }, [rawEmail]) => {
  assertCan(user.role, "users.write");
  const email = rawEmail.toLowerCase();
  if (!/^[^@\s]+@[^@\s]+$/.test(email)) throw new HttpError(400, "invalid_email");
  const body = await readJson(request);
  if (!isRole(body.role)) throw new HttpError(400, "invalid_role");
  const disabled = body.disabled ? 1 : 0;
  if (email === user.email && (body.role !== "owner" || disabled)) {
    throw new HttpError(409, "cannot_demote_self", "Ask another owner to change your own role");
  }
  if (body.role !== "owner" || disabled) {
    const owners = await env.DB.prepare("SELECT COUNT(*) AS n FROM admin_users WHERE role = 'owner' AND disabled = 0 AND email != ?")
      .bind(email).first<{ n: number }>();
    if ((owners?.n ?? 0) === 0) throw new HttpError(409, "last_owner", "Keep at least one active owner");
  }
  await env.DB.batch([
    env.DB.prepare(`INSERT INTO admin_users (email, display_name, role, disabled, created_at, created_by) VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(email) DO UPDATE SET display_name = excluded.display_name, role = excluded.role, disabled = excluded.disabled`)
      .bind(email, requireString(body, "displayName", 120, true), body.role, disabled, isoDate(now), user.email),
    auditStatement(env.DB, user, "user.set", "admin_user", email, { role: body.role, disabled: !!disabled }, now),
  ]);
  return json({ ok: true });
});

// ---------------------------------------------------------------- audit, diagnostics, usage
on("GET", "/audit", async ({ env, user, url }) => {
  assertCan(user.role, "audit.read");
  const limit = Math.min(200, Math.max(1, Number(url.searchParams.get("limit") ?? "100")));
  const before = Number(url.searchParams.get("before") ?? "0");
  const stmt = before > 0
    ? env.DB.prepare("SELECT * FROM audit_log WHERE id < ? ORDER BY id DESC LIMIT ?").bind(before, limit)
    : env.DB.prepare("SELECT * FROM audit_log ORDER BY id DESC LIMIT ?").bind(limit);
  return json((await stmt.all()).results);
});

on("GET", "/diagnostics", async ({ env, user }) => {
  assertCan(user.role, "diagnostics.read");
  return json((await env.DB.prepare(
    "SELECT id, received_at, app_version, os, kind, substr(report, 1, 2000) AS report FROM diagnostics ORDER BY id DESC LIMIT 100").all()).results);
});

on("GET", "/usage", async ({ env, user, now }) => {
  assertCan(user.role, "read");
  const since = new Date(now.getTime() - 30 * 86_400_000).toISOString().slice(0, 10);
  return json((await env.DB.prepare("SELECT day, metric, count FROM usage_daily WHERE day >= ? ORDER BY day, metric").bind(since).all()).results);
});
