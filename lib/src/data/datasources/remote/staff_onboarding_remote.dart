import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:graphql_flutter/graphql_flutter.dart';

import '../../../domain/entity/user_entity.dart';
import '../../../domain/repo/staff_onboarding_api.dart';
import '../../../service_core/networks/app_access_exception.dart';
import '../../../service_core/networks/graphql_client_provider.dart';
import '../../model/user_model.dart';

class StaffOnboardingRemote implements StaffOnboardingApi {
  User? get _user => FirebaseAuth.instance.currentUser;

  static const _join = r'''
    mutation RegisterStaffWithInvite($token: String!, $name: String) {
      registerStaffWithInvite(token: $token, name: $name) {
        id name email phone role roles storeId
      }
    }
  ''';

  @override
  String? get email => _user?.email;

  @override
  bool get isEmailVerified => _user?.emailVerified ?? false;

  @override
  Future<bool> refreshEmailVerified() async {
    final user = _user;
    if (user == null) return false;
    await user.reload();
    final fresh = FirebaseAuth.instance.currentUser;
    if (fresh == null || !fresh.emailVerified) return false;
    // The cached ID token predates verification; the backend reads the claim
    // from the token, so it must be re-minted before the next request.
    await fresh.getIdToken(true);
    return true;
  }

  @override
  Future<void> sendVerificationEmail() async {
    await _user?.sendEmailVerification();
  }

  @override
  Future<UserEntity> joinStore(String code, {String? name}) async {
    // The code is deliberately not logged.
    debugPrint('[Onboarding] registerStaffWithInvite');
    final result = await GraphQLClientProvider.client.mutate(
      MutationOptions(
        document: gql(_join),
        variables: {'token': code, 'name': name},
        fetchPolicy: FetchPolicy.noCache,
      ),
    );
    final ex = result.exception;
    if (ex != null) {
      if (ex.graphqlErrors.isNotEmpty) {
        final err = ex.graphqlErrors.first;
        debugPrint('[Onboarding] refused: ${err.extensions?['code']}');
        throw AppAccessException(err.message, code: err.extensions?['code'] as String?);
      }
      debugPrint('[Onboarding] network error: ${ex.linkException.runtimeType}');
      throw Exception('Could not reach the server. Check your connection and try again.');
    }
    final data = result.data?['registerStaffWithInvite'] as Map<String, dynamic>?;
    if (data == null) throw Exception('Unexpected response. Please try again.');
    return UserModel.fromJson(data);
  }
}
