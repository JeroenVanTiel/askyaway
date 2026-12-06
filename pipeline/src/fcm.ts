import type { Moment } from "./moments/index.ts";

// FCM HTTP v1 sender. Messages are data-only and go to topic city_<id>; the payload is exactly
// push-payload.v1 (ids and enums, no text, no user data). The Google service account JSON comes
// from the FCM_SERVICE_ACCOUNT Workers secret and is never logged or put in an error message.
const SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
const JWT_LIFETIME_S = 3600;
const EXPIRY_SKEW_MS = 60_000;
const REQUEST_TIMEOUT_MS = 8000;

export class FcmError extends Error {
  constructor(
    public readonly code: "no_credentials" | "auth_failed" | "send_failed",
    message: string,
    public readonly status?: number,
  ) {
    super(message);
  }
}

export interface PushPayload {
  v: "1";
  city_id: string;
  moment_id: string;
  type: string;
  severity: "normal" | "severe";
}

export function pushPayload(cityId: string, moment: Pick<Moment, "id" | "type" | "severity">): PushPayload {
  return { v: "1", city_id: cityId, moment_id: moment.id, type: moment.type, severity: moment.severity };
}

export function buildMessage(cityId: string, moment: Pick<Moment, "id" | "type" | "severity">) {
  return {
    message: {
      topic: `city_${cityId}`,
      data: pushPayload(cityId, moment),
      android: { priority: moment.severity === "severe" ? ("high" as const) : ("normal" as const) },
      // Background delivery: the app wakes up and shows the local notification. APNs requires
      // priority 5 for content-available-only pushes.
      apns: {
        headers: { "apns-push-type": "background", "apns-priority": "5" },
        payload: { aps: { "content-available": 1 } },
      },
    },
  };
}

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
  token_uri: string;
}

function parseServiceAccount(raw: string | undefined): ServiceAccount {
  if (!raw) throw new FcmError("no_credentials", "FCM_SERVICE_ACCOUNT secret is not set");
  try {
    const sa = JSON.parse(raw) as Partial<ServiceAccount>;
    if (!sa.project_id || !sa.client_email || !sa.private_key) throw new Error("incomplete");
    return { project_id: sa.project_id, client_email: sa.client_email, private_key: sa.private_key, token_uri: sa.token_uri ?? "https://oauth2.googleapis.com/token" };
  } catch {
    throw new FcmError("no_credentials", "FCM_SERVICE_ACCOUNT is not a valid service account JSON");
  }
}

const b64url = (bytes: ArrayBuffer | Uint8Array): string => {
  let s = "";
  for (const b of bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes)) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};
const b64urlText = (text: string): string => b64url(new TextEncoder().encode(text));

async function signJwt(sa: ServiceAccount, nowMs: number): Promise<string> {
  const pem = sa.private_key.replace(/-----(BEGIN|END) PRIVATE KEY-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const iat = Math.floor(nowMs / 1000);
  const head = b64urlText(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64urlText(JSON.stringify({ iss: sa.client_email, scope: SCOPE, aud: sa.token_uri, iat, exp: iat + JWT_LIFETIME_S }));
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${head}.${claims}`));
  return `${head}.${claims}.${b64url(sig)}`;
}

// Token cache at module level: a Worker isolate serves many invocations and every cron run would
// otherwise fetch a new token. Keyed by service account so a rotated secret gets a fresh token.
const tokenCache = new Map<string, { token: string; expiresAtMs: number }>();
export const clearTokenCache = (): void => tokenCache.clear();

export interface FcmDeps {
  fetcher: typeof fetch;
  /** Contents of the FCM_SERVICE_ACCOUNT secret. */
  serviceAccount: string | undefined;
  now?: () => number;
}

export function createFcmSender(deps: FcmDeps) {
  const now = deps.now ?? Date.now;

  async function accessToken(sa: ServiceAccount, forceRefresh: boolean): Promise<string> {
    const cacheKey = `${sa.client_email}|${sa.private_key.length}|${sa.private_key.slice(-40)}`;
    const cached = tokenCache.get(cacheKey);
    if (!forceRefresh && cached && cached.expiresAtMs - EXPIRY_SKEW_MS > now()) return cached.token;

    let res: Response;
    try {
      const assertion = await signJwt(sa, now());
      res = await deps.fetcher(sa.token_uri, {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }).toString(),
        signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
      });
    } catch {
      throw new FcmError("auth_failed", "could not obtain an FCM access token");
    }
    if (!res.ok) throw new FcmError("auth_failed", `token endpoint answered ${res.status}`, res.status);
    const body = (await res.json()) as { access_token?: string; expires_in?: number };
    if (!body.access_token) throw new FcmError("auth_failed", "token endpoint returned no access_token");
    tokenCache.set(cacheKey, { token: body.access_token, expiresAtMs: now() + (body.expires_in ?? JWT_LIFETIME_S) * 1000 });
    return body.access_token;
  }

  async function post(sa: ServiceAccount, token: string, body: string): Promise<Response> {
    return deps.fetcher(`https://fcm.googleapis.com/v1/projects/${encodeURIComponent(sa.project_id)}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body,
      signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
    });
  }

  /** Sends one data-only message to the city's topic. Throws FcmError on failure. */
  async function sendMoment(cityId: string, moment: Pick<Moment, "id" | "type" | "severity">): Promise<void> {
    const sa = parseServiceAccount(deps.serviceAccount);
    const body = JSON.stringify(buildMessage(cityId, moment));
    let res: Response;
    try {
      res = await post(sa, await accessToken(sa, false), body);
      if (res.status === 401) res = await post(sa, await accessToken(sa, true), body);
    } catch (e) {
      if (e instanceof FcmError) throw e;
      throw new FcmError("send_failed", "FCM request failed");
    }
    if (!res.ok) throw new FcmError("send_failed", `FCM answered ${res.status}`, res.status);
  }

  return { sendMoment };
}
