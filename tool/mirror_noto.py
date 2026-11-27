#!/usr/bin/env python3
"""Mirror the Noto fallback fonts Flutter's web engine asks for (emoji and symbols) into
web/fonts/noto/, so Tada draws emoji without the internet.

When text has a character its own fonts lack (every emoji), the web engine downloads a Noto
font for it from `fontFallbackBaseUrl`: Google's CDN, https://fonts.gstatic.com/s/, unless
told otherwise. web/flutter_bootstrap.js points it at fonts/noto/ instead, and this script
fills that folder with the same files at the same paths, read from the engine's own table
(font_fallback_data.dart in the Flutter SDK). Run it again after a Flutter upgrade: the table
names new font versions, and the old files are removed.

    python3 tool/mirror_noto.py            # download what's missing, drop what's stale
    python3 tool/mirror_noto.py --check    # exit 1 if anything is missing or stale

The fonts are the SIL Open Font License 1.1 (web/fonts/noto/OFL.txt). Fonts not mirrored here
(other scripts, such as Chinese) come from Google when online: tool/serve.py redirects them.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys

# Families by name prefix: every emoji, and the symbol fonts the engine picks for ✓ ★ → ♥ ☐.
FAMILIES = ("Noto Color Emoji", "Noto Sans Symbols", "Noto Sans Math")
CDN = "https://fonts.gstatic.com/s/"
TABLE = "engine/src/flutter/lib/web_ui/lib/src/engine/font_fallback_data.dart"


def flutter_root():
    if os.environ.get("FLUTTER_ROOT"):
        return os.environ["FLUTTER_ROOT"]
    flutter = shutil.which("flutter")
    if not flutter:
        sys.exit("mirror_noto: flutter is not on PATH (or set FLUTTER_ROOT)")
    return os.path.dirname(os.path.dirname(os.path.realpath(flutter)))


def wanted_fonts():
    path = os.path.join(flutter_root(), TABLE)
    with open(path, encoding="utf-8") as f:
        table = f.read()
    fonts = re.findall(r"NotoFont\(\s*'([^']+)',\s*'([^']+)'", table)
    if not fonts:
        sys.exit(f"mirror_noto: no fonts found in {path}")
    return sorted({url for name, url in fonts if name.startswith(FAMILIES)})


def main():
    parser = argparse.ArgumentParser(description="Mirror Flutter's Noto fallback fonts.")
    parser.add_argument("--check", action="store_true", help="only report; exit 1 if out of date")
    args = parser.parse_args()

    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.join(here, "..", "web", "fonts", "noto")
    urls = wanted_fonts()
    missing = [u for u in urls if not os.path.isfile(os.path.join(root, u))]
    have = []
    for folder, _, files in os.walk(root):
        for name in files:
            if name.endswith(".woff2"):
                have.append(os.path.relpath(os.path.join(folder, name), root))
    stale = sorted(set(have) - set(urls))

    if args.check:
        for u in missing:
            print(f"missing {u}")
        for u in stale:
            print(f"stale   {u}")
        print(f"{len(urls)} fonts wanted, {len(missing)} missing, {len(stale)} stale")
        return 1 if missing or stale else 0

    for u in missing:
        dest = os.path.join(root, u)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        # curl, not urllib: it uses the Mac's own certificates (python.org's Python has none).
        subprocess.run(
            ["curl", "-fsSL", "--retry", "2", "-o", dest + ".part", CDN + u], check=True
        )
        with open(dest + ".part", "rb") as f:
            if f.read(4) != b"wOF2":
                sys.exit(f"mirror_noto: {u} is not a WOFF2 font")
        os.replace(dest + ".part", dest)
        print(f"got   {u} ({os.path.getsize(dest) // 1024} KB)")
    for u in stale:
        os.remove(os.path.join(root, u))
        print(f"drop  {u}")
    for folder, dirs, files in os.walk(root, topdown=False):
        if folder != root and not dirs and not files:
            os.rmdir(folder)
    total = sum(os.path.getsize(os.path.join(root, u)) for u in urls)
    print(f"{len(urls)} fonts in web/fonts/noto ({total // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
