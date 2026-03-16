import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// IDs de agendamentos que o cliente escolheu ocultar do histórico.
class ClientHistoryHiddenStorage {
  static const _key = 'client_history_hidden_ids';

  Future<Set<String>> getHiddenIds() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_key);
    if (json == null) return {};
    try {
      final list = jsonDecode(json) as List<dynamic>?;
      return (list ?? []).map((e) => e.toString()).toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> hideIds(Iterable<String> ids) async {
    final set = await getHiddenIds();
    set.addAll(ids);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(set.toList()));
  }

  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
