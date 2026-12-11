// Test doubles for the Cloudflare bindings, backed by Node's built-in SQLite.
import { readFileSync, readdirSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import type { AIClient, D1Database, D1PreparedStatement, Env, KVNamespace, R2Bucket } from "../src/env.ts";
import { handle } from "../src/app.ts";
import { base64 } from "../src/lib/http.ts";

function clean(v: unknown) {
  if (v === undefined) return null;
  if (typeof v === "boolean") return v ? 1 : 0;
  return v as never;
}

class Stmt implements D1PreparedStatement {
  db: DatabaseSync; sql: string; params: unknown[];
  constructor(db: DatabaseSync, sql: string, params: unknown[] = []) { this.db = db; this.sql = sql; this.params = params; }
  bind(...values: unknown[]) { return new Stmt(this.db, this.sql, values.map(clean)); }
  async first<T>() { return (this.db.prepare(this.sql).get(...(this.params as never[])) as T) ?? null; }
  async all<T>() { return { results: this.db.prepare(this.sql).all(...(this.params as never[])) as T[], success: true }; }
  async run() {
    const r = this.db.prepare(this.sql).run(...(this.params as never[]));
    return { results: [], success: true, meta: { changes: Number(r.changes) } };
  }
  runSync() { return this.db.prepare(this.sql).run(...(this.params as never[])); }
}

export function makeD1(): D1Database & { raw: DatabaseSync } {
  const raw = new DatabaseSync(":memory:");
  const dir = new URL("../migrations/", import.meta.url);
  for (const f of readdirSync(dir).filter((x) => x.endsWith(".sql")).sort()) {
    raw.exec(readFileSync(new URL(f, dir), "utf8"));
  }
  return {
    raw,
    prepare: (sql: string) => new Stmt(raw, sql),
    async batch(statements: D1PreparedStatement[]) {
      raw.exec("BEGIN");
      try {
        for (const s of statements) (s as Stmt).runSync();
        raw.exec("COMMIT");
      } catch (e) {
        raw.exec("ROLLBACK");
        throw e;
      }
      return statements.map(() => ({ results: [], success: true }));
    },
  };
}

export function makeKV(): KVNamespace {
  const m = new Map<string, string>();
  return { get: async (k) => m.get(k) ?? null, put: async (k, v) => { m.set(k, v); }, delete: async (k) => { m.delete(k); } };
}

export function makeR2(): R2Bucket & { objects: Map<string, Uint8Array> } {
  const objects = new Map<string, Uint8Array>();
  return {
    objects,
    async put(k, v) { objects.set(k, v instanceof Uint8Array ? v : new Uint8Array(v as ArrayBuffer)); },
    async get(k) {
      const d = objects.get(k);
      if (!d) return null;
      return { body: new Blob([d]).stream(), size: d.byteLength, arrayBuffer: async () => d.slice().buffer };
    },
    async delete(k) { objects.delete(k); },
  };
}

export interface TestWorld {
  env: Env; db: ReturnType<typeof makeD1>; r2: ReturnType<typeof makeR2>;
  publicKey: Uint8Array; ai: { calls: string[]; reply: string | null } ;
  call(method: string, path: string, opts?: { as?: string; body?: unknown; raw?: Uint8Array; headers?: Record<string, string> }): Promise<Response>;
}

export async function makeWorld(): Promise<TestWorld> {
  const db = makeD1();
  const r2 = makeR2();
  const keys = (await crypto.subtle.generateKey({ name: "Ed25519" }, true, ["sign", "verify"])) as CryptoKeyPair;
  const pkcs8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", keys.privateKey));
  const publicKey = new Uint8Array(await crypto.subtle.exportKey("raw", keys.publicKey));
  const env: Env = {
    DB: db, CONTENT: r2, CACHE: makeKV(), ENVIRONMENT: "test", PUBLIC_BASE_URL: "https://api.test",
    ACCESS_TEAM_DOMAIN: "team.test", ACCESS_AUD: "aud", SIGNING_KEY_ID: "k1", CONTENT_SIGNING_KEY: base64(pkcs8),
    IP_HASH_SALT: "salt",
  };
  const now = "2026-12-11T00:00:00Z";
  for (const [email, role] of [["owner@test", "owner"], ["editor@test", "editor"], ["reviewer@test", "reviewer"],
    ["reviewer2@test", "reviewer"], ["viewer@test", "viewer"]]) {
    db.raw.prepare("INSERT INTO admin_users (email, role, created_at, created_by) VALUES (?, ?, ?, 'seed')").run(email, role, now);
  }
  const ai = { calls: [] as string[], reply: null as string | null };
  const aiClient: AIClient = {
    async complete(_system, user) { ai.calls.push(user); return ai.reply; },
  };
  const world: TestWorld = {
    env, db, r2, publicKey, ai,
    async call(method, path, opts = {}) {
      const headers: Record<string, string> = { "CF-Connecting-IP": "203.0.113.7", ...(opts.headers ?? {}) };
      if (opts.as) headers["X-Test-User"] = opts.as;
      let body: BodyInit | undefined;
      if (opts.raw) body = opts.raw;
      else if (opts.body !== undefined) { body = JSON.stringify(opts.body); headers["Content-Type"] = "application/json"; }
      const req = new Request(`https://api.test${path}`, { method, headers, body });
      return handle(req, env, {
        ai: aiClient,
        now: () => new Date("2026-12-11T12:00:00Z"),
        verifyAccess: async (r) => r.headers.get("X-Test-User"),
      });
    },
  };
  return world;
}
