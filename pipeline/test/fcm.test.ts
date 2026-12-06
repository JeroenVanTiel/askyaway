import { generateKeyPairSync, verify } from "node:crypto";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import Ajv2020 from "ajv/dist/2020.js";
import { beforeEach, describe, expect, it } from "vitest";
import { FcmError, buildMessage, clearTokenCache, createFcmSender, pushPayload } from "../src/fcm.ts";
import type { Moment } from "../src/moments/index.ts";
import { fakeFetch } from "./helpers/recordings.ts";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
// The published copy; the contract copy under epics/ is identical.
const schema = JSON.parse(readFileSync(join(root, "schemas", "push-payload.v1.schema.json"), "utf8"));
const validatePayload = new Ajv2020({ allErrors: true, strict: false }).compile(schema);

const { privateKey, publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
const serviceAccount = JSON.stringify({
  type: "service_account",
  project_id: "meanwhile-test",
  client_email: "push@meanwhile-test.iam.gserviceaccount.com",
  private_key: privateKey.export({ type: "pkcs8", format: "pem" }),
  token_uri: "https://oauth2.googleapis.com/token",
});

const storm: Moment = { id: "2867714-storm-2026-12-06", type: "storm", severity: "normal", at: "2026-12-06T12:00:00Z" };
const quake: Moment = { id: "2867714-earthquake-2026-12-06-us1", type: "earthquake", severity: "severe", at: "2026-12-06T12:00:00Z" };

const b64urlJson = (s: string) => JSON.parse(Buffer.from(s, "base64url").toString("utf8"));

/** OAuth and FCM stand-ins. `tokenTtl` is expires_in of each token issued. */
function upstream(opts: { tokenTtl?: number; sendStatus?: () => number } = {}) {
  let issued = 0;
  const sent: Array<{ auth: string | null; body: any }> = [];
  const f = fakeFetch(async (url, init) => {
    if (url.hostname === "oauth2.googleapis.com") {
      issued++;
      return Response.json({ access_token: `tok-${issued}`, expires_in: opts.tokenTtl ?? 3600, token_type: "Bearer" });
    }
    if (url.hostname === "fcm.googleapis.com") {
      sent.push({ auth: new Headers(init?.headers).get("authorization"), body: JSON.parse(String(init?.body)) });
      const status = opts.sendStatus?.() ?? 200;
      return status === 200 ? Response.json({ name: "projects/meanwhile-test/messages/1" }) : new Response("{}", { status });
    }
    throw new Error(`unexpected request to ${url.hostname}`);
  });
  return { ...f, sent, tokens: () => issued };
}

beforeEach(() => clearTokenCache());

describe("push payload (push-payload.v1)", () => {
  it("validates, with exactly the five string fields", () => {
    for (const m of [storm, quake]) {
      const p = pushPayload("2867714", m);
      expect(validatePayload(p), JSON.stringify(validatePayload.errors)).toBe(true);
      expect(Object.keys(p).sort()).toEqual(["city_id", "moment_id", "severity", "type", "v"]);
      expect(Object.values(p).every((v) => typeof v === "string")).toBe(true);
    }
  });

  it("rejects extra properties (additionalProperties false is enforced by the schema)", () => {
    expect(validatePayload({ ...pushPayload("1", storm), display_name: "Lena" })).toBe(false);
  });

  it("carries nothing but ids and enums: no moment data, no text", () => {
    const withData: Moment = { ...quake, data: { mag: 6, distance_km: 10 } };
    const p = pushPayload("2867714", withData);
    expect(JSON.stringify(p)).not.toContain("mag");
  });
});

describe("FCM message", () => {
  it("targets topic city_<id>", () => {
    expect(buildMessage("2867714", storm).message.topic).toBe("city_2867714");
  });

  it("is data-only: no notification block anywhere", () => {
    for (const m of [storm, quake]) {
      const json = JSON.stringify(buildMessage("2867714", m));
      expect(json).not.toContain('"notification"');
      expect(json).not.toContain('"alert"');
    }
  });

  it("sets high Android priority for severe moments only", () => {
    expect(buildMessage("1", quake).message.android.priority).toBe("high");
    expect(buildMessage("1", storm).message.android.priority).toBe("normal");
  });

  it("asks iOS for a background delivery (content-available) so the client shows the local notification", () => {
    const apns = buildMessage("1", quake).message.apns;
    expect(apns.payload.aps).toEqual({ "content-available": 1 });
    expect(apns.headers["apns-push-type"]).toBe("background");
    expect(apns.headers["apns-priority"]).toBe("5");
  });

  it("its data member is the validated payload", () => {
    expect(validatePayload(buildMessage("2867714", quake).message.data)).toBe(true);
  });
});

describe("sender", () => {
  it("signs an RS256 JWT with the service account key and exchanges it for a token", async () => {
    const u = upstream();
    const sender = createFcmSender({ fetcher: u.fetcher, serviceAccount, now: () => 1_800_000_000_000 });
    await sender.sendMoment("2867714", storm);

    const tokenCall = u.calls.find((c) => c.url.hostname === "oauth2.googleapis.com")!;
    expect(tokenCall).toBeDefined();
    const sent = u.sent[0]!;
    expect(sent.auth).toBe("Bearer tok-1");

    // Re-run capturing the assertion body to check the JWT itself.
    clearTokenCache();
    let assertion = "";
    const f = fakeFetch(async (url, init) => {
      if (url.hostname === "oauth2.googleapis.com") {
        const form = new URLSearchParams(String(init?.body));
        expect(form.get("grant_type")).toBe("urn:ietf:params:oauth:grant-type:jwt-bearer");
        assertion = form.get("assertion")!;
        return Response.json({ access_token: "t", expires_in: 3600 });
      }
      return Response.json({ name: "n" });
    });
    await createFcmSender({ fetcher: f.fetcher, serviceAccount, now: () => 1_800_000_000_000 }).sendMoment("1", storm);
    const [h, c, s] = assertion.split(".") as [string, string, string];
    expect(b64urlJson(h)).toEqual({ alg: "RS256", typ: "JWT" });
    const claims = b64urlJson(c);
    expect(claims).toMatchObject({
      iss: "push@meanwhile-test.iam.gserviceaccount.com",
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: 1_800_000_000,
    });
    expect(claims.exp).toBeGreaterThan(claims.iat);
    expect(verify("RSA-SHA256", Buffer.from(`${h}.${c}`), publicKey, Buffer.from(s, "base64url"))).toBe(true);
  });

  it("posts to the project's FCM v1 endpoint with the bearer token", async () => {
    const u = upstream();
    await createFcmSender({ fetcher: u.fetcher, serviceAccount }).sendMoment("2867714", quake);
    const call = u.calls.find((c) => c.url.hostname === "fcm.googleapis.com")!;
    expect(call.url.pathname).toBe("/v1/projects/meanwhile-test/messages:send");
    expect(u.sent[0]!.body.message.topic).toBe("city_2867714");
    expect(validatePayload(u.sent[0]!.body.message.data)).toBe(true);
  });

  it("caches the OAuth token until it expires", async () => {
    let t = 1_800_000_000_000;
    const u = upstream({ tokenTtl: 3600 });
    const sender = createFcmSender({ fetcher: u.fetcher, serviceAccount, now: () => t });
    await sender.sendMoment("1", storm);
    await sender.sendMoment("2", storm);
    t += 30 * 60_000;
    await sender.sendMoment("3", storm);
    expect(u.tokens()).toBe(1);
    t += 40 * 60_000; // 70 minutes after issue: expired
    await sender.sendMoment("4", storm);
    expect(u.tokens()).toBe(2);
    expect(u.sent.map((s) => s.auth)).toEqual(["Bearer tok-1", "Bearer tok-1", "Bearer tok-1", "Bearer tok-2"]);
  });

  it("shares the cache between sender instances (Worker isolates are reused)", async () => {
    const u = upstream();
    await createFcmSender({ fetcher: u.fetcher, serviceAccount }).sendMoment("1", storm);
    await createFcmSender({ fetcher: u.fetcher, serviceAccount }).sendMoment("2", storm);
    expect(u.tokens()).toBe(1);
  });

  it("refreshes the token once when FCM answers 401", async () => {
    let n = 0;
    const u = upstream({ sendStatus: () => (++n === 1 ? 401 : 200) });
    await createFcmSender({ fetcher: u.fetcher, serviceAccount }).sendMoment("1", storm);
    expect(u.tokens()).toBe(2);
    expect(u.sent.map((s) => s.auth)).toEqual(["Bearer tok-1", "Bearer tok-2"]);
  });

  it("throws FcmError on other failures, without leaking the credential", async () => {
    const u = upstream({ sendStatus: () => 500 });
    const err = await createFcmSender({ fetcher: u.fetcher, serviceAccount }).sendMoment("1", storm).catch((e) => e);
    expect(err).toBeInstanceOf(FcmError);
    expect(String(err.message)).not.toContain("PRIVATE KEY");
  });

  it("fails clearly without a service account secret, and makes no request", async () => {
    const u = upstream();
    const err = await createFcmSender({ fetcher: u.fetcher, serviceAccount: undefined }).sendMoment("1", storm).catch((e) => e);
    expect(err).toBeInstanceOf(FcmError);
    expect(err.code).toBe("no_credentials");
    expect(u.calls).toHaveLength(0);
  });

  it("fails clearly on malformed secret JSON", async () => {
    const u = upstream();
    const err = await createFcmSender({ fetcher: u.fetcher, serviceAccount: "{not json" }).sendMoment("1", storm).catch((e) => e);
    expect(err.code).toBe("no_credentials");
  });
});
