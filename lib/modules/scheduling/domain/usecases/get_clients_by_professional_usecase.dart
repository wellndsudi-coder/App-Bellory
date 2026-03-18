import '../repositories/scheduling_repository.dart';
import '../../../users/domain/repositories/user_repository.dart';

/// Nome para exibição: prioriza o nome cadastrado pelo cliente no perfil (Firestore).
/// Nunca retorna o UID bruto; se não houver nome/email, exibe "Cliente".
String _resolveClientDisplayName(Map<String, dynamic>? u, String id) {
  if (u == null) {
    return id.contains('@') ? id.split('@').first : 'Cliente';
  }
  final name = u['name'] as String?;
  if (name != null && name.trim().isNotEmpty) return name.trim();
  final displayName = u['displayName'] as String?;
  if (displayName != null && displayName.trim().isNotEmpty) return displayName.trim();
  final email = u['email'] as String?;
  if (email != null && email.isNotEmpty) return email.split('@').first;
  return 'Cliente';
}

/// Cliente com dados para exibição (do profissional).
class ClientDisplay {
  final String id;
  final String name;

  const ClientDisplay({required this.id, required this.name});
}

/// Lista clientes únicos que já tiveram agendamentos com o profissional.
class GetClientsByProfessionalUseCase {
  final SchedulingRepository schedulingRepository;
  final UserRepository userRepository;

  GetClientsByProfessionalUseCase({
    required this.schedulingRepository,
    required this.userRepository,
  });

  Future<List<ClientDisplay>> call(String professionalId) async {
    final end = DateTime.now();
    final start = end.subtract(const Duration(days: 365 * 2));

    final appointments = await schedulingRepository.getByProfessionalAndPeriod(
      professionalId: professionalId,
      start: start,
      end: end,
    );

    final clientIds = appointments.map((a) => a.clientId).toSet().toList();
    if (clientIds.isEmpty) return [];

    final result = <ClientDisplay>[];
    final nonGuestIds = clientIds.where((id) => !id.startsWith('guest:')).toList();
    for (final id in clientIds) {
      if (id.startsWith('guest:') && id.length > 6) {
        result.add(ClientDisplay(id: id, name: id.substring(6)));
      }
    }
    if (nonGuestIds.isEmpty) {
      result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return result;
    }

    final users = await userRepository.getUsersByIds(nonGuestIds);
    for (var i = 0; i < nonGuestIds.length; i++) {
      final id = nonGuestIds[i];
      final u = i < users.length ? users[i] : null;
      final name = _resolveClientDisplayName(u, id);
      result.add(ClientDisplay(id: id, name: name));
    }

    result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }
}
