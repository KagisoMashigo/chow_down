import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'cloud_sync.dart';
import 'firebase_options.dart';

/// Something to tell the person, in words they can use.
class AccountException implements Exception {
  const AccountException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Who is signed in, if anyone. Nothing in the app needs an account: it only keeps a copy
/// of the recipes, and brings back the ones saved with the first version.
class Account extends ChangeNotifier {
  Account(this._sync);

  final CloudSync _sync;
  User? _user;
  bool available = false;

  String? get email => _user?.email;
  bool get signedIn => _user != null;
  bool get usesPassword => _user?.providerData.any((i) => i.providerId == 'password') ?? false;

  /// [options] is for tests, with a pretend Firebase.
  Future<void> start({FirebaseOptions? options}) async {
    try {
      await Firebase.initializeApp(options: options ?? firebaseOptions);
      // The cookbook is kept on the phone already.
      final db = FirebaseFirestore.instance;
      db.settings = db.settings.copyWith(persistenceEnabled: false);
    } catch (e) {
      debugPrint('Firebase: $e'); // The app works without it.
      return;
    }
    available = true;
    FirebaseAuth.instance.authStateChanges().listen((user) {
      final was = _user?.uid;
      _user = user;
      notifyListeners();
      if (user == null) {
        _sync.signedOut();
      } else if (user.uid != was) {
        unawaited(_sync.signedIn(user.uid));
      }
    });
    notifyListeners();
  }

  Future<void> signIn(String email, String password) => _try(
    () => FirebaseAuth.instance.signInWithEmailAndPassword(email: email.trim(), password: password),
  );

  Future<void> create(String email, String password) => _try(
    () => FirebaseAuth.instance.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    ),
  );

  Future<void> resetPassword(String email) =>
      _try(() => FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim()));

  Future<void>? _google;

  /// False if the person changed their mind.
  Future<bool> signInWithGoogle() async {
    try {
      final credential = await _googleCredential();
      await _try(() => FirebaseAuth.instance.signInWithCredential(credential));
      return true;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      debugPrint('Google: $e');
      throw const AccountException('Can’t sign in with Google. Try again or use your email.');
    }
  }

  Future<OAuthCredential> _googleCredential() async {
    await (_google ??= GoogleSignIn.instance.initialize(
      clientId: defaultTargetPlatform == TargetPlatform.iOS ? googleIosClientId : null,
      serverClientId: googleServerClientId,
    ));
    final account = await GoogleSignIn.instance.authenticate();
    return GoogleAuthProvider.credential(idToken: account.authentication.idToken);
  }

  Future<void> signOut() => _try(() async {
    if (_google != null) await GoogleSignIn.instance.signOut();
    await FirebaseAuth.instance.signOut();
  });

  /// Deletes the account and everything it has in the cloud. Asks who it is first, as the
  /// recipes would be gone before Firebase refused to delete the account.
  Future<bool> delete({String? password}) async {
    final user = _user!;
    try {
      final credential = usesPassword
          ? EmailAuthProvider.credential(email: user.email!, password: password ?? '')
          : await _googleCredential();
      await _try(() async {
        await user.reauthenticateWithCredential(credential);
        await _sync.deleteCloudCopy();
        await user.delete();
      });
      return true;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      throw const AccountException('Can’t sign in with Google. Account not deleted.');
    }
  }

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      debugPrint('Auth: ${e.code}');
      throw AccountException(switch (e.code) {
        'invalid-email' => 'Email address not valid',
        'invalid-credential' || 'wrong-password' || 'user-not-found' => 'Wrong email or password',
        'user-mismatch' => 'Wrong account. Choose the one you’re signed in with.',
        'email-already-in-use' => 'This email already has an account. Sign in instead.',
        'weak-password' => 'Password needs at least 6 characters',
        'too-many-requests' => 'Too many attempts. Try again in a few minutes.',
        'network-request-failed' => 'No connection. Try again.',
        _ => 'Something went wrong (${e.code}). Try again.',
      });
    } on FirebaseException catch (e) {
      throw AccountException('Can’t connect (${e.code}). Try again.');
    } on TimeoutException {
      throw const AccountException('Can’t connect. Try again.');
    }
  }
}
