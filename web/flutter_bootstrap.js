{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  config: {
    // Characters Tada's own fonts lack (every emoji) are drawn with Noto fallback fonts. The
    // engine fetches them from Google's CDN by default; Tada serves its own copies instead
    // (web/fonts/noto, filled by tool/mirror_noto.py), so emoji work offline. No service
    // worker: Flutter's is deprecated, and tool/serve.py's no-cache keeps windows fresh.
    fontFallbackBaseUrl: "fonts/noto/",
  },
});
