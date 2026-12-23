#!/usr/bin/env python3
"""Check internal links and #anchors in a built Jekyll site.

Usage: scripts/check_links.py <site_root> <baseurl>
  site_root  directory that contains the baseurl directory (or the site itself
             when baseurl is "")
  baseurl    e.g. /clavis, or "" for a root build
Links to the published site's own host are checked as internal. It also flags
Liquid or Markdown link syntax left in rendered text outside code ({{, {%, or
"]("), which is how a link that never rendered looks, and stale link text:
"Chapter N" or "Module N" in a prose link (numbers change when pages move), a
bare number as link text, or text that is one page's title on a link to a
different page. Exit status 1 when any of these is found.
"""
import html.parser
import os
import re
import sys
import urllib.parse

SITE_HOST = "patterncatalyst.github.io"


class Page(html.parser.HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.links: list[str] = []
        self.ids: set[str] = set()
        self.residue: list[str] = []
        self._code = 0
        self.title = ""
        self._in_h1 = False
        self.anchors: list[tuple[str, str]] = []  # (href, text) of prose links
        self._a: list | None = None

    def handle_endtag(self, tag):
        if tag in ("pre", "code", "script", "style") and self._code:
            self._code -= 1
        if tag == "h1":
            self._in_h1 = False
        if tag == "a" and self._a is not None:
            self.anchors.append((self._a[0], " ".join("".join(self._a[1]).split())))
            self._a = None

    def handle_data(self, data):
        if self._in_h1:
            self.title += data
        if self._a is not None:
            self._a[1].append(data)
        if not self._code and re.search(r"\{\{|\{%|\]\(", data):
            self.residue.append(" ".join(data.split())[:100])

    def handle_starttag(self, tag, attrs):
        if tag in ("pre", "code", "script", "style"):
            self._code += 1
        a = dict(attrs)
        if tag == "h1" and not self.title:
            self._in_h1 = True
        # Listing cards, pager and nav links carry labels by design; check prose links.
        if tag == "a" and a.get("href") and not re.search(r"card|pager|toc|nav|btn|brand", a.get("class") or ""):
            self._a = [a["href"], []]
        if a.get("id"):
            self.ids.add(a["id"])
        if tag == "a" and a.get("name"):
            self.ids.add(a["name"])
        for key in ("href", "src"):
            if a.get(key):
                self.links.append(a[key])


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    root, base = os.path.abspath(sys.argv[1]), sys.argv[2].rstrip("/")
    pages: dict[str, Page] = {}
    for d, _, files in os.walk(root):
        for f in files:
            if f.endswith(".html"):
                p = os.path.join(d, f)
                parser = Page()
                with open(p, encoding="utf-8") as fh:
                    parser.feed(fh.read())
                pages[p] = parser

    def target_of(page: str, href: str):
        u = urllib.parse.urlparse(href)
        if u.scheme in ("http", "https"):
            if u.netloc != SITE_HOST or not u.path.startswith(base + "/"):
                return None, None  # external
            u = u._replace(scheme="", netloc="")
        elif u.scheme:
            return None, None  # mailto:, data:, ...
        if not u.path:
            return page, u.fragment
        if u.path.startswith("/"):
            if base and not (u.path == base or u.path.startswith(base + "/")):
                return "MISSING-BASEURL", None
            fs = os.path.join(root, u.path.lstrip("/"))
        else:
            fs = os.path.normpath(os.path.join(os.path.dirname(page), u.path))
        if os.path.isdir(fs):
            fs = os.path.join(fs, "index.html")
        if not os.path.exists(fs) and os.path.exists(fs + ".html"):
            fs += ".html"
        return (fs if os.path.exists(fs) else "MISSING"), u.fragment

    titles = {" ".join(p.title.split()) for path, p in pages.items() if "/docs/" in path and p.title}
    bad = 0
    for page, parser in sorted(pages.items()):
        rel = os.path.relpath(page, root)
        for href, text in parser.anchors:
            target, _ = target_of(page, href)
            want = " ".join(pages[target].title.split()) if target in pages else ""
            problem = None
            if re.search(r"\b(chapter|module)\s+\d+", text, re.I):
                problem = "names a chapter or module number"
            elif re.fullmatch(r"\[?\d+\]?", text):
                problem = "is a bare number"
            elif text in titles and want and text != want:
                problem = f"is another page's title; the target is titled '{want}'"
            if problem:
                print(f"{rel}: link text '{text}' {problem} ({href})")
                bad += 1
        for text in parser.residue:
            print(f"{os.path.relpath(page, root)}: unrendered link or Liquid: {text}")
            bad += 1
        for href in sorted(set(parser.links)):
            target, frag = target_of(page, href)
            rel = os.path.relpath(page, root)
            if target in ("MISSING", "MISSING-BASEURL"):
                print(f"{rel}: broken link {href}")
                bad += 1
            elif target and frag and target in pages and frag not in pages[target].ids:
                print(f"{rel}: missing anchor {href}")
                bad += 1
    print(f"checked {len(pages)} pages: {bad} broken")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
