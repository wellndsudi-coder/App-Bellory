import 'package:flutter/foundation.dart';

import '../../domain/repositories/user_repository.dart';
import '../../../scheduling/domain/usecases/get_clients_by_professional_usecase.dart' show ClientDisplay;
import '../datasources/user_remote_datasource.dart';

class UserRepositoryImpl implements UserRepository {
  final UserRemoteDataSource remote;

  UserRepositoryImpl(this.remote);

  @override
  Future<Map<String, dynamic>> getUser(String uid) {
    return remote.getUser(uid);
  }

  @override
  Future<List<Map<String, dynamic>>> getUsersByIds(
      List<String> ids) async {
    final List<Map<String, dynamic>> users = [];

    for (final id in ids) {
      try {
        final user = await remote.getUser(id);
        users.add(user);
      } catch (_) {
        // Nunca exibir UID: documento inexistente ou sem permissão → nome "Cliente" ou prefixo do e-mail
        final fallbackName = id.contains('@') ? id.split('@').first : 'Cliente';
        users.add({'uid': id, 'name': fallbackName, 'displayName': null, 'email': id});
      }
    }

    return users;
  }

  @override
  Future<ClientDisplay> createClient({
    required String tenantId,
    required String name,
    required String phone,
    required String createdByType,
    required String createdByName,
  }) async {
    final uid = await remote.createClient(
      tenantId: tenantId,
      name: name,
      phone: phone,
      createdByType: createdByType,
      createdByName: createdByName,
    );

    return ClientDisplay(id: uid, name: name);
  }

  @override
  Future<List<Map<String, dynamic>>> getUsersByTenantAndRoleRaw({
    required String tenantId,
    required String role,
  }) {
    return remote.getUsersByTenantAndRole(tenantId: tenantId, role: role);
  }

  @override
  Future<List<ClientDisplay>> getUsersByTenantAndRole(
    String tenantId,
    String role,
  ) async {
    return getClientDisplaysByTenantAndRole(tenantId, role);
  }

  static bool _hasRole(Map<String, dynamic> e, String role) {
    if ((e['role'] as String?) == role) return true;
    final roles = e['roles'];
    if (roles is List) {
      return roles.any((r) => r == role);
    }
    return false;
  }

  @override
  Future<List<ClientDisplay>> getClientDisplaysByTenantAndRole(
    String tenantId,
    String role,
  ) async {
    // Busca por tenantId e filtra por role/roles em memória, para suportar
    // documentos com "role" ou apenas "roles" (ex.: clientes com roles: ['client']).
    final data = await remote.getUsersByTenant(tenantId);
    final filtered = data.where((e) => _hasRole(e, role)).toList();
    debugPrint('[getClientDisplaysByTenantAndRole] tenantId=$tenantId role=$role total=${data.length} clientes=${filtered.length}');
    return filtered.map((e) {
      final name = (e['name'] as String?) ?? '';
      final email = (e['email'] as String?) ?? '';
      return ClientDisplay(
        id: (e['uid'] as String?) ?? '',
        name: name.isNotEmpty ? name : (email.isNotEmpty ? email : 'Cliente'),
      );
    }).toList();
  }

  @override
  Future<void> updateUser(String uid, Map<String, dynamic> data) {
    return remote.updateUser(uid: uid, data: data);
  }
}
