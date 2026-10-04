import '../entity/user_entity.dart';

/// What the invite screen needs from Firebase and the backend — kept behind an
/// interface so the screen logic is tested against a fake.
abstract class StaffOnboardingApi {
  /// The signed-in Firebase email, or null when signed out.
  String? get email;

  /// Last known verification state (no network).
  bool get isEmailVerified;

  /// Reloads the Firebase user. When it is now verified, also forces an ID
  /// token refresh so the backend sees the `email_verified` claim.
  Future<bool> refreshEmailVerified();

  Future<void> sendVerificationEmail();

  /// registerStaffWithInvite: creates the staff account, or adds staff to the
  /// existing one. Throws AppAccessException carrying the server's code.
  Future<UserEntity> joinStore(String code, {String? name});
}
