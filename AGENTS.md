# Working in Swift-XLSX

A strict reader for `.xlsx` workbooks. README.md describes the behavior; update it in the same commit when behavior changes.

- Swift 6 language mode, strict concurrency. Public types are `Sendable`.
- No force unwraps or `fatalError` in `Sources/`.
- Numbers never pass through `Double`. No type guessing and no repairs: unclear input is an `XLSXError` with its place.
- Error messages contain no cell values and no paths on the host.
- `Sources/XLSX/XML` knows nothing about workbooks and stays internal.
- The only dependency is Swift-ZIP. Mapping rows to records belongs to the packages that use this one.
- Test data is invented. `Scripts/make-fixtures.py` writes the fixtures, except `excel.xlsx` and
  `numbers.xlsx`, which the programs saved. Remove names, paths and document IDs before you add such a file.
- Before a commit: `swift test`, `swift test -c release -Xswiftc -enable-testing` and `swift format lint --strict --recursive Sources Tests Examples Package.swift`.
- `python3 Scripts/build-site.py` builds and checks the website. Its results come from `Examples`, never typed in by hand.
- Do not tag or publish without the owner's approval.
