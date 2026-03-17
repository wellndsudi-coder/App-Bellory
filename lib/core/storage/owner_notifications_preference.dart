import 'package:shared_preferences/shared_preferences.dart';

/// Preferência de notificações push para owner/admin (Configurações > Conta).
/// Por enquanto só push; e-mail e SMS podem ser adicionados depois.
class OwnerNotificationsPreference {
  static const _keyPush = 'owner_notifications_push_enabled';

  Future<bool> getPushEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyPush) ?? true;
  }

  Future<void> setPushEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyPush, value);
  }
}
