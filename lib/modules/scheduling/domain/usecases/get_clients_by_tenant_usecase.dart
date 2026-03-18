import '../../../users/domain/repositories/user_repository.dart';
import 'get_clients_by_professional_usecase.dart';

/// Lista clientes do salão (usuários com tenantId e role == 'client').
class GetClientsByTenantUseCase {
  final UserRepository repository;

  GetClientsByTenantUseCase(this.repository);

  Future<List<ClientDisplay>> call(String tenantId) async {
    if (tenantId.isEmpty) return [];
    final list = await repository.getClientDisplaysByTenantAndRole(
      tenantId,
      'client',
    );
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }
}
