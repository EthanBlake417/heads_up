import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Admin mode = signed in to Firebase with an email/password account.
///
/// The app only uses this to show admin screens. What actually protects the
/// online decks is the Firestore security rules (firestore.rules), which
/// accept writes only from the admin account's user ID.
class AdminModeManager {
  static final AdminModeManager _instance = AdminModeManager._internal();
  factory AdminModeManager() => _instance;
  AdminModeManager._internal();

  /// For tests: subclass and override [isAdminModeEnabled].
  @visibleForTesting
  AdminModeManager.forTesting();

  FirebaseAuth get _auth => FirebaseAuth.instance;

  Future<bool> isAdminModeEnabled() async {
    try {
      // Wait for Firebase to restore a saved sign-in on startup.
      final user = _auth.currentUser ?? await _auth.authStateChanges().first;
      return user != null;
    } catch (e) {
      debugPrint('AdminModeManager.isAdminModeEnabled error: $e');
      return false;
    }
  }

  String? get signedInEmail => _auth.currentUser?.email;

  /// Signs in. Returns null on success, or a message to show the user.
  Future<String?> signIn(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(
          email: email.trim(), password: password);
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'invalid-email':
          return 'That email address is not valid.';
        case 'user-disabled':
          return 'This account has been disabled.';
        case 'too-many-requests':
          return 'Too many attempts. Try again later.';
        case 'network-request-failed':
          return 'No internet connection.';
        default:
          // user-not-found, wrong-password, invalid-credential, ...
          return 'Incorrect email or password.';
      }
    } catch (e) {
      return 'Sign-in failed: $e';
    }
  }

  Future<void> disableAdminMode() => _auth.signOut();
}
