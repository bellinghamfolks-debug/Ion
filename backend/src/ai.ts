import Anthropic from "@anthropic-ai/sdk";
import type { AIClient, Env } from "./env.ts";

/**
 * Assistant model client. The model is read from AI_MODEL and has no default, so
 * the assistant stays off until you choose the model for your account.
 */
export function anthropicClient(env: Env): AIClient | null {
  if (!env.ANTHROPIC_API_KEY || !env.AI_MODEL) return null;
  const client = new Anthropic({ apiKey: env.ANTHROPIC_API_KEY });
  const model = env.AI_MODEL;
  return {
    async complete(system, user, schema) {
      try {
        const response = await client.messages.create({
          model,
          max_tokens: 16000,
          system,
          messages: [{ role: "user", content: user }],
          output_config: { format: { type: "json_schema", schema } },
        });
        if (response.stop_reason === "refusal") return null;
        let text = "";
        for (const block of response.content) {
          if (block.type === "text") text += block.text;
        }
        return text;
      } catch (error) {
        if (error instanceof Anthropic.RateLimitError) {
          console.warn("Assistant provider rate limited");
        } else if (error instanceof Anthropic.APIError) {
          console.error(`Assistant provider error ${error.status}`);
        } else {
          console.error("Assistant provider unreachable");
        }
        throw error;
      }
    },
  };
}
