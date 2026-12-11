{{flutter_js}}
{{flutter_build_config}}

// WP-17: no serviceWorkerSettings, so Flutter's own service worker is not
// registered (web/sw.js is, from index.html). CanvasKit loads from this
// build, not from the gstatic CDN, so the app can start offline.
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: 'canvaskit/',
  },
});
