// Deployment configuration. The production domain is not decided yet (OQ-01), so every value has a
// safe placeholder on the reserved .invalid TLD. Override with PUBLIC_* variables at build time.
const env = import.meta.env;

export const SITE_URL: string = env.PUBLIC_SITE_URL ?? "https://meanwhile.example.invalid";
/** Base URL of the pipeline data host; place files live at `${DATA_BASE_URL}/v1/places/<id>.json`. */
export const DATA_BASE_URL: string = (env.PUBLIC_DATA_BASE_URL ?? "https://data.example.invalid").replace(/\/+$/, "");
export const APP_STORE_URL: string = env.PUBLIC_APP_STORE_URL ?? "https://apps.example.invalid/ios/meanwhile";
export const PLAY_STORE_URL: string = env.PUBLIC_PLAY_STORE_URL ?? "https://play.example.invalid/store/apps/meanwhile";

export function placeFileUrl(cityId: string): string {
  return `${DATA_BASE_URL}/v1/places/${cityId}.json`;
}
