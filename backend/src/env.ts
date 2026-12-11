// Minimal binding interfaces, so the code (and its tests) don't depend on generated types.

export interface D1Result<T = Record<string, unknown>> { results: T[]; success: boolean; meta?: { changes?: number } }
export interface D1PreparedStatement {
  bind(...values: unknown[]): D1PreparedStatement;
  first<T = Record<string, unknown>>(): Promise<T | null>;
  all<T = Record<string, unknown>>(): Promise<D1Result<T>>;
  run(): Promise<D1Result>;
}
export interface D1Database {
  prepare(sql: string): D1PreparedStatement;
  batch(statements: D1PreparedStatement[]): Promise<D1Result[]>;
}
export interface R2ObjectBody {
  body: ReadableStream | null;
  size: number;
  httpEtag?: string;
  arrayBuffer(): Promise<ArrayBuffer>;
}
export interface R2Bucket {
  put(key: string, value: ArrayBuffer | Uint8Array | ReadableStream, options?: { httpMetadata?: { contentType?: string } }): Promise<unknown>;
  get(key: string): Promise<R2ObjectBody | null>;
  delete(key: string): Promise<void>;
}
export interface KVNamespace {
  get(key: string): Promise<string | null>;
  put(key: string, value: string, options?: { expirationTtl?: number }): Promise<void>;
  delete(key: string): Promise<void>;
}
export interface Fetcher { fetch(request: Request): Promise<Response> }

/** What the assistant needs from a language model provider. */
export interface AIClient {
  /** Returns the model's JSON reply as text, or null when the provider declined to answer. */
  complete(system: string, user: string, schema: Record<string, unknown>): Promise<string | null>;
}

export interface Env {
  DB: D1Database;
  CONTENT: R2Bucket;
  CACHE: KVNamespace;
  ASSETS?: Fetcher;
  ENVIRONMENT: string;
  PUBLIC_BASE_URL: string;
  ACCESS_TEAM_DOMAIN: string;
  ACCESS_AUD: string;
  SIGNING_KEY_ID: string;
  CONTENT_SIGNING_KEY?: string;
  AI_MODEL?: string;
  ANTHROPIC_API_KEY?: string;
  IP_HASH_SALT?: string;
  /** Development only: treat requests as this admin without Cloudflare Access. Ignored in production. */
  DEV_ADMIN_EMAIL?: string;
}

/** Things injected at runtime (and replaced in tests). */
export interface Deps {
  ai?: AIClient | null;
  now?: () => Date;
  verifyAccess?: (request: Request, env: Env) => Promise<string | null>;
}
