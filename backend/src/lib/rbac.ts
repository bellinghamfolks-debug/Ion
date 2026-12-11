import { HttpError } from "./http.ts";

export type Role = "owner" | "editor" | "reviewer" | "viewer";
export const ROLES: Role[] = ["owner", "editor", "reviewer", "viewer"];

export type Permission =
  | "read"
  | "content.write"      // create items, upload drafts, submit for review
  | "content.review"     // approve or reject a version someone else submitted
  | "content.publish"    // publish approved versions and sign a new manifest
  | "announcements.write"
  | "announcements.publish"
  | "config.write"       // flags and config values
  | "users.write"
  | "audit.read"
  | "diagnostics.read";

const MATRIX: Record<Role, Permission[]> = {
  owner: ["read", "content.write", "content.review", "content.publish", "announcements.write",
    "announcements.publish", "config.write", "users.write", "audit.read", "diagnostics.read"],
  editor: ["read", "content.write", "announcements.write", "diagnostics.read"],
  reviewer: ["read", "content.review", "content.publish", "announcements.publish", "audit.read"],
  viewer: ["read"],
};

export function can(role: Role, permission: Permission): boolean {
  return MATRIX[role]?.includes(permission) ?? false;
}

export function permissionsOf(role: Role): Permission[] {
  return [...(MATRIX[role] ?? [])];
}

export function assertCan(role: Role, permission: Permission): void {
  if (!can(role, permission)) throw new HttpError(403, "forbidden", `Your role (${role}) can't do ${permission}`);
}

export function isRole(v: unknown): v is Role {
  return typeof v === "string" && (ROLES as string[]).includes(v);
}
