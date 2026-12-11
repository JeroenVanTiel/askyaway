# city-index

Builds the offline city search index `data/city-index.v1.json.gz` (contract:
`schemas/city-index.v1.schema.json`) from GeoNames `cities1000`. Data: GeoNames, CC BY 4.0
(attribution is part of the index and must be shown in the apps).

## Usage

```bash
npx tsx tools/city-index/build.ts                    # full build, writes data/city-index.v1.json(.gz)
npx tsx tools/city-index/build.ts --no-alternates    # name-only index (size comparison)
npx tsx tools/city-index/build.ts --min-population N # drop cities smaller than N
npx tsx tools/city-index/build.ts --out PATH         # raw JSON path; PATH.gz is written next to it
npx tsx tools/city-index/build.ts --refresh          # re-download instead of using the cache
```

The raw `data/city-index.v1.json` is gitignored. Only the `.gz` is committed. The script validates
the result against the schema before writing and prints row count, raw size and gz size.

## Downloads

Fetched from `https://download.geonames.org/export/dump/`: `cities1000.zip` and
`admin1CodesASCII.txt`. They are cached in `tools/city-index/.cache/` (gitignored) together with a
`checksums.json` of SHA-256 sums. The first download records the checksum, later runs verify the
cached file against it (`--refresh` re-downloads and re-records). The build also prints the checksums.
`alternateNamesV2` (hundreds of MB) is not used.

## Format notes for client ports

- Rows are sorted by population descending, then GeoNames id ascending. Ranking ties rely on this.
- Search key (column 2): `fold(name)`, then `|` and the selected alternates, each folded.
- `fold(text)`: lower-case; replace `ø đ ð ł ħ ı ß æ œ þ` by `o d d l h i ss ae oe th`; Unicode NFD and
  remove combining marks U+0300 to U+036F; NFC. Reference: `packages/city-search/src/fold.ts`.
  Clients fold the query the same way and trim whitespace. Swift and Kotlin ports must match this
  exactly (the golden fixture `fixtures/city-search.json` checks it).
- Admin1 names come from `admin1CodesASCII.txt` column 2 (UTF-8 name) keyed by `CC.admin1code`;
  null when GeoNames has no admin1 or no name for it.

## Land (column 9)

The landscape drawn under the sky (sky art v3): 0 hills, 1 mountains, 2 coast, 3 dunes, 4 city.
First match wins. Coast (5 km) and the dunes exclusions are owner decisions (2026-12-12); the city
and mountain thresholds are readings made 2026-12-11, awaiting owner confirmation:

1. City: population of 500,000 or more.
2. Coast: within 5 km of the Natural Earth 1:10m coastline.
3. Mountains: GeoNames `dem` of 1,500 m or more, or at least 500 m of relief, which is the highest
   `dem` of any cities1000 place within 20 km minus the place's own. GeoNames has no terrain grid,
   so neighbouring towns stand in for the slopes. A `dem` of -9999 (sea) counts as missing.
4. Dunes: inside a Natural Earth 1:10m geography region of class "Desert", except PUNJAB (a farmed
   plain) and CAATINGAS (dry forest).
5. Otherwise hills.

Coast and deserts come from Natural Earth (public domain, no attribution required):
`ne_10m_coastline.zip` and `ne_10m_geography_regions_polys.zip` from
https://naciscdn.org/naturalearth/10m/physical/, cached in `.cache/naturalearth/` with their SHA-256
like the GeoNames files (`natural-earth.ts` reads the zipped shapefiles).

## Junk filter

`cleanName` (owner decision 2026-12-06) drops rows GeoNames marks as duplicates or with a URL in the
name, and placeholder names starting with "Ninguno" ("none"). A bracketed type label such as
`[Fraccionamiento]` is stripped from the name; the place is kept. Parentheses stay, they are part of
real names (`Frankfurt (Oder)`). Rows with population 0 stay: most are real places without a figure.

## Alternate-name heuristic

`cities1000` lists alternate names without language tags (the tagged data is in `alternateNamesV2`,
which we do not download), so we cannot select "en, nl, de, native" by language. Instead, for each
city the candidates are the GeoNames `asciiname` plus every entry of the `alternatenames` column, and
we keep a candidate when all of these hold:

1. After folding it is plain Latin: `[a-z0-9 .'-]`, starting with a letter or digit, at least 3
   characters, not only digits and punctuation. This drops other scripts and `Template:` junk. It
   keeps en, nl, de and Latin-script native names and exonyms (for example Keulen for Koeln).
2. It is not an all-capital 2 to 4 letter code (airport codes such as `YVR`, `CGN`).
3. It differs from the folded display name (duplicates removed).
4. It is not a prefix of the display name, and not a prefix of another kept alternate (a prefix
   search that matches the shorter one already matches the longer one or the name).
5. Count cap by population: at least 1,000,000 inhabitants 60, 100,000 inhabitants 25, 15,000
   inhabitants 10, 5,000 inhabitants 5, below 5,000 inhabitants 3. Alternates are kept in
   GeoNames order (alphabetical).

## Tests

`build.test.ts` uses a small checked-in sample of real GeoNames rows (`test-data/`). No network.

## Size trade-off decision

Measured on the GeoNames dump of 2026-12-05 (172,278 cities), gzip level 9:

| Option | Rows | Raw | Gz | vs 4 MB target |
| --- | --- | --- | --- | --- |
| Full, with alternates (shipped) | 172,278 | 15.9 MB | 6,990,130 B (6.67 MiB) | over |
| Full, names only | 172,278 | 12.2 MB | 5,192,674 B (4.95 MiB) | over |
| Population 1,500 or more, with alternates | 125,662 | n/a | 5.17 MiB | over |
| Population 1,500 or more, names only | 125,662 | n/a | 3.72 MiB | under |
| Population 5,000 or more, with alternates | 69,645 | n/a | 3.16 MiB | under |
| Population 5,000 or more, names only | 69,645 | n/a | 2.10 MiB | under |

Alternate names cost about 1.8 MB gz on the full index. Even without them the full cities1000
row set misses the 4 MB target, because ids, coordinates and populations are high-entropy columns.
The target is an assumption, so the committed index keeps all of cities1000 with alternates: it
keeps REQ-PLC-002 complete for small places and keeps exonym search (Keulen finds Koeln). It does
not meet the 4 MB target.

To meet the target, rebuild with `--min-population 5000` (3.16 MiB with alternates, drops places
under 5,000 inhabitants). The format is the same, so no client code changes. On the web the file
should be lazy-loaded.
