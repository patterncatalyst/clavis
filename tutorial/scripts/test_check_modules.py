#!/usr/bin/env python3
"""Cases for the Liquid-in-code check. Run: python3 scripts/test_check_modules.py"""
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).parent))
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


def main() -> int:
    failed = 0
    for name, (text, want) in CASES.items():
        got = len(unescaped_liquid_in_code(text))
        if got != want:
            print(f"FAIL {name}: {got} findings, want {want}")
            failed = 1
    print("liquid check cases OK" if not failed else "liquid check cases FAILED")
    return failed


if __name__ == "__main__":
    sys.exit(main())
