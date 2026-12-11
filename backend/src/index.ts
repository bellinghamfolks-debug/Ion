import { anthropicClient } from "./ai.ts";
import { handle, housekeeping } from "./app.ts";
import type { Env } from "./env.ts";

export default {
  fetch(request: Request, env: Env): Promise<Response> {
    return handle(request, env, { ai: anthropicClient(env) });
  },
  async scheduled(_event: unknown, env: Env): Promise<void> {
    await housekeeping(env);
  },
};
