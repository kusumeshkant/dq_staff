import 'package:dq_staff/src/constants/app_config.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../domain/repo/auth_repository.dart';
import '../../../domain/repo/staff_onboarding_api.dart';
import '../../invite/invite_code.dart';
import '../../../routes/app_routes.dart';
import '../../../service_core/networks/graphql_client_provider.dart';

class RegisterController extends GetxController {
  final AuthRepository authRepo;
  final StaffOnboardingApi onboarding;

  /// Where a created account goes next. Injected so tests can observe it.
  final void Function(String code, String name)? onCreated;

  RegisterController({required this.authRepo, required this.onboarding, this.onCreated});

  final isLoading = false.obs;
  final errorMessage = ''.obs;
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final inviteCodeController = TextEditingController();
  final obscurePassword = true.obs;

  @override
  void onClose() {
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    inviteCodeController.dispose();
    super.onClose();
  }

  /// Staff signup: Firebase account → verification email → invite screen.
  ///
  /// The backend only redeems an invite for a VERIFIED email, so nothing is
  /// sent to it here. The invite screen holds the code and name, waits for the
  /// verification click, and then joins the store. If the user leaves before
  /// that, signing in later lands on the same screen.
  Future<void> register() async {
    final name = nameController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text.trim();
    final code = normalizeInviteCode(inviteCodeController.text);

    if (name.isEmpty || email.isEmpty || password.isEmpty) {
      errorMessage.value = 'Please fill in all fields.';
      return;
    }
    // Checked before any account exists: an invite is the only way in.
    if (inviteCodeController.text.trim().isEmpty) {
      errorMessage.value =
          'An invite code is required. Ask your store admin to send you one.';
      return;
    }
    if (code == null) {
      errorMessage.value = 'Enter the invite code from your admin, like DQ-ABCD-2345.';
      return;
    }
    if (password.length < 8) {
      errorMessage.value = 'Password must be at least 8 characters.';
      return;
    }

    isLoading.value = true;
    errorMessage.value = '';

    try {
      debugPrint('[Register] creating Firebase account');
      await authRepo.registerWithEmail(email, password);
    } catch (e) {
      debugPrint('[Register] Firebase signup failed: $e');
      errorMessage.value = _friendlyFirebaseError(e.toString());
      isLoading.value = false;
      return;
    }

    try {
      await onboarding.sendVerificationEmail();
    } catch (e) {
      // Non-fatal: the invite screen offers "Resend email".
      debugPrint('[Register] verification email failed: $e');
    }
    await GraphQLClientProvider.reinitWithToken();
    isLoading.value = false;
    (onCreated ?? _goToInvite)(code, name);
  }

  void _goToInvite(String code, String name) =>
      Get.offAllNamed(AppRoutes.invite, arguments: {'code': code, 'name': name});

  String _friendlyFirebaseError(String raw) {
    if (raw.contains('email-already-in-use')) {
      return 'An account with this email already exists. Sign in instead: '
          "you'll be asked to verify your email and enter your invite code.";
    }
    if (raw.contains('invalid-email')) return 'Invalid email address.';
    if (raw.contains('weak-password')) {
      return 'Password is too weak. Use at least 8 characters.';
    }
    if (raw.contains('network-request-failed') || raw.contains('network')) {
      return 'Network error. Check your connection and try again.';
    }
    if (AppConfig.isUat) {
      final msg = raw.startsWith('Exception: ')
          ? raw.substring('Exception: '.length)
          : raw;
      return '[UAT] $msg';
    }
    return 'Registration failed. Please try again.';
  }
}
