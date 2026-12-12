// Deployment configuration. The production domain is askyaway.app (registered 2026-12-11); the data
// host is the pipeline worker at data.askyaway.app (live 2026-12-12). Store links keep safe
// placeholders on the reserved .invalid TLD until they exist.
// Override with PUBLIC_* variables at build time.
const env = import.meta.env;

export const SITE_URL: string = env.PUBLIC_SITE_URL ?? "https://askyaway.app";
/** Base URL of the pipeline data host; place files live at `${DATA_BASE_URL}/v1/places/<id>.json`. */
export const DATA_BASE_URL: string = (env.PUBLIC_DATA_BASE_URL ?? "https://data.askyaway.app").replace(/\/+$/, "");
export const APP_STORE_URL: string = env.PUBLIC_APP_STORE_URL ?? "https://apps.example.invalid/ios/askyaway";
export const PLAY_STORE_URL: string = env.PUBLIC_PLAY_STORE_URL ?? "https://play.example.invalid/store/apps/askyaway";

export function placeFileUrl(cityId: string): string {
  return `${DATA_BASE_URL}/v1/places/${cityId}.json`;
}
