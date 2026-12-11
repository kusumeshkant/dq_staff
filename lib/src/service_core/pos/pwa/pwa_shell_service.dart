import 'package:get/get.dart';

import 'pwa_bridge.dart';

/// PWA shell state for the whole app (WP-17; TRD 19 §4.3, 13 POS-OFF-001).
///
/// * [online]: drives the "Offline: billing needs internet" banner.
/// * [updateReady]: a new version is installed and waiting.
/// * [billOpen]: set by the counter (WP-10) while a bill is in progress.
///   While it is true the update prompt is hidden and [applyUpdate] refuses,
///   so an update never interrupts a bill.
///
/// WP-10 hook:
/// ```dart
/// Get.find<PwaShellService>().setBillOpen(true);   // first line added / payment started
/// Get.find<PwaShellService>().setBillOpen(false);  // bill saved, cancelled or held
/// ```
class PwaShellService extends GetxService {
  PwaShellService(this._bridge);

  final PwaBridge _bridge;

  final RxBool online = true.obs;
  final RxBool updateReady = false.obs;
  final RxBool billOpen = false.obs;

  bool get supported => _bridge.supported;

  /// Show the update prompt: a version waits and no bill is open.
  bool get canApplyUpdate => updateReady.value && !billOpen.value;

  @override
  void onInit() {
    super.onInit();
    online.value = _bridge.online;
    updateReady.value = _bridge.updateReady;
    _bridge.subscribe(_onEvent);
  }

  void _onEvent(PwaEvent event) {
    switch (event) {
      case PwaEvent.online:
        online.value = true;
      case PwaEvent.offline:
        online.value = false;
      case PwaEvent.updateReady:
        updateReady.value = true;
    }
  }

  /// WP-10 reports whether a bill is in progress.
  void setBillOpen(bool open) => billOpen.value = open;

  /// Restarts into the waiting version. Returns false (and does nothing)
  /// while a bill is open or when no version waits.
  bool applyUpdate() {
    if (!canApplyUpdate) return false;
    return _bridge.applyUpdate();
  }
}
