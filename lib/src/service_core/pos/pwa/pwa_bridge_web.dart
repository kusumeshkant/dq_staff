import 'dart:js_interop';

import 'pwa_bridge.dart';
import 'pwa_bridge_stub.dart';

/// `window.dqPwa`, defined in web/index.html.
extension type _DqPwa._(JSObject _) implements JSObject {
  external bool get supported;
  external bool get online;
  external bool get updateReady;
  external void subscribe(JSFunction fn);
  external bool applyUpdate();
}

@JS('dqPwa')
external _DqPwa? get _dqPwa;

class _WebPwaBridge implements PwaBridge {
  const _WebPwaBridge(this._pwa);

  final _DqPwa _pwa;

  @override
  bool get supported => _pwa.supported;

  @override
  bool get online => _pwa.online;

  @override
  bool get updateReady => _pwa.updateReady;

  @override
  void subscribe(void Function(PwaEvent event) onEvent) {
    _pwa.subscribe(((JSString type) {
      switch (type.toDart) {
        case 'online':
          onEvent(PwaEvent.online);
        case 'offline':
          onEvent(PwaEvent.offline);
        case 'update-ready':
          onEvent(PwaEvent.updateReady);
      }
    }).toJS);
  }

  @override
  bool applyUpdate() => _pwa.applyUpdate();
}

/// The web bridge, or the stub if index.html did not define `dqPwa`
/// (e.g. `flutter run -d chrome` with an old index.html).
PwaBridge createPwaBridge() {
  final pwa = _dqPwa;
  return pwa == null ? const StubPwaBridge() : _WebPwaBridge(pwa);
}
