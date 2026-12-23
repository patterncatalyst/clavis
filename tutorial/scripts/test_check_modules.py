#!/usr/bin/env python3
"""Cases for the Liquid-in-code check. Run: python3 scripts/test_check_modules.py"""
import contextlib
import io
import pathlib
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import check_modules  # noqa: E402
from check_modules import unescaped_liquid_in_code  # noqa: E402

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


def main() -> int:
    failed = 0
    for name, (text, want) in CASES.items():
        got = len(unescaped_liquid_in_code(text))
        if got != want:
            print(f"FAIL {name}: {got} findings, want {want}")
            failed = 1
    failed |= collections_are_scanned()
    print("liquid check cases OK" if not failed else "liquid check cases FAILED")
    return failed


if __name__ == "__main__":
    sys.exit(main())
