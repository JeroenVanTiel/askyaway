import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const dir = join(dirname(fileURLToPath(import.meta.url)), "..", "recordings");

/** Raw upstream response captured once from the live API (see recordings/README.md). */
export function recording(name: string): unknown {
  return JSON.parse(readFileSync(join(dir, name), "utf8"));
}

export const MUNICH = { id: "2867714", name: "Munich", country: "DE", admin1: "Bavaria", lat: 48.1374, lon: 11.5755, tz: "Europe/Berlin" };
export const HAMBURG = { id: "2911298", name: "Hamburg", country: "DE", admin1: "Hamburg", lat: 53.5507, lon: 9.993, tz: "Europe/Berlin" };

export interface FetchCall {
  url: URL;
  headers: Headers;
}

/** A fetch stand-in: the handler picks the response per URL; every call is recorded. No network. */
export function fakeFetch(handler: (url: URL, init?: RequestInit) => Response | Promise<Response>) {
  const calls: FetchCall[] = [];
  const fetcher = (async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = new URL(typeof input === "string" ? input : input instanceof URL ? input.href : input.url);
    calls.push({ url, headers: new Headers(init?.headers) });
    return handler(url, init);
  }) as typeof fetch;
  return { fetcher, calls };
}

export const json = (body: unknown, status = 200): Response =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
