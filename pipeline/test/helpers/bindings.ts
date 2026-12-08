import { Miniflare } from "miniflare";
import type { KVNamespace, R2Bucket } from "@cloudflare/workers-types";
import type { Env, RebuildMessage } from "../../src/env.ts";

export interface TestBindings {
  env: Env;
  /** Messages sent to REBUILD_QUEUE, in order. */
  queued: RebuildMessage[];
  /** Size of each sendBatch call. */
  batches: number[];
  dispose: () => Promise<void>;
}

/** Real R2 and KV from Miniflare (in memory); the queue is a recorder. No network access. */
export async function createBindings(vars: Partial<Env> = {}): Promise<TestBindings> {
  const mf = new Miniflare({
    workers: [
      {
        config: {
          name: "test",
          compatibilityDate: "2026-07-01",
          manifest: {
            mainModule: "index.js",
            modulesRoot: "/",
            modules: {
              "index.js": { type: "esm", contents: "export default { fetch() { return new Response('ok'); } }" },
            },
          },
          env: { PLACES: { type: "r2" }, REGISTRY: { type: "kv" } },
        },
      },
    ],
  });
  await mf.ready;
  const queued: RebuildMessage[] = [];
  const batches: number[] = [];
  const env: Env = {
    PLACES: (await mf.getR2Bucket("PLACES")) as unknown as R2Bucket,
    REGISTRY: (await mf.getKVNamespace("REGISTRY")) as unknown as KVNamespace,
    REBUILD_QUEUE: {
      async send(message: RebuildMessage) {
        queued.push(message);
      },
      async sendBatch(messages: Array<{ body: RebuildMessage }>) {
        batches.push(messages.length);
        for (const m of messages) queued.push(m.body);
      },
    },
    ...vars,
  };
  return { env, queued, batches, dispose: () => mf.dispose() };
}
