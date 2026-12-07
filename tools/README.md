# tools

Placeholder. See spec.md section 4 for the role of this directory.

## gen-xcstrings.swift

Generates `ios/MeanwhileKit/Localizable.xcstrings` (the iOS String Catalog) from
`docs/strings/en.json` and `nl.json`. Never edit the catalog by hand; edit `docs/strings` and run:

```bash
swift tools/gen-xcstrings.swift          # regenerate
swift tools/gen-xcstrings.swift --check  # CI: fail when the catalog is out of date
```

It is a Swift script so it runs on the macOS build host without Node. `StringCatalogTests` in the
iOS unit tests checks the same thing during `xcodebuild test`.
