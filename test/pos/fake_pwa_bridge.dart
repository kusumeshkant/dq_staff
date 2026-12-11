import 'package:dq_staff/src/service_core/pos/pwa/pwa_bridge.dart';

/// Scriptable PWA shell: tests set the state and fire events.
class FakePwaBridge implements PwaBridge {
  FakePwaBridge({this.online = true, this.updateReady = false, this.supported = true});

  @override
  bool supported;

  @override
  bool online;

  @override
  bool updateReady;

  int applyCalls = 0;
  final _listeners = <void Function(PwaEvent)>[];

  @override
  void subscribe(void Function(PwaEvent event) onEvent) => _listeners.add(onEvent);

  @override
  bool applyUpdate() {
    applyCalls++;
    return updateReady;
  }

  void emit(PwaEvent event) {
    switch (event) {
      case PwaEvent.online:
        online = true;
      case PwaEvent.offline:
        online = false;
      case PwaEvent.updateReady:
        updateReady = true;
    }
    for (final l in _listeners) {
      l(event);
    }
  }
}
