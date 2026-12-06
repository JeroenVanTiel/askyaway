import type { R2Bucket } from "@cloudflare/workers-types";
import { buildAndStore, existingMoments, type BuildDeps, type CityMeta, type PlaceFile } from "./build.ts";
import { loadEventLog, noSnowInPrevious120Days, recordMoments, recordSnow, saveEventLog } from "./event-log.ts";
import { FcmError } from "./fcm.ts";
import { alertsForCity, type GdacsArea } from "./hazards/gdacs.ts";
import { dedupeMoments, evaluateRules, type DailyForecast, type Moment } from "./moments/index.ts";

const MS_PER_DAY = 86_400_000;
export const PLACE_MOMENT_DAYS = 7;
/** Keeps the place file well under its 24000 byte cap. */
export const MAX_PLACE_MOMENTS = 20;

export interface MomentSender {
  sendMoment(cityId: string, moment: Pick<Moment, "id" | "type" | "severity">): Promise<void>;
}

export interface CityJobDeps extends BuildDeps {
  /** Bucket holding the event logs (the same one as the place files). */
  events: Pick<R2Bucket, "get" | "put">;
  sender: MomentSender;
  /** GDACS orange/red areas for this run; empty when the flag is off. */
  areas: GdacsArea[];
  onPushError?: (cityId: string, momentId: string, error: unknown) => void;
}

/** Moments of the last 7 days, newest first, as published in the place file. */
export function publishedMoments(moments: Moment[], nowMs: number): Moment[] {
  return moments
    .filter((m) => nowMs - Date.parse(m.at) < PLACE_MOMENT_DAYS * MS_PER_DAY)
    .sort((a, b) => Date.parse(b.at) - Date.parse(a.at))
    .slice(0, MAX_PLACE_MOMENTS);
}

/** Sends each moment to the city's topic. A failed push is reported and does not stop the others. */
export async function pushMoments(deps: Pick<CityJobDeps, "sender" | "onPushError">, cityId: string, moments: Moment[]): Promise<number> {
  let sent = 0;
  for (const m of moments) {
    try {
      await deps.sender.sendMoment(cityId, m);
      sent++;
    } catch (e) {
      deps.onPushError?.(cityId, m.id, e instanceof FcmError ? e.code : e);
    }
  }
  return sent;
}

/**
 * The refresh job for one city: rebuild the place file with fresh moments, record them in the event
 * log, then push the new ones. Ids are deterministic and the log is saved before pushing, so a
 * retried job never pushes a moment twice (at-most-once: a push that fails is not retried).
 */
export async function processCity(deps: CityJobDeps, city: CityMeta, nowMs: number): Promise<{ file: PlaceFile; fresh: Moment[]; pushed: number }> {
  const log = await loadEventLog(deps.events, city.id, nowMs);
  const previous = await existingMoments(deps.places, city.id);
  let fresh: Moment[] = [];

  const file = await buildAndStore(
    {
      ...deps,
      momentsFor: async ({ weather, days }) => {
        const outlook = weather.outlook;
        const snowfall = outlook?.snowfallLast3hCm ?? 0;
        recordSnow(log, nowMs, snowfall);
        // The history check costs an upstream call, so it only runs while it is snowing.
        const noSnow = snowfall > 0 ? await noSnowInPrevious120Days({ fetcher: deps.fetcher }, city, log, nowMs) : true;
        const daily: DailyForecast[] = outlook?.daily ?? [];
        const candidates = evaluateRules({
          city,
          nowMs,
          snowfallLast3hCm: snowfall,
          noSnowInLast120d: noSnow,
          daily,
          maxGustNext24hKmh: outlook?.maxGustNext24hKmh ?? 0,
          days,
          quakes: [], // earthquake_watch owns earthquakes
          hazards: alertsForCity(deps.areas, city),
        });
        fresh = dedupeMoments(candidates, [...log.moments, ...previous], nowMs);
        return publishedMoments([...fresh, ...previous], nowMs);
      },
    },
    city,
    nowMs,
  );

  recordMoments(log, fresh);
  await saveEventLog(deps.events, city.id, log, nowMs);
  const pushed = await pushMoments(deps, city.id, fresh);
  return { file, fresh, pushed };
}
