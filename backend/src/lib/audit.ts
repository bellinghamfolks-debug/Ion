import type { D1Database } from "../env.ts";
import { isoDate } from "./http.ts";

export interface Actor { email: string; role: string }

export function auditStatement(db: D1Database, actor: Actor, action: string, targetType: string, targetId: string,
  detail: Record<string, unknown> = {}, now = new Date()) {
  return db.prepare(
    "INSERT INTO audit_log (at, actor, role, action, target_type, target_id, detail) VALUES (?, ?, ?, ?, ?, ?, ?)",
  ).bind(isoDate(now), actor.email, actor.role, action, targetType, targetId, JSON.stringify(detail));
}

export async function audit(db: D1Database, actor: Actor, action: string, targetType: string, targetId: string,
  detail: Record<string, unknown> = {}, now = new Date()): Promise<void> {
  await auditStatement(db, actor, action, targetType, targetId, detail, now).run();
}
