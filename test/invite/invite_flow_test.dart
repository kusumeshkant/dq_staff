// Staff invite v2 — the app side of: verified email first, invite-only
// registration, and refusals that never reach the server.
import 'package:dq_staff/src/domain/entity/user_entity.dart';
import 'package:dq_staff/src/presentation/auth/register/register_controller.dart';
import 'package:dq_staff/src/presentation/exit/exit_binding.dart';
import 'package:dq_staff/src/presentation/exit/exit_page.dart';
import 'package:dq_staff/src/presentation/invite/invite_code.dart';
import 'package:dq_staff/src/presentation/invite/invite_code_controller.dart';
import 'package:dq_staff/src/routes/app_pages.dart';
import 'package:dq_staff/src/routes/app_routes.dart';
import 'package:dq_staff/src/routes/auth_middleware.dart';
import 'package:dq_staff/src/service_core/networks/app_access_exception.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'fakes.dart';

void main() {
  setUp(() => Get.testMode = true);

  group('normalizeInviteCode', () {
    test('forgives case, spaces and dashes', () {
      for (final typed in ['DQ-ABCD-EF23', 'dq-abcd-ef23', ' DQ ABCD EF23 ', 'DQABCDEF23', 'dq_abcd.ef23']) {
        expect(normalizeInviteCode(typed), 'DQ-ABCD-EF23', reason: typed);
      }
    });
    test('rejects anything that cannot be a code', () {
      for (final bad in ['', '   ', 'ABCD-EF23', 'DQ-ABC-EF23', 'DQ-ABCD-EF234', 'XQ-ABCD-EF23', 'hello']) {
        expect(normalizeInviteCode(bad), isNull, reason: bad);
      }
    });
  });

  group('inviteErrorMessage switches on the server code, not the wording', () {
    test('every refusal code has its own copy', () {
      final codes = ['EMAIL_NOT_VERIFIED', 'INVITE_REQUIRED', 'INVITE_INVALID', 'INVITE_USED', 'INVITE_EXPIRED',
          'INVITE_ADMIN_ACCOUNT', 'INVITE_STAFF_OF_OTHER_STORE', 'INVITE_ALREADY_STAFF'];
      final copies = codes.map((c) => inviteErrorMessage(AppAccessException('server prose', code: c))).toSet();
      expect(copies, hasLength(codes.length));
      expect(copies.any((m) => m.contains('server prose')), isFalse);
    });
    test('unknown code falls back to the server message, never blank', () {
      expect(inviteErrorMessage(const AppAccessException('Something specific', code: 'X')), 'Something specific');
      expect(inviteErrorMessage(const AppAccessException('  ', code: 'X')), isNotEmpty);
    });
  });

  group('InviteCodeController', () {
    late FakeOnboardingApi api;
    late List<UserEntity> joined;
    late InviteCodeController c;

    setUp(() {
      api = FakeOnboardingApi();
      joined = [];
      c = InviteCodeController(authRepo: FakeAuthRepo(), api: api, onJoined: (u) async => joined.add(u));
      c.onInit();
    });
    tearDown(() => c.onClose());

    test('starts from Firebase\'s verification state', () {
      expect(c.emailVerified.value, isFalse);
      api.verified = true;
      final c2 = InviteCodeController(authRepo: FakeAuthRepo(), api: api)..onInit();
      expect(c2.emailVerified.value, isTrue);
      c2.onClose();
    });

    test('unverified: a valid code is refused locally and the server is never called', () async {
      c.codeCtrl.text = 'DQ-ABCD-EF23';
      await c.submitCode();
      expect(api.joinCalls, isEmpty);
      expect(c.errorMessage.value, contains('Verify your email'));
      expect(joined, isEmpty);
    });

    test('malformed or empty code: refused locally, server never called', () async {
      api.verified = true;
      c.emailVerified.value = true;
      for (final bad in ['', 'nope', 'DQ-ABC']) {
        c.codeCtrl.text = bad;
        await c.submitCode();
        expect(c.errorMessage.value, contains('DQ-ABCD-2345'), reason: bad);
      }
      expect(api.joinCalls, isEmpty);
    });

    test('"I\'ve verified" before clicking the link: still gated, server never called', () async {
      await c.checkVerified();
      expect(api.refreshCalls, 1);
      expect(c.emailVerified.value, isFalse);
      expect(c.errorMessage.value, contains('Not verified yet'));
      c.codeCtrl.text = 'DQ-ABCD-EF23';
      await c.submitCode();
      expect(api.joinCalls, isEmpty);
    });

    test('after verification: joins with the normalised code and the registration name', () async {
      final withName = InviteCodeController(authRepo: FakeAuthRepo(), api: api, onJoined: (u) async => joined.add(u));
      Get.routing.args = {'code': 'dq abcd ef23', 'name': ' Asha '};
      withName.onInit();
      Get.routing.args = null;
      api.verifiedAfterRefresh = true;
      await withName.checkVerified();
      expect(withName.emailVerified.value, isTrue);
      await withName.submitCode();
      expect(api.joinCalls, [('DQ-ABCD-EF23', 'Asha')]);
      expect(joined.single.storeId, 'store-a');
      expect(withName.errorMessage.value, isEmpty);
      withName.onClose();
    });

    test('server says EMAIL_NOT_VERIFIED: the gate closes again', () async {
      c.emailVerified.value = true;
      api.joinThrows = const AppAccessException('x', code: 'EMAIL_NOT_VERIFIED');
      c.codeCtrl.text = 'DQ-ABCD-EF23';
      await c.submitCode();
      expect(c.emailVerified.value, isFalse);
      expect(joined, isEmpty);
    });

    for (final code in ['INVITE_INVALID', 'INVITE_USED', 'INVITE_EXPIRED', 'INVITE_ADMIN_ACCOUNT',
        'INVITE_STAFF_OF_OTHER_STORE', 'INVITE_ALREADY_STAFF']) {
      test('server refusal $code: shown, nothing completes', () async {
        c.emailVerified.value = true;
        api.joinThrows = AppAccessException('prose', code: code);
        c.codeCtrl.text = 'DQ-ABCD-EF23';
        await c.submitCode();
        expect(c.errorMessage.value, inviteErrorMessage(AppAccessException('prose', code: code)));
        expect(joined, isEmpty);
        expect(c.isLoading.value, isFalse);
      });
    }

    test('resend: sends once, then cools down', () async {
      await c.resendVerification();
      await c.resendVerification();
      expect(api.sendCalls, 1);
      expect(c.resendCooldown.value, InviteCodeController.resendCooldownSeconds);
      expect(c.infoMessage.value, contains('invitee@example.com'));
    });

    test('resend rate-limited by Firebase: says so', () async {
      api.sendThrows = Exception('[firebase_auth/too-many-requests]');
      await c.resendVerification();
      expect(c.errorMessage.value, contains('Too many'));
      expect(c.resendCooldown.value, 0);
    });
  });

  group('RegisterController', () {
    late FakeAuthRepo repo;
    late FakeOnboardingApi api;
    late List<(String, String)> created;
    late RegisterController c;

    setUp(() {
      repo = FakeAuthRepo();
      api = FakeOnboardingApi();
      created = [];
      c = RegisterController(authRepo: repo, onboarding: api, onCreated: (code, name) => created.add((code, name)));
      c.nameController.text = 'Asha';
      c.emailController.text = 'invitee@example.com';
      c.passwordController.text = 'longenough1';
    });

    for (final (label, code) in [('missing', ''), ('blank', '   '), ('malformed', 'ABCD-1234')]) {
      test('$label invite code: no Firebase account is created', () async {
        c.inviteCodeController.text = code;
        await c.register();
        expect(repo.registerCalls, isEmpty);
        expect(api.sendCalls, 0);
        expect(created, isEmpty);
        expect(c.errorMessage.value, isNotEmpty);
      });
    }

    test('short password: no Firebase account is created', () async {
      c.inviteCodeController.text = 'DQ-ABCD-EF23';
      c.passwordController.text = 'short';
      await c.register();
      expect(repo.registerCalls, isEmpty);
    });

    test('valid: creates the account, sends the verification email, hands code + name to the invite screen', () async {
      c.inviteCodeController.text = 'dq-abcd-ef23';
      await c.register();
      expect(repo.registerCalls, [('invitee@example.com', 'longenough1')]);
      expect(api.sendCalls, 1);
      expect(api.joinCalls, isEmpty, reason: 'nothing goes to the backend before verification');
      expect(created, [('DQ-ABCD-EF23', 'Asha')]);
    });

    test('verification email failing does not strand the user', () async {
      api.sendThrows = Exception('boom');
      c.inviteCodeController.text = 'DQ-ABCD-EF23';
      await c.register();
      expect(created, hasLength(1));
    });

    test('email already in use: points to sign-in, goes nowhere', () async {
      repo.registerThrows = Exception('[firebase_auth/email-already-in-use]');
      c.inviteCodeController.text = 'DQ-ABCD-EF23';
      await c.register();
      expect(c.errorMessage.value, contains('Sign in instead'));
      expect(api.sendCalls, 0);
      expect(created, isEmpty);
    });
  });

  group('routes', () {
    GetPage page(String name) => AppPages.pages.singleWhere((p) => p.name == name);

    test('/exit is the new ExitPage with its binding, behind the in-store guard', () {
      expect(AppRoutes.exit, '/exit');
      final p = page('/exit');
      expect(p.page(), isA<ExitPage>());
      expect(p.binding, isA<ExitBinding>());
      expect(p.middlewares?.whereType<AuthMiddleware>(), hasLength(1));
    });

    test('route names are unique and every in-store page is guarded', () {
      final names = AppPages.pages.map((p) => p.name).toList();
      expect(names.toSet(), hasLength(names.length));
      const open = {AppRoutes.login, AppRoutes.register, AppRoutes.invite};
      for (final p in AppPages.pages.where((p) => !open.contains(p.name))) {
        expect(p.middlewares?.whereType<AuthMiddleware>() ?? const [], hasLength(1), reason: p.name);
      }
      expect(page(AppRoutes.invite).middlewares!.whereType<SignedInMiddleware>(), hasLength(1));
    });

    UserEntity u(List<String> roles, String? storeId) =>
        UserEntity(id: 'u', role: roles.first, roles: roles, storeId: storeId);

    test('a deep link cannot skip role/store routing', () {
      expect(inStoreRedirect(signedIn: false), AppRoutes.login);
      expect(inStoreRedirect(signedIn: true), AppRoutes.login);
      expect(inStoreRedirect(signedIn: true, user: u(['customer'], 'store-a')), AppRoutes.login);
      expect(inStoreRedirect(signedIn: true, user: u(['staff'], null)), AppRoutes.invite);
      expect(inStoreRedirect(signedIn: true, user: u(['staff'], '')), AppRoutes.invite);
      expect(inStoreRedirect(signedIn: true, user: u(['staff'], 'store-a')), isNull);
      expect(inStoreRedirect(signedIn: true, user: u(['admin'], 'store-a')), isNull);
    });
  });
}
