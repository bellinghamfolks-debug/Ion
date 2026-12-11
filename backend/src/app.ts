import type { Deps, Env } from "./env.ts";
import { errorResponse, HttpError, json } from "./lib/http.ts";
import { handleAdmin } from "./routes/admin.ts";
import { handlePublic } from "./routes/public.ts";

/** The whole HTTP surface. index.ts wires production dependencies; tests inject their own. */
export async function handle(request: Request, env: Env, deps: Deps = {}): Promise<Response> {
  const url = new URL(request.url);
  try {
    if (request.method === "OPTIONS") return new Response(null, { status: 204 });
    const response = (await handleAdmin(request, env, url, deps)) ?? (await handlePublic(request, env, url, deps));
    if (response) return response;
    if (url.pathname === "/admin" || url.pathname.startsWith("/admin/")) {
      if (!env.ASSETS) throw new HttpError(404, "not_found");
      // The dashboard's files live at the root of the assets directory; /admin/app.js -> /app.js.
      const assetUrl = new URL(url.pathname.replace(/^\/admin/, "") || "/", url);
      const asset = await env.ASSETS.fetch(new Request(assetUrl, request));
      const headers = new Headers(asset.headers);
      headers.set("Content-Security-Policy",
        "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'");
      headers.set("X-Content-Type-Options", "nosniff");
      headers.set("Referrer-Policy", "no-referrer");
      return new Response(asset.body, { status: asset.status, headers });
    }
    return json({ error: "not_found" }, 404);
  } catch (e) {
    return errorResponse(e);
  }
}

/** Daily housekeeping: old rate-limit windows and diagnostics older than 90 days. */
export async function housekeeping(env: Env, now = new Date()): Promise<void> {
  const cutoffWindow = Math.floor(now.getTime() / 1000) - 2 * 86_400;
  const cutoffDiag = new Date(now.getTime() - 90 * 86_400_000).toISOString();
  await env.DB.batch([
    env.DB.prepare("DELETE FROM rate_limits WHERE window_start < ?").bind(cutoffWindow),
    env.DB.prepare("DELETE FROM diagnostics WHERE received_at < ?").bind(cutoffDiag),
  ]);
}
