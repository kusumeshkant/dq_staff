import '../../service_core/networks/app_access_exception.dart';

/// Canonical `DQ-XXXX-XXXX` form of a typed invite code, or null when the
/// input cannot be one. Mirrors the backend: case, spaces and dashes are
/// forgiven, so `dq abcd ef23` and `DQABCDEF23` both work.
String? normalizeInviteCode(String raw) {
  final s = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  if (!RegExp(r'^DQ[A-Z0-9]{8}$').hasMatch(s)) return null;
  return 'DQ-${s.substring(2, 6)}-${s.substring(6)}';
}

/// Copy for a refused invite. Switches on the server's `extensions.code`
/// (the API contract), never on the message wording.
String inviteErrorMessage(AppAccessException e) {
  switch (e.code) {
    case 'EMAIL_NOT_VERIFIED':
      return 'Verify your email first: open the link we emailed you, then tap "I\'ve verified".';
    case 'INVITE_REQUIRED':
      return 'Enter the invite code your store admin sent you.';
    case 'INVITE_INVALID':
      return 'This code is not valid for the email you signed in with. '
          'Check the code, or sign in with the address your admin invited.';
    case 'INVITE_USED':
      return 'This invite code has already been used. Ask your store admin for a new one.';
    case 'INVITE_EXPIRED':
      return 'This invite code has expired. Ask your store admin for a new one.';
    case 'INVITE_ADMIN_ACCOUNT':
      return 'Admin accounts cannot join a store as staff. Use a separate email address for staff work.';
    case 'INVITE_STAFF_OF_OTHER_STORE':
      return "This account is staff at another store. That store's admin must remove you first.";
    case 'INVITE_ALREADY_STAFF':
      return 'You are already staff at this store. Sign out and sign in again.';
  }
  final msg = e.message.trim();
  return msg.isEmpty ? 'Could not join the store. Please try again.' : msg;
}
