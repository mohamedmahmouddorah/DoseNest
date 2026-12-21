import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

class FirebaseNotReadyException implements Exception {
  const FirebaseNotReadyException();
}

class AuthService {
  static FirebaseAuth get _auth {
    if (Firebase.apps.isEmpty) throw const FirebaseNotReadyException();
    return FirebaseAuth.instance;
  }

  static Future<UserCredential> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await credential.user?.updateDisplayName(name.trim());
    // Refresh so displayName is available immediately on the returned user.
    await credential.user?.reload();
    return credential;
  }

  static Future<UserCredential> signIn({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  static Future<void> updateDisplayName(String name) async {
    final user = _auth.currentUser;
    if (user == null) throw const FirebaseNotReadyException();
    await user.updateDisplayName(name.trim());
    await user.reload();
  }

  static Future<void> sendPasswordReset(String email) {
    return _auth.sendPasswordResetEmail(email: email.trim());
  }

  static Future<void> signOut() => _auth.signOut();
}
