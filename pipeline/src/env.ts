import type { KVNamespace, R2Bucket } from "@cloudflare/workers-types";

/** Messages on the rebuild queue: only the city id, nothing else. */
export interface RebuildMessage {
  city_id: string;
}

/** Worker bindings. Secrets are optional here: they are referenced by name only. */
export interface Env {
  PLACES: R2Bucket;
  REGISTRY: KVNamespace;
  REBUILD_QUEUE: { send(message: RebuildMessage): Promise<unknown> };
  MET_USER_AGENT?: string;
  BUILD_VERSION?: string;
  /** Feature flag hazards_gdacs: "true" or "on" enables GDACS alerts. Off when absent. */
  hazards_gdacs?: string;
  /** Secret, optional: commercial Open-Meteo key. The free endpoint is used when absent. */
  OPEN_METEO_KEY?: string;
  /** Secret, used from S06 (FCM topic messages). */
  FCM_SERVICE_ACCOUNT?: string;
}
