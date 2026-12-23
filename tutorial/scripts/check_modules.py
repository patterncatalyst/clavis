#!/usr/bin/env python3
"""Check every chapter against the module spine (see _plans/workshop-plan.md).

Hands-on modules (front matter `kind: module`) need: Why this matters,
Learning objectives, at least one diagram, at least one `## Step`, a
Checkpoint, no more than two tables, and no "Verification status" section.
Concept chapters (`kind: concept`) need Why this matters and a diagram.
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


def check(path: pathlib.Path) -> list[str]:
    meta, body = front_matter(path.read_text(encoding="utf-8"))
    problems = []
    for key in ("title", "order", "part", "description", "permalink", "kind"):
        if key not in meta:
            problems.append(f"front matter has no '{key}'")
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


def main() -> int:
    docs = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "_docs")
    failed = 0
    for path in sorted(docs.glob("*.md")):
        for p in check(path):
            print(f"{path}: {p}")
            failed = 1
    if not failed:
        print(f"module spine OK ({len(list(docs.glob('*.md')))} pages)")
    return failed


if __name__ == "__main__":
    sys.exit(main())
