import { describe, expect, it, vi } from "vitest";
import { loadIndexRows, main, mockPipeline, placeFileValidator, projectMonthly, runM0, sampleCityIds } from "./m0-run.ts";

describe("sampleCityIds", () => {
  const rows = loadIndexRows();

  it("returns 500 distinct, deterministic ids from the real index", () => {
    const a = sampleCityIds(rows, 500);
    expect(a).toHaveLength(500);
    expect(new Set(a).size).toBe(500);
    expect(sampleCityIds(rows, 500)).toEqual(a);
  });

  it("starts with the most populous city and never exceeds the index", () => {
    const top = [...rows].sort((x, y) => y.population - x.population)[0]!;
    expect(sampleCityIds(rows, 10)[0]).toBe(String(top.id));
    expect(sampleCityIds(rows.slice(0, 3), 500)).toHaveLength(3);
  });
});

describe("runM0 against the mock pipeline", () => {
  const ids = sampleCityIds(loadIndexRows(), 500);

  it("requests all cities, validates every file and reports upstream totals", async () => {
    const report = await runM0({ baseUrl: "https://mock.invalid", ids, concurrency: 10, fetcher: mockPipeline(), validate: placeFileValidator() });
    expect(report.requested).toBe(500);
    expect(report.ok).toBe(500);
    expect(report.failed).toEqual([]);
    expect(report.upstreamCalls).toEqual({ open_meteo: 500, nager: 500 });
    expect(report.p95Ms).toBeGreaterThanOrEqual(report.p50Ms);
  });

  it("reports failures: bad status, invalid file, network error", async () => {
    const good = mockPipeline();
    const fetcher = (async (input: RequestInfo | URL) => {
      const u = String(input);
      if (u.endsWith(`/${ids[0]}.json`)) return new Response("x", { status: 503 });
      if (u.endsWith(`/${ids[1]}.json`)) return Response.json({ v: 1 });
      if (u.endsWith(`/${ids[2]}.json`)) throw new Error("reset");
      return good(input);
    }) as typeof fetch;
    const r = await runM0({ baseUrl: "https://mock.invalid", ids: ids.slice(0, 5), concurrency: 2, fetcher, validate: placeFileValidator() });
    expect(r.ok).toBe(2);
    expect(r.failed.map((f) => f.reason).sort()).toEqual(["fails place-file.v1", "reset", "status 503"]);
  });
});

describe("projectMonthly", () => {
  const report = { requested: 500, ok: 500, failed: [], durationMs: 1, p50Ms: 1, p95Ms: 1, upstreamCalls: { open_meteo: 500, met_norway: 0 }, oversize: 0 };

  it("projects calls without inventing a price", () => {
    const [small, large] = projectMonthly(report, { refreshesPerDay: 8 });
    expect(small!.monthlyWeatherCalls).toBe(1 * 8 * 30 * 1000);
    expect(large!.monthlyWeatherCalls).toBe(1 * 8 * 30 * 100_000);
    expect(small!.monthlyEur).toBeNull();
    expect(small!.withinNfr003).toBeNull();
  });

  it("compares against NFR-003 only when a price is given", () => {
    const [small, large] = projectMonthly(report, { refreshesPerDay: 8, pricePer1kCallsEur: 0.01 });
    expect(small!.monthlyEur).toBeCloseTo(2.4);
    expect(small!.withinNfr003).toBe(true);
    expect(large!.monthlyEur).toBeCloseTo(240);
    expect(large!.withinNfr003).toBe(true);
    expect(projectMonthly(report, { refreshesPerDay: 8, pricePer1kCallsEur: 0.02 })[1]!.withinNfr003).toBe(false);
  });
});

describe("cli", () => {
  it("refuses to run live without a base url and makes no request", async () => {
    const spy = vi.spyOn(console, "error").mockImplementation(() => {});
    const net = vi.spyOn(globalThis, "fetch");
    expect(await main([])).toBe(2);
    expect(net).not.toHaveBeenCalled();
    spy.mockRestore();
    net.mockRestore();
  });

  it("--mock completes with exit code 0", async () => {
    const log = vi.spyOn(console, "log").mockImplementation(() => {});
    expect(await main(["--mock", "--cities", "50"])).toBe(0);
    expect(String(log.mock.calls[0]![0])).toContain("not a measurement");
    log.mockRestore();
  });
});
