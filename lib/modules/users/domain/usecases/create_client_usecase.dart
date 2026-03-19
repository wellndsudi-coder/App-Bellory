import 'package:bellory/modules/scheduling/domain/usecases/get_clients_by_professional_usecase.dart'
    show ClientDisplay;

import '../repositories/user_repository.dart';

/// Cria um cliente no tenant atual (documento em `users`).
class CreateClientUseCase {
  final UserRepository repository;

  CreateClientUseCase(this.repository);

  Future<ClientDisplay> call({
    required String tenantId,
    required String name,
    required String phone,
    required String createdByType,
    required String createdByName,
  }) async {
    return repository.createClient(
      tenantId: tenantId,
      name: name,
      phone: phone,
      createdByType: createdByType,
      createdByName: createdByName,
    );
  }
}

