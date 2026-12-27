# Documentation website

`Scripts/build-site.py` builds the website: this landing page, and the guides and API reference from DocC.

```sh
python3 Scripts/build-site.py            # writes .build/site and checks it
python3 Scripts/build-site.py --serve    # then serves it on http://localhost:8000/Swift-XLSX/
```

It needs Swift 6.4 and Python 3.9 or later. The program output and the comparison on the page come from the programs in
`Examples`, which the build runs. Nothing there is typed in by hand. DocC warnings, missing links and unfilled
placeholders fail the build.

## Which version it documents

The website documents the newest release. If `Package.swift` or a Swift file under `Sources` differs from that release,
the build is a preview: it says so on every page, and the workflow does not publish it. Changes to the guides, the
examples and the design are published with the next push to `main`. A new release starts the workflow on `main` by itself.

Pull requests keep their website as the artifact `site-preview`. Unpack it into an empty folder named `Swift-XLSX`, run
`python3 -m http.server` in the folder above it and open <http://localhost:8000/Swift-XLSX/>.

GitHub Pages must be set to the source "GitHub Actions" in the settings of the repository.
