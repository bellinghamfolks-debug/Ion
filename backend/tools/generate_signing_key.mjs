// Creates the Ed25519 key pair that signs content manifests.
//
//   node tools/generate_signing_key.mjs
//
// It prints two values:
//   1. CONTENT_SIGNING_KEY: the private key (base64 PKCS8). Store it only as a Worker secret:
//        npx wrangler secret put CONTENT_SIGNING_KEY
//   2. CONTENT_PUBLIC_KEY: the public key (base64, 32 raw bytes). Put it in ios/Config/Base.xcconfig.
//
// Nothing is written to disk. Keep the private key out of git and out of chat.
import { webcrypto as crypto } from "node:crypto";

const pair = await crypto.subtle.generateKey({ name: "Ed25519" }, true, ["sign", "verify"]);
const pkcs8 = Buffer.from(await crypto.subtle.exportKey("pkcs8", pair.privateKey)).toString("base64");
const raw = Buffer.from(await crypto.subtle.exportKey("raw", pair.publicKey)).toString("base64");

console.log("CONTENT_SIGNING_KEY (secret, for wrangler secret put):");
console.log(pkcs8);
console.log("");
console.log("CONTENT_PUBLIC_KEY (public, for ios/Config/Base.xcconfig):");
console.log(raw);
