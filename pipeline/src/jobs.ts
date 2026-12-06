import type { Env } from "./env.ts";
import { createFcmSender } from "./fcm.ts";
import type { GdacsArea } from "./hazards/gdacs.ts";
import type { CityJobDeps } from "./process-city.ts";

/** Wires the city refresh job to the Worker bindings. FCM credentials come from the secret only. */
export function cityJobDeps(env: Env, fetcher: typeof fetch, areas: GdacsArea[]): CityJobDeps {
  return {
    fetcher,
    kv: env.REGISTRY,
    places: env.PLACES,
    events: env.PLACES,
    openMeteoKey: env.OPEN_METEO_KEY,
    metUserAgent: env.MET_USER_AGENT,
    sender: createFcmSender({ fetcher, serviceAccount: env.FCM_SERVICE_ACCOUNT }),
    areas,
  };
}
