import type { Env } from "./env.ts";
import { base64, isoDate } from "./lib/http.ts";
import { signPayload } from "./lib/signing.ts";

export interface ManifestItem {
  key: string; version: number; url: string; sha256: string; bytes: number;
  kind: string; title: string; license: string;
}

export interface RemoteConfig {
  configVersion: number;
  flags: Record<string, { enabled: boolean; rolloutPercent: number; minAppVersion: string | null }>;
  values: Record<string, string>;
  minSupportedVersion: string | null;
}

const CONFIG_CACHE_KEY = "config:v1";
const MANIFEST_CACHE_KEY = "manifest:latest";

export function fileURL(env: Env, r2Key: string): string {
  return `${env.PUBLIC_BASE_URL.replace(/\/$/, "")}/v1/content/files/${r2Key.split("/").map(encodeURIComponent).join("/")}`;
}

/** The newest published version of every item. */
export async function publishedItems(env: Env): Promise<ManifestItem[]> {
  const { results } = await env.DB.prepare(`
    SELECT i.key, i.kind, i.title, i.license, v.version, v.sha256, v.bytes, v.r2_key
    FROM content_items i
    JOIN content_versions v ON v.item_id = i.id AND v.status = 'published'
    WHERE v.version = (SELECT MAX(version) FROM content_versions WHERE item_id = i.id AND status = 'published')
    ORDER BY i.key`).all<{ key: string; kind: string; title: string; license: string; version: number;
      sha256: string; bytes: number; r2_key: string }>();
  return results.map((r) => ({ key: r.key, version: r.version, url: fileURL(env, r.r2_key), sha256: r.sha256,
    bytes: r.bytes, kind: r.kind, title: r.title, license: r.license }));
}

/** Builds, signs and stores a new manifest from the published versions. */
export async function signNewManifest(env: Env, actor: string, now = new Date()) {
  const last = await env.DB.prepare("SELECT MAX(version) AS v FROM manifests").first<{ v: number | null }>();
  const manifestVersion = (last?.v ?? 0) + 1;
  const document = { manifestVersion, generatedAt: isoDate(now), items: await publishedItems(env) };
  const bytes = new TextEncoder().encode(JSON.stringify(document));
  const signature = await signPayload(bytes, env.CONTENT_SIGNING_KEY);
  const envelope = { payload: base64(bytes), signature, keyID: env.SIGNING_KEY_ID };
  await env.DB.prepare(
    "INSERT INTO manifests (version, payload, signature, key_id, created_by, created_at) VALUES (?, ?, ?, ?, ?, ?)",
  ).bind(manifestVersion, envelope.payload, signature, env.SIGNING_KEY_ID, actor, isoDate(now)).run();
  await env.CACHE.put(MANIFEST_CACHE_KEY, JSON.stringify(envelope), { expirationTtl: 3600 });
  return { manifestVersion, itemCount: document.items.length, envelope };
}

export async function latestManifest(env: Env): Promise<{ payload: string; signature: string; keyID: string } | null> {
  const cached = await env.CACHE.get(MANIFEST_CACHE_KEY);
  if (cached) return JSON.parse(cached);
  const row = await env.DB.prepare("SELECT payload, signature, key_id FROM manifests ORDER BY version DESC LIMIT 1")
    .first<{ payload: string; signature: string; key_id: string }>();
  if (!row) return null;
  const envelope = { payload: row.payload, signature: row.signature, keyID: row.key_id };
  await env.CACHE.put(MANIFEST_CACHE_KEY, JSON.stringify(envelope), { expirationTtl: 3600 });
  return envelope;
}

export async function remoteConfig(env: Env): Promise<RemoteConfig> {
  const cached = await env.CACHE.get(CONFIG_CACHE_KEY);
  if (cached) return JSON.parse(cached);
  const meta = await env.DB.prepare("SELECT config_version, min_supported_version FROM config_meta WHERE id = 1")
    .first<{ config_version: number; min_supported_version: string | null }>();
  const flags = await env.DB.prepare("SELECT key, enabled, rollout_percent, min_app_version FROM flags ORDER BY key")
    .all<{ key: string; enabled: number; rollout_percent: number; min_app_version: string | null }>();
  const values = await env.DB.prepare("SELECT key, value FROM config_values ORDER BY key").all<{ key: string; value: string }>();
  const config: RemoteConfig = {
    configVersion: meta?.config_version ?? 1,
    flags: Object.fromEntries(flags.results.map((f) => [f.key,
      { enabled: !!f.enabled, rolloutPercent: f.rollout_percent, minAppVersion: f.min_app_version ?? null }])),
    values: Object.fromEntries(values.results.map((v) => [v.key, v.value])),
    minSupportedVersion: meta?.min_supported_version ?? null,
  };
  await env.CACHE.put(CONFIG_CACHE_KEY, JSON.stringify(config), { expirationTtl: 300 });
  return config;
}

/** Bumps the config version and clears the cache after any flag or value change. */
export function bumpConfigStatement(env: Env) {
  return env.DB.prepare("UPDATE config_meta SET config_version = config_version + 1 WHERE id = 1");
}

export async function invalidateConfig(env: Env): Promise<void> {
  await env.CACHE.delete(CONFIG_CACHE_KEY);
}
