#!/usr/bin/env python3
"""Check local document links, then run the existing register and evidence audit."""
from pathlib import Path
import posixpath
import re
import subprocess
import sys
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parent.parent
HEADING = re.compile(r"^#{1,6} +(.+)$")
ANCHOR = re.compile(r'<a (?:id|name)="([^"]+)"')
LINK = re.compile(r"\]\(([^)\s]+)\)")
NET = re.compile(r"https://github\.com/Mental-NV/TaskovskyNet/(blob|tree)/([^/]+)(?:/(.*))?")


def references(path, lines, sources=None):
    """Read the ATX headings, explicit anchors and inline links used in this repo."""
    anchors, links = set(), []
    fence = None
    for number, line in enumerate(lines, 1):
        if fence:
            if line.strip().startswith(fence):
                fence = None
            continue
        if line.lstrip().startswith(("```", "~~~")):
            fence = line.lstrip()[:3]
            continue
        heading = HEADING.match(line)
        if heading:
            stem = re.sub(r"[^\w -]", "", heading[1].strip().lower()).replace(" ", "-")
            key, suffix = stem, 0
            while key in anchors:
                suffix += 1
                key = f"{stem}-{suffix}"
            anchors.add(key)
        anchors.update(ANCHOR.findall(line))
        for href in LINK.findall(line):
            if sources is not None and NET.fullmatch(href):
                sources.setdefault(href, f"{path}:{number}")
                continue
            url = urlsplit(href)
            if url.scheme or url.netloc:
                continue
            target = posixpath.join(posixpath.dirname(path), unquote(url.path)) if url.path else path
            links.append((number, href, posixpath.normpath(target), unquote(url.fragment)))
    return anchors, links


def check_sources(sources):
    """Check GitHub permalinks against committed files in the pinned sibling checkout."""
    net = ROOT.parent / "TaskovskyNet"
    if not net.is_dir():
        sys.exit(f"Missing reference checkout: {net}")

    def git(*args):
        return subprocess.check_output(["git", *args], cwd=net)

    revision = git("rev-parse", "HEAD").decode().strip()
    paths = set(git("ls-tree", "-rz", "--name-only", "HEAD").decode().split("\0"))
    lengths = {}
    for href, where in sources.items():
        kind, ref, suffix = NET.fullmatch(href).groups()
        path, _, anchor = unquote(suffix or "").partition("#")
        if ref != revision:
            yield f"{where}: wrong reference revision {href}"
        elif kind == "tree":
            if path and not any(p.startswith(path.rstrip("/") + "/") for p in paths):
                yield f"{where}: missing directory {href}"
        elif path not in paths or not path:
            yield f"{where}: missing reference file {href}"
        elif anchor.startswith("L"):
            if path not in lengths:
                lengths[path] = len(git("show", "HEAD:" + path).splitlines())
            span = re.fullmatch(r"L(\d+)(?:-L(\d+))?", anchor)
            if not span or not 1 <= int(span[1]) <= int(span[2] or span[1]) <= lengths[path]:
                yield f"{where}: invalid line range {href}"


def check_links():
    files = subprocess.check_output(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"], cwd=ROOT
    ).decode().split("\0")
    paths = {p for p in files if p and (ROOT / p).is_file()}
    sources = {}
    pages = {p: references(p, (ROOT / p).read_text().splitlines(), sources)
             for p in sorted(paths) if p.endswith(".md")}
    directories = {str(parent) for p in paths for parent in Path(p).parents}
    errors = list(check_sources(sources)) if sources else []
    count = 0
    for page, (_, links) in pages.items():
        for number, href, target, anchor in links:
            count += 1
            if target not in paths and target not in directories:
                errors.append(f"{page}:{number}: missing target {href}")
            elif anchor and target in pages and anchor not in pages[target][0]:
                errors.append(f"{page}:{number}: missing anchor {href}")
    # A page can have valid outgoing links and still be lost from its index.
    pending, seen = ["README.md"], set()
    while pending:
        page = pending.pop()
        if page in seen or page not in pages:
            continue
        seen.add(page)
        pending.extend(target for _, _, target, _ in pages[page][1] if target in pages)
    for page in sorted(pages.keys() - seen):
        if page.startswith("docs/"):
            errors.append(f"{page}: unreachable from the project README")
    if errors:
        sys.exit("\n".join(errors))
    print(f"Checked {count} local links and {len(sources)} distinct TaskovskyNet references "
          f"in {len(pages)} Markdown files.", flush=True)


if __name__ == "__main__":
    check_links()
    sys.exit(subprocess.call([sys.executable, "-B", "scripts/check_parity.py"], cwd=ROOT))
