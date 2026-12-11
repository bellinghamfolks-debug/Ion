import type { D1Database } from "../env.ts";

/** Increments an anonymous daily counter (no user identifiers are stored). */
export async function countUsage(db: D1Database, metric: string, now = new Date()): Promise<void> {
  const day = now.toISOString().slice(0, 10);
  await db.prepare(
    "INSERT INTO usage_daily (day, metric, count) VALUES (?, ?, 1) ON CONFLICT(day, metric) DO UPDATE SET count = count + 1",
  ).bind(day, metric).run();
}
