# fixtures/sky

The 12 sky test vectors required by spec section 8.4, plus three wind and storm cases (spec 0.2.5:
`amsterdam_windy_day`, `wellington_storm_night`, `darwin_thunderstorm_gusts`), in `sky-fixture.v1` format. The TypeScript
reference (`packages/sky-model`) generates `expected`; the Swift and Kotlin ports must match it
within each file's `tolerance`.

Do not edit the JSON by hand. Regenerate with `npx tsx tools/gen-sky-fixtures.ts`. CI runs
`npx tsx tools/gen-sky-fixtures.ts --check`, which fails if the files differ from the generator.
