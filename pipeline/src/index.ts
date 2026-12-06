import type { Env } from "./env.ts";

// Entry point. The router and queue consumer are wired in T034.
export default {
  async fetch(_request: Request, _env: Env): Promise<Response> {
    return new Response(JSON.stringify({ error: "unknown_city" }), {
      status: 404,
      headers: { "Content-Type": "application/json" },
    });
  },
};
