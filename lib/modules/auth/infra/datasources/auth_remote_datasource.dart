import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:bellory/debug_agent_log.dart';

class AuthRemoteDataSource {
  final FirebaseAuth _firebaseAuth = FirebaseAuth.instance;

  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    // #region agent log
    if (kIsWeb) {
      agentDebugLog(
        location: 'auth_remote_datasource.dart:signIn_before',
        message: 'Before signInWithEmailAndPassword',
        data: {},
        hypothesisId: 'H2',
      );
    }
    // #endregion
    try {
      return await _firebaseAuth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } catch (e) {
      // #region agent log
      if (kIsWeb) {
        final code = e is FirebaseAuthException ? e.code : null;
        agentDebugLog(
          location: 'auth_remote_datasource.dart:signIn_catch',
          message: 'signInWithEmailAndPassword threw',
          data: {
            'exceptionType': e.runtimeType.toString(),
            'code': code,
          },
          hypothesisId: 'H2,H3',
        );
      }
      // #endregion
      rethrow;
    }
  }

  Future<UserCredential> register({
    required String email,
    required String password,
  }) async {
    final credential = await _firebaseAuth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    await credential.user?.sendEmailVerification();
    return credential;
  }

  /// Reenvia o e-mail de confirmação para o usuário atual.
  Future<void> sendEmailVerification() async {
    await _firebaseAuth.currentUser?.sendEmailVerification();
  }

  /// Recarrega o usuário e retorna se o e-mail foi verificado.
  Future<bool> isEmailVerified() async {
    await _firebaseAuth.currentUser?.reload();
    return _firebaseAuth.currentUser?.emailVerified ?? false;
  }

  /// Envia e-mail para redefinir a senha.
  Future<void> sendPasswordResetEmail(String email) async {
    await _firebaseAuth.sendPasswordResetEmail(email: email);
  }

  /// Exclui a conta do usuário atual (requer login recente).
  Future<void> deleteCurrentUser() async {
    await _firebaseAuth.currentUser?.delete();
  }

  User? get currentUser => _firebaseAuth.currentUser;

  Future<void> signOut() async {
    await _firebaseAuth.signOut();
  }
}