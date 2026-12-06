import type { ScheduledController } from "@cloudflare/workers-types";
import type { CityMeta } from "../build.ts";
import type { Env } from "../env.ts";
import { createFcmSender } from "../fcm.ts";
import { createMetrics } from "../metrics.ts";
import { earthquakeWatch } from "./earthquake.ts";
import { prune } from "./prune.ts";
import { refreshActiveCities } from "./refresh.ts";

/** Schedules per spec 7.2; the same strings are in wrangler.toml [triggers]. */
export const CRON = {
  refresh_active_cities: "0 */3 * * *",
  earthquake_watch: "*/10 * * * *",
  prune: "0 3 * * *",
} as const;

export interface CronDeps {
  lookup: (id: string) => CityMeta | null;
  fetcher?: typeof fetch;
  now?: () => number;
}

/** Cron entry point: runs the job registered for `controller.cron`. Unknown schedules do nothing. */
export function createScheduled(deps: CronDeps) {
  const baseFetcher = deps.fetcher ?? ((input, init) => fetch(input, init));
  const now = deps.now ?? Date.now;
  return async (controller: Pick<ScheduledController, "cron">, env: Env): Promise<void> => {
    const metrics = createMetrics(env.REGISTRY, baseFetcher, now());
    const fetcher = metrics.fetch;
    try {
      await run(controller.cron, env, fetcher);
    } finally {
      await metrics.flush();
    }
  };

  async function run(cron: string, env: Env, fetcher: typeof fetch): Promise<void> {
    switch (cron) {
      case CRON.refresh_active_cities:
        await refreshActiveCities(env, now());
        break;
      case CRON.earthquake_watch:
        await earthquakeWatch(
          { env, fetcher, lookup: deps.lookup, sender: createFcmSender({ fetcher, serviceAccount: env.FCM_SERVICE_ACCOUNT }) },
          now(),
        );
        break;
      case CRON.prune:
        await prune(env, now());
        break;
    }
  }
}
