import '../../../scheduling/domain/usecases/get_clients_by_professional_usecase.dart' show ClientDisplay;

abstract class UserRepository {
  Future<Map<String, dynamic>> getUser(String uid);

  Future<List<Map<String, dynamic>>> getUsersByIds(
      List<String> ids);

  Future<List<Map<String, dynamic>>> getUsersByTenantAndRoleRaw({
    required String tenantId,
    required String role,
  });

  /// Lista usuários do tenant por role como ClientDisplay (ex.: clientes do salão).
  Future<List<ClientDisplay>> getUsersByTenantAndRole(
    String tenantId,
    String role,
  );

  /// Lista clientes do tenant por role (retorna ClientDisplay para UI).
  Future<List<ClientDisplay>> getClientDisplaysByTenantAndRole(
    String tenantId,
    String role,
  );

  Future<void> updateUser(String uid, Map<String, dynamic> data);
}