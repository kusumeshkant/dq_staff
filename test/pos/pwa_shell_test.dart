// WP-17: PWA shell state and banners.
import 'package:dq_staff/src/presentation/pos/shell/pwa_shell_banner.dart';
import 'package:dq_staff/src/service_core/pos/pwa/pwa_bridge.dart';
import 'package:dq_staff/src/service_core/pos/pwa/pwa_bridge_stub.dart' show StubPwaBridge;
import 'package:dq_staff/src/service_core/pos/pwa/pwa_shell_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'fake_pwa_bridge.dart';

PwaShellService put(FakePwaBridge bridge) => Get.put(PwaShellService(bridge));

Widget app() => GetMaterialApp(
      builder: (context, child) => PwaShellBanner(child: child ?? const SizedBox.shrink()),
      home: const Scaffold(body: Text('page')),
    );

void main() {
  setUp(() => Get.testMode = true);
  tearDown(Get.reset);

  group('PwaShellService', () {
    test('starts from the bridge state and follows its events', () {
      final bridge = FakePwaBridge(online: false);
      final pwa = put(bridge);
      expect(pwa.online.value, isFalse);
      expect(pwa.updateReady.value, isFalse);
      bridge.emit(PwaEvent.online);
      expect(pwa.online.value, isTrue);
      bridge.emit(PwaEvent.offline);
      expect(pwa.online.value, isFalse);
      bridge.emit(PwaEvent.updateReady);
      expect(pwa.updateReady.value, isTrue);
    });

    test('never applies an update while a bill is open', () {
      final bridge = FakePwaBridge(updateReady: true);
      final pwa = put(bridge);
      pwa.setBillOpen(true);
      expect(pwa.canApplyUpdate, isFalse);
      expect(pwa.applyUpdate(), isFalse);
      expect(bridge.applyCalls, 0);

      pwa.setBillOpen(false);
      expect(pwa.canApplyUpdate, isTrue);
      expect(pwa.applyUpdate(), isTrue);
      expect(bridge.applyCalls, 1);
    });

    test('nothing to apply when no version waits', () {
      final bridge = FakePwaBridge();
      expect(put(bridge).applyUpdate(), isFalse);
      expect(bridge.applyCalls, 0);
    });

    test('the stub (Android, VM) is online with no service worker', () {
      const stub = StubPwaBridge();
      expect([stub.supported, stub.online, stub.updateReady, stub.applyUpdate()], [false, true, false, false]);
      expect(createPwaBridge(), isA<StubPwaBridge>());
    });
  });

  group('PwaShellBanner', () {
    testWidgets('online, no update: only the page', (tester) async {
      put(FakePwaBridge());
      await tester.pumpWidget(app());
      expect(find.text('page'), findsOneWidget);
      expect(find.byKey(const Key('pwa-offline-banner')), findsNothing);
      expect(find.byKey(const Key('pwa-update-banner')), findsNothing);
    });

    testWidgets('offline open shows "billing needs internet"; it goes away online', (tester) async {
      final bridge = FakePwaBridge(online: false);
      put(bridge);
      await tester.pumpWidget(app());
      expect(find.text(PwaShellBanner.offlineText), findsOneWidget);
      expect(find.text('page'), findsOneWidget);

      bridge.emit(PwaEvent.online);
      await tester.pump();
      expect(find.text(PwaShellBanner.offlineText), findsNothing);

      bridge.emit(PwaEvent.offline);
      await tester.pump();
      expect(find.text(PwaShellBanner.offlineText), findsOneWidget);
    });

    testWidgets('update prompt is hidden mid-bill and shown after it', (tester) async {
      final bridge = FakePwaBridge();
      final pwa = put(bridge);
      await tester.pumpWidget(app());

      pwa.setBillOpen(true);
      bridge.emit(PwaEvent.updateReady);
      await tester.pump();
      expect(find.byKey(const Key('pwa-update-banner')), findsNothing);

      pwa.setBillOpen(false);
      await tester.pump();
      expect(find.text(PwaShellBanner.updateText), findsOneWidget);

      await tester.tap(find.byKey(const Key('pwa-update-restart')));
      expect(bridge.applyCalls, 1);
    });

    testWidgets('a bill opening hides a prompt that is already showing', (tester) async {
      final pwa = put(FakePwaBridge(updateReady: true));
      await tester.pumpWidget(app());
      expect(find.byKey(const Key('pwa-update-banner')), findsOneWidget);
      pwa.setBillOpen(true);
      await tester.pump();
      expect(find.byKey(const Key('pwa-update-banner')), findsNothing);
    });

    testWidgets('without the service the page is shown unchanged', (tester) async {
      await tester.pumpWidget(app());
      expect(find.text('page'), findsOneWidget);
      expect(find.byType(Column), findsNothing);
    });
  });
}
