#!/usr/bin/env python3
"""Serve Tada's web build on 127.0.0.1 only, with "Cache-Control: no-cache".

The LaunchAgent local.tada runs a copy of this (tool/mac.sh installs it) with the stock
macOS Python, /usr/bin/python3, so it is stdlib only and works on Python 3.9.

    python3 tool/serve.py --directory build/web --port 4361

no-cache: the browser may keep files but asks first (a cheap 304 when nothing changed), so
after tool/mac.sh copies in a new build the next window or reload shows it, never a stale mix.

Fallback fonts: the app asks for Noto fonts under fonts/noto/ (web/flutter_bootstrap.js). The
build carries the emoji and symbol ones (tool/mirror_noto.py); any other (say, for Chinese
text) is redirected to Google's font CDN, where Flutter would have fetched it anyway.
"""

import argparse
import functools
import http.server
import os
import re
import sys
import urllib.parse

FONTS = "/fonts/noto/"
FONT_CDN = "https://fonts.gstatic.com/s/"


class Handler(http.server.SimpleHTTPRequestHandler):
    # Explicit types for what a Flutter web build contains: older Pythons guess some wrong,
    # and a .wasm served as anything but application/wasm can't be compiled while streaming.
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".html": "text/html; charset=utf-8",
        ".js": "text/javascript",
        ".mjs": "text/javascript",
        ".json": "application/json",
        ".wasm": "application/wasm",
        ".otf": "font/otf",
        ".ttf": "font/ttf",
        ".woff2": "font/woff2",
        ".wav": "audio/wav",
        ".png": "image/png",
        ".svg": "image/svg+xml",
    }

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def send_head(self):
        path = urllib.parse.urlsplit(self.path).path
        rest = path[len(FONTS):]
        if (
            path.startswith(FONTS)
            and re.fullmatch(r"[\w.-]+(/[\w.-]+)*", rest)
            and ".." not in rest
            and not os.path.isfile(self.translate_path(path))
        ):
            self.send_response(302)
            self.send_header("Location", FONT_CDN + rest)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return None
        return super().send_head()

    def log_request(self, code="-", size="-"):
        # Only problems go to the log (~/Library/Logs/tada.log for the LaunchAgent).
        if isinstance(code, int) and code >= 400:
            super().log_request(code, size)

    def list_directory(self, path):
        self.send_error(404)  # a folder without index.html: nothing to see
        return None


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--directory", required=True, help="the web build to serve")
    parser.add_argument("--port", type=int, default=4321)
    parser.add_argument("--bind", default="127.0.0.1")
    args = parser.parse_args()

    handler = functools.partial(Handler, directory=args.directory)
    with http.server.ThreadingHTTPServer((args.bind, args.port), handler) as server:
        print(f"Serving {args.directory} on http://{args.bind}:{args.port}/", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
