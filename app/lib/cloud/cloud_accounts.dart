import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:gmu_protocol/gmu_protocol.dart';

import 'firebase_options.dart';

typedef CloudUser = ({String name, String email});

/// Accounts that do not belong to a chat server.
abstract interface class CloudAccounts {
  /// Who is signed in on this device.
  CloudUser? get current;

  Future<void> signInWithGoogle();
  Future<void> register({
    required String name,
    required String email,
    required String password,
  });
  Future<void> signIn({required String email, required String password});
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
  Future<void> delete();
}

/// Sign-in with Google or an email address through Firebase Authentication.
/// Nothing else of Firebase is used, and no messages are stored there.
class FirebaseAccounts implements CloudAccounts {
  FirebaseAccounts._(this._auth);

  /// Off for web apps served by a chat server, which has its own accounts:
  /// `flutter build web --dart-define=FIREBASE=false`.
  static const isEnabled = bool.fromEnvironment('FIREBASE', defaultValue: true);

  final FirebaseAuth _auth;

  /// Null when Firebase is turned off.
  static Future<CloudAccounts?> start() async {
    final options = firebaseOptions;
    if (!isEnabled || options == null) return null;
    try {
      return await _start(options).timeout(const Duration(seconds: 8));
    } on Object catch (error) {
      debugPrint('Firebase is not available: $error');
      return const UnreachableAccounts();
    }
  }

  static Future<FirebaseAccounts> _start(FirebaseOptions options) async {
    await Firebase.initializeApp(options: options);
    final auth = FirebaseAuth.instance;
    // The first event arrives once the sign-in from last time is restored.
    await auth.authStateChanges().first;
    return FirebaseAccounts._(auth);
  }

  @override
  CloudUser? get current {
    final user = _auth.currentUser;
    if (user == null) return null;
    final email = user.email ?? '';
    final name = user.displayName?.trim() ?? '';
    return (name: name.isEmpty ? email.split('@').first : name, email: email);
  }

  @override
  Future<void> signInWithGoogle() => _try(() async {
    final google = GoogleAuthProvider()
      ..setCustomParameters({'prompt': 'select_account'});
    await (kIsWeb
        ? _auth.signInWithPopup(google)
        : _auth.signInWithProvider(google));
  });

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) => _try(() async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    await result.user!.updateDisplayName(name);
    await result.user!.reload();
  });

  @override
  Future<void> signIn({required String email, required String password}) =>
      _try(
        () =>
            _auth.signInWithEmailAndPassword(email: email, password: password),
      );

  @override
  Future<void> sendPasswordReset(String email) =>
      _try(() => _auth.sendPasswordResetEmail(email: email));

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> delete() => _try(() async => _auth.currentUser?.delete());

  static Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } on FirebaseAuthException catch (error) {
      debugPrint('Sign-in failed: ${error.code}');
      throw ApiError(ErrorCode.invalid, explain(error.code));
    }
  }

  @visibleForTesting
  static String explain(String code) => switch (code) {
    'email-already-in-use' => 'This email has an account. Sign in instead',
    'invalid-email' => 'Check the email address',
    'weak-password' => 'Choose a longer password',
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' => 'The email or password is wrong',
    'user-disabled' => 'This account is turned off',
    'too-many-requests' => 'Too many tries. Wait a few minutes',
    'network-request-failed' => 'No connection. Check your internet',
    'popup-closed-by-user' ||
    'cancelled-popup-request' ||
    'web-context-canceled' ||
    'web-context-cancelled' => 'Signing in was cancelled',
    'popup-blocked' => 'Allow pop-ups for this page and try again',
    'account-exists-with-different-credential' =>
      'This email signs in another way. Use your email and password',
    'requires-recent-login' =>
      'Sign out, sign in again, and then delete the account',
    'operation-not-allowed' => 'This way of signing in is not turned on',
    _ => 'Signing in did not work. Try again',
  };
}

/// Stands in when Firebase could not be loaded, and says so on every try.
class UnreachableAccounts implements CloudAccounts {
  const UnreachableAccounts();

  static Future<void> _fail() => Future.error(
    const ApiError(
      ErrorCode.invalid,
      'Signing in is out of reach. Check your internet and start again',
    ),
  );

  @override
  CloudUser? get current => null;

  @override
  Future<void> signInWithGoogle() => _fail();

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) => _fail();

  @override
  Future<void> signIn({required String email, required String password}) =>
      _fail();

  @override
  Future<void> sendPasswordReset(String email) => _fail();

  @override
  Future<void> signOut() async {}

  @override
  Future<void> delete() => _fail();
}
