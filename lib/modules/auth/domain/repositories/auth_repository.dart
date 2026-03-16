import 'package:bellory/modules/auth/domain/entities/auth_user.dart';

abstract class AuthRepository {
  Future<AuthUser> signIn(String email, String password);
  Future<AuthUser> register(String email, String password);
  Future<void> signOut();
  Future<void> sendEmailVerification();
  Future<bool> isEmailVerified();
  Future<void> sendPasswordResetEmail(String email);
  Future<void> deleteCurrentUser();
}
