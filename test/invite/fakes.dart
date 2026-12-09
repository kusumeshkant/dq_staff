import 'package:dq_staff/src/domain/entity/store_entity.dart';
import 'package:dq_staff/src/domain/entity/user_entity.dart';
import 'package:dq_staff/src/domain/repo/auth_repository.dart';
import 'package:dq_staff/src/domain/repo/staff_onboarding_api.dart';

/// Records every call; answers are scripted per test.
class FakeOnboardingApi implements StaffOnboardingApi {
  @override
  String? email = 'invitee@example.com';
  bool verified = false;
  bool verifiedAfterRefresh = false;
  Object? joinThrows;
  Object? sendThrows;

  int refreshCalls = 0;
  int sendCalls = 0;
  final joinCalls = <(String code, String? name)>[];

  @override
  bool get isEmailVerified => verified;

  @override
  Future<bool> refreshEmailVerified() async {
    refreshCalls++;
    verified = verifiedAfterRefresh;
    return verified;
  }

  @override
  Future<void> sendVerificationEmail() async {
    sendCalls++;
    if (sendThrows != null) throw sendThrows!;
  }

  @override
  Future<UserEntity> joinStore(String code, {String? name}) async {
    joinCalls.add((code, name));
    if (joinThrows != null) throw joinThrows!;
    return UserEntity(id: 'u1', name: name, email: email, role: 'staff', roles: const ['staff'], storeId: 'store-a');
  }
}

class FakeAuthRepo implements AuthRepository {
  final registerCalls = <(String email, String password)>[];
  Object? registerThrows;

  @override
  Future<void> registerWithEmail(String email, String password) async {
    registerCalls.add((email, password));
    if (registerThrows != null) throw registerThrows!;
  }

  @override
  Future<void> loginWithEmail(String email, String password) async {}
  @override
  Future<UserEntity> getProfile() => throw UnimplementedError();
  @override
  Future<UserEntity> validateAppAccess() => throw UnimplementedError();
  @override
  Future<StoreEntity?> getStoreById(String id) async => null;
  @override
  Future<void> updateProfileName(String name) async {}
  @override
  Future<void> updateFcmToken(String token) async {}
  @override
  Future<void> signOut() async {}
}
