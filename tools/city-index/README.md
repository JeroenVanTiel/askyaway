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
