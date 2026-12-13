import { readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { escapeAndroid, generate, resourceName, stringsXml, valuesDir } from "./gen-android-strings.ts";

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), "..");

describe("gen-android-strings", () => {
  it("maps keys to resource names one to one", () => {
    expect(resourceName("onb.title")).toBe("onb__title");
    expect(resourceName("wx.partly_cloudy.none.night")).toBe("wx__partly_cloudy__none__night");
    expect(() => resourceName("a__b")).toThrow();
    expect(() => resourceName("A.b")).toThrow();
  });

  it("escapes XML and Android specials", () => {
    expect(escapeAndroid("Mother's Day")).toBe("Mother\\'s Day");
    expect(escapeAndroid('Say "hi" & <go>')).toBe('Say \\"hi\\" &amp; &lt;go&gt;');
    expect(escapeAndroid("@home")).toBe("\\@home");
    expect(escapeAndroid("?")).toBe("\\?");
    expect(escapeAndroid("a\nb")).toBe("a\\nb");
    expect(escapeAndroid("{name} 100%")).toBe("{name} 100%");
  });

  it("uses Android's locale folder names", () => {
    expect(valuesDir("en")).toBe("values");
    expect(valuesDir("nl")).toBe("values-nl");
    expect(valuesDir("pt-BR")).toBe("values-pt-rBR");
  });

  it("keeps placeholders by name", () => {
    expect(stringsXml({ "onb.preview_caption": "The sky over {city} now" })).toContain(
      '<string name="onb__preview_caption">The sky over {city} now</string>',
    );
  });

  it("generates one file per locale plus the key map, all with every key", () => {
    const files = generate(repoRoot);
    const en = JSON.parse(readFileSync(join(repoRoot, "docs/strings/en.json"), "utf8")) as Record<string, string>;
    const xml = files.get("android/app/src/main/res/values/catalogue.xml")!;
    const nl = files.get("android/app/src/main/res/values-nl/catalogue.xml")!;
    const kt = files.get("android/app/src/main/kotlin/app/askyaway/android/CatalogueIds.kt")!;
    for (const key of Object.keys(en)) {
      expect(xml).toContain(`name="${resourceName(key)}"`);
      expect(nl).toContain(`name="${resourceName(key)}"`);
      expect(kt).toContain(`"${key}" to R.string.${resourceName(key)},`);
    }
  });

  it("matches the committed files", () => {
    for (const [rel, text] of generate(repoRoot)) {
      expect(readFileSync(join(repoRoot, rel), "utf8"), rel).toBe(text);
    }
  });
});
