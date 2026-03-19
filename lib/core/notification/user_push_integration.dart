import 'package:bellory/core/notification/fcm_token_service.dart';

/// Push transacional via FCM (Google). Token em users/{uid}.fcmToken; Cloud Functions enviam por FCM.
class UserPushIntegration {
  UserPushIntegration({FcmTokenService? fcmTokenService})
      : _fcm = fcmTokenService ?? FcmTokenService();

  final FcmTokenService _fcm;

  Future<void> onSignedIn(String uid) async {
    await _fcm.registerToken(uid);
  }

  Future<void> onSignedOut(String uid) async {
    try {
      await _fcm.clearToken(uid);
    } catch (_) {
      // Doc pode não existir
    }
  }
}
