import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../domain/entity/user_entity.dart';
import '../../domain/repo/auth_repository.dart';
import '../../domain/repo/staff_onboarding_api.dart';
import '../../service_core/auth/session_manager.dart';
import '../../service_core/networks/app_access_exception.dart';
import '../../service_core/networks/graphql_client_provider.dart';
import '../../service_core/notifications/notification_service.dart';
import '../../routes/app_routes.dart';
import 'invite_code.dart';

/// Join a store with an admin's invite code.
///
/// The backend only honours an invite for a VERIFIED email, so the screen
/// gates on verification first: nothing is sent to the server until Firebase
/// says the address is verified (and the ID token has been re-minted to carry
/// that claim). Reached from Register (code + name passed as arguments) and
/// from Login when the account has no store yet.
class InviteCodeController extends GetxController {
  final AuthRepository authRepo;
  final StaffOnboardingApi api;

  /// What happens after a successful join. Injected so tests can observe it.
  final Future<void> Function(UserEntity user)? onJoined;

  InviteCodeController({required this.authRepo, required this.api, this.onJoined});

  static const resendCooldownSeconds = 60;

  final codeCtrl = TextEditingController();
  final isLoading = false.obs;
  final isChecking = false.obs;
  final errorMessage = ''.obs;
  final infoMessage = ''.obs;
  final emailVerified = false.obs;
  final resendCooldown = 0.obs;
  String? _name;
  Timer? _cooldownTimer;

  String get email => api.email ?? 'your email address';

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    if (args is Map) {
      final code = args['code'];
      if (code is String) codeCtrl.text = code;
      final name = args['name'];
      if (name is String && name.trim().isNotEmpty) _name = name.trim();
    }
    emailVerified.value = api.isEmailVerified;
  }

  /// "I've verified" — re-reads the Firebase user.
  Future<void> checkVerified() async {
    if (isChecking.value) return;
    isChecking.value = true;
    errorMessage.value = '';
    infoMessage.value = '';
    try {
      emailVerified.value = await api.refreshEmailVerified();
      if (!emailVerified.value) {
        errorMessage.value = 'Not verified yet. Open the link we sent to $email, then try again.';
      }
    } catch (_) {
      errorMessage.value = 'Could not check your verification. Check your connection and try again.';
    } finally {
      isChecking.value = false;
    }
  }

  Future<void> resendVerification() async {
    if (resendCooldown.value > 0) return;
    errorMessage.value = '';
    infoMessage.value = '';
    try {
      await api.sendVerificationEmail();
      infoMessage.value = 'Verification email sent to $email.';
      _startCooldown();
    } catch (e) {
      errorMessage.value = e.toString().contains('too-many-requests')
          ? 'Too many emails sent. Wait a few minutes, then try again.'
          : 'Could not send the email. Please try again.';
    }
  }

  void _startCooldown() {
    resendCooldown.value = resendCooldownSeconds;
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      resendCooldown.value -= 1;
      if (resendCooldown.value <= 0) t.cancel();
    });
  }

  Future<void> submitCode() async {
    if (isLoading.value) return;
    errorMessage.value = '';
    infoMessage.value = '';

    final code = normalizeInviteCode(codeCtrl.text);
    if (code == null) {
      errorMessage.value = 'Enter the invite code from your admin, like DQ-ABCD-2345.';
      return;
    }
    if (!emailVerified.value) {
      errorMessage.value = 'Verify your email first: open the link we sent to $email.';
      return;
    }

    isLoading.value = true;
    try {
      final user = await api.joinStore(code, name: _name);
      await (onJoined ?? _completeJoin)(user);
    } on AppAccessException catch (e) {
      if (e.code == 'EMAIL_NOT_VERIFIED') emailVerified.value = false;
      errorMessage.value = inviteErrorMessage(e);
    } catch (e) {
      errorMessage.value = e.toString().replaceFirst('Exception: ', '');
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _completeJoin(UserEntity user) async {
    final session = Get.find<SessionManager>();
    session.setUser(user);
    await session.cacheProfile(user);
    if (user.storeId != null) {
      try {
        final store = await authRepo.getStoreById(user.storeId!);
        if (store != null) session.setStore(store);
      } catch (_) {}
    }
    final fcmToken = await Get.find<NotificationService>().getToken();
    if (fcmToken != null) await authRepo.updateFcmToken(fcmToken);
    Get.offAllNamed(AppRoutes.home);
  }

  Future<void> signOut() async {
    GraphQLClientProvider.reset();
    try { await authRepo.signOut(); } catch (_) {}
    await Get.find<SessionManager>().expireSession();
  }

  @override
  void onClose() {
    _cooldownTimer?.cancel();
    codeCtrl.dispose();
    super.onClose();
  }
}
