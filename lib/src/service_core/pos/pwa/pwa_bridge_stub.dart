import 'pwa_bridge.dart';

/// Android and VM tests: no service worker, always online, never an update.
class StubPwaBridge implements PwaBridge {
  const StubPwaBridge();

  @override
  bool get supported => false;

  @override
  bool get online => true;

  @override
  bool get updateReady => false;

  @override
  void subscribe(void Function(PwaEvent event) onEvent) {}

  @override
  bool applyUpdate() => false;
}

PwaBridge createPwaBridge() => const StubPwaBridge();
