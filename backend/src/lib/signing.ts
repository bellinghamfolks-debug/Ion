import { base64, fromBase64, HttpError } from "./http.ts";

let cached: { pkcs8: string; key: CryptoKey } | null = null;

/** Imports the Ed25519 private key (base64 PKCS#8) kept in the CONTENT_SIGNING_KEY secret. */
export async function signingKey(pkcs8B64: string | undefined): Promise<CryptoKey> {
  if (!pkcs8B64) throw new HttpError(503, "signing_key_missing", "Set the CONTENT_SIGNING_KEY secret first");
  if (cached?.pkcs8 === pkcs8B64) return cached.key;
  const key = await crypto.subtle.importKey("pkcs8", fromBase64(pkcs8B64), { name: "Ed25519" }, false, ["sign"]);
  cached = { pkcs8: pkcs8B64, key };
  return key;
}

/** Signs the exact payload bytes; the app verifies with Curve25519.Signing.PublicKey. */
export async function signPayload(payload: Uint8Array, pkcs8B64: string | undefined): Promise<string> {
  const key = await signingKey(pkcs8B64);
  const sig = await crypto.subtle.sign({ name: "Ed25519" }, key, payload);
  return base64(sig);
}
