#!/usr/bin/env python3
"""Cases for the Liquid-in-code check. Run: python3 scripts/test_check_modules.py"""
import contextlib
import io
import pathlib
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import check_modules  # noqa: E402
from check_modules import stale_captions, unescaped_liquid_in_code  # noqa: E402

CASES = {
    "backtick fence": ("```bash\n{{x}}\n```", 1),
    "tilde fence": ("~~~\n{{x}}\n~~~", 1),
    "fence indented in a list": ("- item\n\n    ```bash\n    {{x}}\n    ```", 1),
    "three-backtick fence inside four": ("````md\n```\n{{x}}\n```\n````", 1),
    "inline code": ("run `{{ site.x }}` here", 1),
    "fence inside raw": ("{% raw %}\n```\n{{x}}\n```\n{% endraw %}", 0),
    "inline code inside raw": ("use {% raw %}`{{.Digest}}`{% endraw %} here", 0),
    "raw never closed": ("{% raw %}\n```\n{{x}}\n```", 1),
    "Liquid in a prose link": ("[a]({{ '/x/' | relative_url }})", 0),
    "inline code after a fence": ("```\nok\n```\n`{{y}}`", 1),
}


PAGE = "---\ntitle: x\n---\n"
MODULE = ("---\ntitle: x\norder: 1\npart: p\ndescription: d\npermalink: /x/\n"
          "kind: concept\nstatus: in-progress\n---\nbody\n")


def collections_are_scanned() -> int:
    """main() fails on Liquid in code in a rendered collection outside _docs."""
    failed = 0
    for where in ("_demos/x.md", "_example_pages/x.md", "_parts/x.md", "x.md"):
        with tempfile.TemporaryDirectory() as tmp:
            site = pathlib.Path(tmp)
            (site / "_docs").mkdir()
            (site / "_docs" / "01.md").write_text(MODULE)
            page = site / where
            page.parent.mkdir(exist_ok=True)
            page.write_text(PAGE + "```\n{{.Digest}}\n```\n")
            sys.argv = ["check_modules.py", str(site / "_docs")]
            with contextlib.redirect_stdout(io.StringIO()):
                rc = check_modules.main()
            if rc != 1:
                print(f"FAIL Liquid in code in {where} was not reported")
                failed = 1
    return failed


CAPTION_CASES = {
    "matches order": ({"order": "7"}, 'caption="Figure 7.1: x"', 0),
    "stale order": ({"order": "12"}, 'caption="Figure 7.1: x"', 1),
    "letter number wins": ({"order": "20", "number": "A"}, 'caption="Figure A.2: x"', 0),
    "order used when number set": ({"order": "20", "number": "A"}, 'caption="Figure 20.1: x"', 1),
    "two figures, one stale": ({"order": "9"}, 'caption="Figure 9.1: a" caption="Figure 8.2: b"', 1),
    "caption without a figure number": ({"order": "3"}, 'caption="The bring-up order"', 1),
}


def gallery_skips_drafts() -> int:
    """The gallery generator leaves out figures on status: in-progress pages."""
    import build_diagrams_page
    inc = '{% include excalidraw.html file="F" alt="a" caption="Figure 1.1: c" %}'
    with tempfile.TemporaryDirectory() as tmp:
        docs = pathlib.Path(tmp)
        (docs / "01.md").write_text("---\norder: 1\n---\n" + inc.replace("F", "done"))
        (docs / "02.md").write_text("---\norder: 2\nstatus: in-progress\n---\n" + inc.replace("F", "draft"))
        files = [f["file"] for f in build_diagrams_page.harvest(docs)]
    if files != ["done"]:
        print(f"FAIL gallery harvested {files}, want ['done']")
        return 1
    return 0


def main() -> int:
    failed = 0
    for name, (text, want) in CASES.items():
        got = len(unescaped_liquid_in_code(text))
        if got != want:
            print(f"FAIL {name}: {got} findings, want {want}")
            failed = 1
    for name, (meta, text, want) in CAPTION_CASES.items():
        got = len(stale_captions(meta, text))
        if got != want:
            print(f"FAIL caption {name}: {got} findings, want {want}")
            failed = 1
    failed |= gallery_skips_drafts()
    failed |= collections_are_scanned()
    print("liquid check cases OK" if not failed else "liquid check cases FAILED")
    return failed


if __name__ == "__main__":
    sys.exit(main())
