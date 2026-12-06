import { describe, expect, it } from "vitest";
import { LOCALES, DEFAULT_LOCALE, isLocale, t, format } from "./i18n.ts";

describe("i18n", () => {
  it("supports nl and en with en as default", () => {
    expect([...LOCALES].sort()).toEqual(["en", "nl"]);
    expect(DEFAULT_LOCALE).toBe("en");
    expect(isLocale("nl")).toBe(true);
    expect(isLocale("fr")).toBe(false);
  });

  it("looks keys up in docs/strings per locale", () => {
    expect(t("en", "web.landing.title")).not.toBe(t("nl", "web.landing.title"));
    expect(t("en", "badge.good_time")).toBe("Good time to call");
  });

  it("throws on a missing key so typos fail the build", () => {
    expect(() => t("en", "web.no.such.key")).toThrow(/web\.no\.such\.key/);
  });

  it("substitutes {placeholders}", () => {
    expect(format("Hello {city}, {city}!", { city: "Cebu" })).toBe("Hello Cebu, Cebu!");
    expect(format("No placeholders", { city: "x" })).toBe("No placeholders");
  });
});
