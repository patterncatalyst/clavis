#!/usr/bin/env python3
"""Check every chapter against the module spine (see _plans/workshop-plan.md).

Hands-on modules (front matter `kind: module`) need: Why this matters,
Learning objectives, at least one diagram, at least one `## Step`, a
Checkpoint, no more than two tables, and no "Verification status" section.
Every page, and the other rendered Markdown (_demos, _example_pages, _parts,
root *.md): no {{ or {% in fenced or inline code outside {% raw %}.
Concept chapters (`kind: concept`) need Why this matters and a diagram.
Every page: a figure caption "Figure N.x" uses the page's own number (front
matter `number`, else `order`), so the Diagrams gallery never shows stale ones.
`status: in-progress` pages are skipped; they must not be linked as finished.

Usage: scripts/check_modules.py [docs_dir]   (default: _docs)
Exit status 1 when any page fails.
"""
import pathlib
import re
import sys

MAX_TABLES = 2


def front_matter(text: str) -> tuple[dict, str]:
    """Parse the flat `key: value` front matter these pages use (stdlib only)."""
    text = text.replace("\r\n", "\n")
    m = re.match(r"^---\n(.*?)\n---\n(.*)$", text, re.S)
    if not m:
        return {}, text
    meta = {}
    for line in m.group(1).splitlines():
        kv = re.match(r"^([A-Za-z_][\w-]*):\s*(.*?)\s*$", line)
        if kv:
            value = kv.group(2)
            if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
                value = value[1:-1]
            meta[kv.group(1)] = value
    return meta, m.group(2)


def strip_code(body: str) -> str:
    """Drop fenced code so headings or pipes inside code blocks don't count."""
    return re.sub(r"^```.*?^```", "", body, flags=re.S | re.M)


FENCE = re.compile(r"^\s*(`{3,}|~{3,})")
LIQUID = re.compile(r"\{\{|\{%")
INLINE_CODE = re.compile(r"(`+)(.+?)\1")
CAPTION_NUM = re.compile(r'caption="Figure ([0-9A-Z]+)\.\d+')


CAPTION_ANY = re.compile(r'caption="([^"]*)"')


def stale_captions(meta: dict, body: str) -> list[str]:
    """Figure captions that do not start "Figure N.x" with the page's own
    `number` (else `order`)."""
    want = meta.get("number") or meta.get("order")
    problems = []
    for caption in CAPTION_ANY.findall(body):
        m = CAPTION_NUM.match('caption="' + caption)
        if not m:
            problems.append(f"caption does not start 'Figure N.x': {caption[:40]}")
        elif want and m.group(1) != want:
            problems.append(f"caption 'Figure {m.group(1)}.x' on a page numbered {want}")
    return problems


def unescaped_liquid_in_code(body: str) -> list[str]:
    """Code (fenced or inline) with {{ or {% outside a {% raw %} region.

    Jekyll renders Liquid inside code too, so a Go template such as
    --format '{{.Digest}}' silently becomes --format '' on the page.
    Fences open with three or more backticks or tildes at any indent (list
    items indent them) and close on the same character, at least as long.
    """
    found: list[str] = []
    in_raw = False
    fence: str | None = None
    for line in body.splitlines():
        # Drop raw regions that open and close on this line, then track the rest.
        rest = re.sub(r"\{%-?\s*raw\s*-?%\}.*?\{%-?\s*endraw\s*-?%\}", "", line)
        if re.search(r"\{%-?\s*endraw\s*-?%\}", rest):
            in_raw = False
            continue
        if re.search(r"\{%-?\s*raw\s*-?%\}", rest):
            in_raw = True
            continue
        m = FENCE.match(line)
        if m:
            mark = m.group(1)
            if fence is None:
                fence = mark
            elif mark[0] == fence[0] and len(mark) >= len(fence) and not line.strip()[len(mark):].strip():
                fence = None
            continue
        if in_raw:
            continue
        if fence is not None:
            if LIQUID.search(line):
                found.append(line.strip()[:80])
        else:
            for _, code in INLINE_CODE.findall(rest):
                if LIQUID.search(code):
                    found.append(f"`{code.strip()[:78]}`")
    if in_raw:
        found.append("{% raw %} is never closed")
    return found


def check(path: pathlib.Path) -> list[str]:
    meta, body = front_matter(path.read_text(encoding="utf-8"))
    problems = [f"Liquid in a code block without {{% raw %}}: {line}"
                for line in unescaped_liquid_in_code(body)]
    for key in ("title", "order", "part", "description", "permalink", "kind"):
        if key not in meta:
            problems.append(f"front matter has no '{key}'")
    problems += stale_captions(meta, body)
    if meta.get("status") == "in-progress":
        return problems
    prose = strip_code(body)
    headings = re.findall(r"^##\s+(.+?)\s*$", prose, re.M)
    has = lambda name: any(h.lower().startswith(name) for h in headings)  # noqa: E731
    if "excalidraw.html" not in body:
        problems.append("no diagram (excalidraw include)")
    if not has("why this matters"):
        problems.append("no '## Why this matters'")
    if any(h.lower().startswith("verification status") for h in headings):
        problems.append("has a 'Verification status' section (keep run records in _plans)")
    if meta.get("kind") == "module":
        if not has("learning objectives"):
            problems.append("no '## Learning objectives'")
        if not any(re.match(r"step \d+", h.lower()) for h in headings):
            problems.append("no '## Step N:' sections")
        if not has("checkpoint"):
            problems.append("no '## Checkpoint'")
        tables = len(re.findall(r"^\|\s*:?-{3,}", prose, re.M))
        if tables > MAX_TABLES:
            problems.append(f"{tables} tables (max {MAX_TABLES}; keep only tables used in a step)")
    elif meta.get("kind") != "concept":
        problems.append(f"kind must be 'module' or 'concept', not {meta.get('kind')!r}")
    return problems


# Other Markdown that Jekyll renders: Liquid check only, no spine.
# (.html pages are Liquid templates on purpose and have no Markdown code.)
RENDERED = ("_demos/*.md", "_example_pages/*.md", "_parts/*.md", "*.md")


def main() -> int:
    docs = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "_docs")
    site = docs.parent
    failed = 0
    for path in sorted(docs.glob("*.md")):
        for p in check(path):
            print(f"{path}: {p}")
            failed = 1
    others = sorted({p for pattern in RENDERED for p in site.glob(pattern)} - {site / "README.md"})
    for path in others:
        _, body = front_matter(path.read_text(encoding="utf-8"))
        for line in unescaped_liquid_in_code(body):
            print(f"{path}: Liquid in a code block without {{% raw %}}: {line}")
            failed = 1
    if not failed:
        print(f"module spine OK ({len(list(docs.glob('*.md')))} pages); "
              f"Liquid in code OK ({len(others)} other pages)")
    return failed


if __name__ == "__main__":
    sys.exit(main())
