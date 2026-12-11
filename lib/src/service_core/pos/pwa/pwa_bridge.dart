// The app's view of the PWA shell (WP-17): the service worker and the
// browser's online state, exposed by `window.dqPwa` in web/index.html.
//
// Web: pwa_bridge_web.dart. Android and tests: pwa_bridge_stub.dart (no
// service worker, always online, never an update).
import 'pwa_bridge_stub.dart' if (dart.library.js_interop) 'pwa_bridge_web.dart' as impl;

/// Events from the shell.
enum PwaEvent { online, offline, updateReady }

abstract class PwaBridge {
  /// True when a service worker can run (web, secure context).
  bool get supported;

  /// The browser's online state (`navigator.onLine`). A connectivity
  /// heartbeat to the API is WP-20's job (13 POS-OFF-004).
  bool get online;

  /// A new app version is installed and waiting.
  bool get updateReady;

  /// Calls [onEvent] for every later event.
  void subscribe(void Function(PwaEvent event) onEvent);

  /// Switches to the waiting version (the page reloads). False if none waits.
  bool applyUpdate();
}

/// The bridge for this platform.
PwaBridge createPwaBridge() => impl.createPwaBridge();
