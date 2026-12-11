import type { D1Database } from "../env.ts";
import { HttpError } from "./http.ts";

/** Fixed-window counter in D1. Throws 429 when the limit is passed. */
export async function rateLimit(db: D1Database, bucket: string, limit: number, windowSeconds: number, now = new Date()): Promise<void> {
  const windowStart = Math.floor(now.getTime() / 1000 / windowSeconds) * windowSeconds;
  const row = await db.prepare(
    `INSERT INTO rate_limits (bucket, window_start, count) VALUES (?, ?, 1)
     ON CONFLICT(bucket, window_start) DO UPDATE SET count = count + 1
     RETURNING count`,
  ).bind(bucket, windowStart).first<{ count: number }>();
  if ((row?.count ?? 0) > limit) {
    throw new HttpError(429, "rate_limited", "Too many requests, try again later");
  }
}

export async function clientKey(request: Request, salt: string | undefined): Promise<string> {
  const ip = request.headers.get("CF-Connecting-IP") ?? "unknown";
  const data = new TextEncoder().encode(`${salt ?? ""}:${ip}`);
  const digest = await crypto.subtle.digest("SHA-256", data);
  return [...new Uint8Array(digest)].slice(0, 12).map((b) => b.toString(16).padStart(2, "0")).join("");
}
