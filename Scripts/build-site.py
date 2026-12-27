#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Builds and checks the documentation website. See Documentation/Site/README.md.

    python3 Scripts/build-site.py [--serve]
"""
import argparse
import functools
import html
import http.server
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent
DESIGN = ROOT / "Documentation/Site"
NAME = "Swift-XLSX"
REPOSITORY = f"https://github.com/ThorFuchs/{NAME}"
FIXTURES = "Tests/XLSXTests/Fixtures"
EXAMPLES = {
    "Products": [f"{FIXTURES}/excel.xlsx"],
    "Compare": [f"{FIXTURES}/excel.xlsx", f"{FIXTURES}/numbers.xlsx"],
}


def run(*command):
    result = subprocess.run(command, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    if result.returncode:
        sys.exit(f"{' '.join(command)}\n{result.stdout}{result.stderr}")
    return result.stdout


def newest_release():
    tags = run("git", "tag", "--list", "--merged", "HEAD", "--sort=-v:refname").split()
    return next((tag for tag in tags if re.fullmatch(r"\d+\.\d+\.\d+", tag)), None)


def is_released(tag):
    """Whether the code is that of the release, with no changes that are not committed."""
    code = ["Package.swift", ":(glob)Sources/**/*.swift"]
    return tag is not None and not run("git", "diff", "--name-only", tag, "--", *code).strip()


def panel(identifier, title, text, copy=True):
    button = f'<button class="copy" type="button" data-copy="{identifier}" aria-label="Copy: {html.escape(title)}" hidden>Copy</button>'
    return (
        f'<div class="panel"><header><span>{html.escape(title)}</span>{button if copy else ""}</header>'
        f'<pre id="{identifier}" tabindex="0" role="region" aria-label="{html.escape(title)}"><code>{html.escape(text.strip())}</code></pre></div>'
    )


def comparison(output):
    rows = []
    for line in output.splitlines():
        label, excel, numbers = line.split("\t")
        differs = ' class="differs"' if excel != numbers else ""
        rows.append(
            f'<tr><th scope="row">{html.escape(label)}</th><td>{html.escape(excel)}</td>'
            f"<td{differs}>{html.escape(numbers)}</td></tr>"
        )
    return (
        '<table class="facts-table"><thead><tr><th scope="col">In the original</th><th scope="col">Saved by Excel</th>'
        f'<th scope="col">Saved by Numbers</th></tr></thead><tbody>{"".join(rows)}</tbody></table>'
    )


def render(text, values):
    text = re.sub(r"\{\{(\w+)\}\}", lambda match: values[match[1]], text)
    text = re.sub(r"\{\{code\|([^|]+)\|([^|]+)\|(.+?)\}\}", lambda m: panel(m[1], m[2], m[3]), text)
    text = re.sub(
        r"\{\{file\|([^|]+)\|([^|]+)\|(.+?)\}\}",
        lambda m: panel(m[1], m[2], (ROOT / m[3]).read_text(encoding="utf-8")), text)
    return re.sub(
        r"\{\{output\|([^|]+)\|([^|]+)\|(.+?)\}\}",
        lambda m: panel(m[1], m[2], values["output"][m[3]], copy=False), text)


def check(site):
    """Every local link of the landing page and every page of the guides must exist."""
    page = (site / "index.html").read_text(encoding="utf-8")
    problems = ["a placeholder was not filled"] if "{{" in page else []
    anchors = set(re.findall(r'\bid="([^"]+)"', page))
    for link in re.findall(r'\b(?:href|src)="([^"]+)"', page):
        if link.startswith("#"):
            if link[1:] not in anchors:
                problems.append(f"no element for {link}")
        elif not urllib.parse.urlsplit(link).scheme:
            target = site / link
            if not (target / "index.html" if link.endswith("/") else target).is_file():
                problems.append(f"no file for {link}")
    for guide in (ROOT / "Sources/XLSX/XLSX.docc").glob("*.md"):
        name = guide.stem.lower()
        route = "documentation/xlsx" if name == "xlsx" else f"documentation/xlsx/{name}"
        if not (site / route / "index.html").is_file():
            problems.append(f"no page for {guide.name}")
        elif name != "xlsx" and f'"{route}/"' not in page:
            problems.append(f"the landing page does not link {guide.name}")
    if problems:
        sys.exit("The website has errors:\n  " + "\n  ".join(problems))


def build(site):
    sha = run("git", "rev-parse", "HEAD").strip()
    release = newest_release()
    released = is_released(release)
    planned = re.search(r"^## (\d+\.\d+\.\d+)$", (ROOT / "CHANGELOG.md").read_text(encoding="utf-8"), re.M)
    version = release if released or not planned else planned[1]
    if version is None:
        sys.exit("CHANGELOG.md names no version")
    link = f'<a href="{REPOSITORY}/releases/tag/{version}">{version}</a>' if released else f"{version} (preview)"
    banner = "" if released else (
        '<div class="preview-banner" role="note"><div class="wrap"><strong>Preview.</strong> '
        "This website documents code that is not released.</div></div>")

    run("swift", "build", "--package-path", "Examples")
    output = {
        name: run("swift", "run", "--skip-build", "--package-path", "Examples", name, *arguments)
        for name, arguments in EXAMPLES.items()
    }
    values = {
        "repo_url": REPOSITORY, "base": f"/{NAME}/", "sha": sha, "sha_short": sha[:7], "version": version,
        "version_link": link, "version_text": f"version {version}" if released else f"a preview of {version}",
        "version_label": version if released else f"{version} (preview)", "banner": banner, "output": output,
        "compare": comparison(output["Compare"]),
    }

    if site.exists():
        shutil.rmtree(site)
    run("sh", "Scripts/build-docc.sh", str(site), NAME)
    header = render((DESIGN / "docc-header.html").read_text(encoding="utf-8"), values)
    for page in site.rglob("index.html"):
        text = page.read_text(encoding="utf-8")
        text, count = re.subn(
            r"<body[^>]*>", lambda match: f'{match[0]}<template id="custom-header">{header}</template>', text, count=1)
        if count != 1:
            sys.exit(f"{page} has no body")
        page.write_text(text, encoding="utf-8")
    for name in ["site.css", "site.js", "favicon.svg"]:
        shutil.copy(DESIGN / name, site / name)
    (site / "index.html").write_text(
        render((DESIGN / "index.html").read_text(encoding="utf-8"), values), encoding="utf-8")
    check(site)
    print(f"{site}: {values['version_label']}, {sum(1 for _ in site.rglob('index.html'))} pages")
    if "GITHUB_OUTPUT" in os.environ:
        with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as file:
            file.write(f"released={'true' if released else 'false'}\n")


def serve(site):
    with tempfile.TemporaryDirectory() as folder:
        os.symlink(site, os.path.join(folder, NAME))
        handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=folder)
        with http.server.ThreadingHTTPServer(("127.0.0.1", 8000), handler) as server:
            print(f"http://localhost:8000/{NAME}/")
            server.serve_forever()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--serve", action="store_true")
    options = parser.parse_args()
    target = ROOT / ".build/site"
    build(target)
    if options.serve:
        serve(target)
