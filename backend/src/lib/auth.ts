import type { D1Database, Env } from "../env.ts";
import { fromBase64, HttpError } from "./http.ts";
import { isRole, type Role } from "./rbac.ts";

export interface AdminUser { email: string; role: Role; displayName: string }

interface Jwk { kid: string; kty: string; n: string; e: string; alg?: string }
let jwksCache: { domain: string; keys: Jwk[]; fetchedAt: number } | null = null;

function b64urlDecode(s: string): Uint8Array {
  const pad = s.length % 4 === 0 ? "" : "=".repeat(4 - (s.length % 4));
  return fromBase64(s.replace(/-/g, "+").replace(/_/g, "/") + pad);
}

async function accessKeys(teamDomain: string): Promise<Jwk[]> {
  const fresh = jwksCache && jwksCache.domain === teamDomain && Date.now() - jwksCache.fetchedAt < 10 * 60_000;
  if (fresh) return jwksCache!.keys;
  const res = await fetch(`https://${teamDomain}/cdn-cgi/access/certs`);
  if (!res.ok) throw new HttpError(503, "access_unavailable");
  const body = (await res.json()) as { keys: Jwk[] };
  jwksCache = { domain: teamDomain, keys: body.keys, fetchedAt: Date.now() };
  return body.keys;
}

/**
 * Verifies the Cloudflare Access JWT (RS256) sent in Cf-Access-Jwt-Assertion and returns the email.
 * Checks signature, audience, issuer and expiry. Returns null when the request carries no valid token.
 */
export async function verifyAccessJwt(request: Request, env: Env): Promise<string | null> {
  const token = request.headers.get("Cf-Access-Jwt-Assertion");
  if (!token) return null;
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  const header = JSON.parse(new TextDecoder().decode(b64urlDecode(parts[0]))) as { kid?: string; alg?: string };
  if (header.alg !== "RS256") return null;
  const jwk = (await accessKeys(env.ACCESS_TEAM_DOMAIN)).find((k) => k.kid === header.kid);
  if (!jwk) return null;
  const key = await crypto.subtle.importKey("jwk", { kty: jwk.kty, n: jwk.n, e: jwk.e, alg: "RS256", ext: true },
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  const ok = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, b64urlDecode(parts[2]),
    new TextEncoder().encode(`${parts[0]}.${parts[1]}`));
  if (!ok) return null;
  const claims = JSON.parse(new TextDecoder().decode(b64urlDecode(parts[1]))) as
    { aud?: string | string[]; iss?: string; exp?: number; nbf?: number; email?: string };
  const now = Math.floor(Date.now() / 1000);
  const aud = Array.isArray(claims.aud) ? claims.aud : [claims.aud];
  if (!aud.includes(env.ACCESS_AUD)) return null;
  if (claims.iss !== `https://${env.ACCESS_TEAM_DOMAIN}`) return null;
  if (!claims.exp || claims.exp < now || (claims.nbf && claims.nbf > now + 60)) return null;
  return claims.email?.toLowerCase() ?? null;
}

/** Resolves the signed-in admin and their role, or throws 401/403. */
export async function requireAdmin(request: Request, env: Env,
  verify: (r: Request, e: Env) => Promise<string | null> = verifyAccessJwt): Promise<AdminUser> {
  let email = await verify(request, env);
  if (!email && env.ENVIRONMENT === "development" && env.DEV_ADMIN_EMAIL) email = env.DEV_ADMIN_EMAIL.toLowerCase();
  if (!email) throw new HttpError(401, "unauthenticated", "Sign in through Cloudflare Access");
  return loadAdmin(env.DB, email);
}

export async function loadAdmin(db: D1Database, email: string): Promise<AdminUser> {
  const row = await db.prepare("SELECT email, role, display_name, disabled FROM admin_users WHERE email = ?")
    .bind(email).first<{ email: string; role: string; display_name: string; disabled: number }>();
  if (!row || row.disabled || !isRole(row.role)) throw new HttpError(403, "not_an_admin", "This account has no admin role");
  return { email: row.email, role: row.role, displayName: row.display_name };
}
