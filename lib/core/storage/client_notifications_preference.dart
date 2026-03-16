import 'package:shared_preferences/shared_preferences.dart';

/// Preferência de notificações do cliente (on/off).
class ClientNotificationsPreference {
  static const _key = 'client_notifications_enabled';

  Future<bool> getEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? true;
  }

  Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }
}
