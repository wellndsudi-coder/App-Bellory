import '../../../scheduling/domain/usecases/get_clients_by_professional_usecase.dart' show ClientDisplay;
import '../repositories/user_repository.dart';

/// Lista clientes do salão (users com tenantId e role == 'client').
class GetClientsByTenantUseCase {
  final UserRepository repository;

  GetClientsByTenantUseCase(this.repository);

  Future<List<ClientDisplay>> call(String tenantId) async {
    if (tenantId.isEmpty) return [];
    final list = await repository.getUsersByTenantAndRole(tenantId, 'client');
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }
}
