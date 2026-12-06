import { Miniflare } from "miniflare";
import type { KVNamespace, R2Bucket } from "@cloudflare/workers-types";
import type { Env, RebuildMessage } from "../../src/env.ts";

export interface TestBindings {
  env: Env;
  /** Messages sent to REBUILD_QUEUE, in order. */
  queued: RebuildMessage[];
  dispose: () => Promise<void>;
}

/** Real R2 and KV from Miniflare (in memory); the queue is a recorder. No network access. */
export async function createBindings(vars: Partial<Env> = {}): Promise<TestBindings> {
  const mf = new Miniflare({
    modules: true,
    script: "export default { fetch() { return new Response('ok'); } }",
    compatibilityDate: "2026-07-01",
    r2Buckets: ["PLACES"],
    kvNamespaces: ["REGISTRY"],
  });
  await mf.ready;
  const queued: RebuildMessage[] = [];
  const env: Env = {
    PLACES: (await mf.getR2Bucket("PLACES")) as unknown as R2Bucket,
    REGISTRY: (await mf.getKVNamespace("REGISTRY")) as unknown as KVNamespace,
    REBUILD_QUEUE: {
      async send(message: RebuildMessage) {
        queued.push(message);
      },
    },
    ...vars,
  };
  return { env, queued, dispose: () => mf.dispose() };
}
