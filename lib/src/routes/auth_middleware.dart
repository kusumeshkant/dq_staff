import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import '../domain/entity/user_entity.dart';
import '../service_core/auth/session_manager.dart';
import 'app_routes.dart';

/// Where an in-store page must send the visitor instead, or null to allow it.
String? inStoreRedirect({required bool signedIn, UserEntity? user}) {
  if (!signedIn) return AppRoutes.login;
  if (user == null || !(user.isStaff || user.isAdmin)) return AppRoutes.login;
  if (user.storeId == null || user.storeId!.isEmpty) return AppRoutes.invite;
  return null;
}

/// In-store pages. With path URLs any of them can be opened directly, so the
/// role/store routing that cold start does must hold here too: a staff or
/// admin profile with a store, or back to login / the invite screen.
class AuthMiddleware extends GetMiddleware {
  @override
  RouteSettings? redirect(String? route) {
    final to = inStoreRedirect(
      signedIn: FirebaseAuth.instance.currentUser != null,
      user: Get.isRegistered<SessionManager>() ? Get.find<SessionManager>().currentUser.value : null,
    );
    return to == null ? null : RouteSettings(name: to);
  }
}

/// The invite screen needs only a Firebase sign-in (no DQ account yet).
class SignedInMiddleware extends GetMiddleware {
  @override
  RouteSettings? redirect(String? route) =>
      FirebaseAuth.instance.currentUser == null
          ? const RouteSettings(name: AppRoutes.login)
          : null;
}
