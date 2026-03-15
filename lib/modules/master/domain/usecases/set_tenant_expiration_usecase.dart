import '../repositories/master_repository.dart';

class SetTenantExpirationUseCase {
  final MasterRepository repository;

  SetTenantExpirationUseCase(this.repository);

  Future<void> call({required String tenantId, required DateTime expirationDate}) =>
      repository.setTenantExpiration(tenantId: tenantId, expirationDate: expirationDate);
}
