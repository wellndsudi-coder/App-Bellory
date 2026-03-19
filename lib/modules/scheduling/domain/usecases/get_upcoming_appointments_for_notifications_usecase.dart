import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/modules/scheduling/domain/entities/appointment.dart';
import 'package:bellory/modules/scheduling/domain/repositories/scheduling_repository.dart';

/// Busca agendamentos (próximos 24h) para serem usados em notificacoes locais.
///
/// Regras:
/// - Em modo `client`: filtra por `clientId == session.uid`.
/// - Em modo `professional`: usa `session.professionalId`.
/// - Filtra `cancelled` e `rejected`.
class GetUpcomingAppointmentsForNotificationsUseCase {
  final SchedulingRepository _schedulingRepository;

  GetUpcomingAppointmentsForNotificationsUseCase(this._schedulingRepository);

  Future<List<Appointment>> call({
    required TenantSession session,
    required DateTime start,
    required DateTime end,
  }) async {
    final activeMode = session.activeMode;

    List<Appointment> appointments = [];

    if (activeMode == 'professional') {
      final professionalId = session.professionalId;
      if (professionalId == null || professionalId.isEmpty) {
        return [];
      }
      appointments = await _schedulingRepository.getByProfessionalAndPeriod(
        professionalId: professionalId,
        start: start,
        end: end,
      );
    } else if (activeMode == 'client') {
      final clientId = session.uid;
      if (clientId == null || clientId.isEmpty) {
        return [];
      }
      appointments = await _schedulingRepository.getByTenantAndPeriod(
        start: start,
        end: end,
      );

      // Filtra localmente porque a consulta por tenant nao filtra por clientId.
      appointments = appointments
          .where((a) => a.clientId == clientId)
          .toList(growable: false);
    } else {
      // Para `admin` por enquanto nao agendamos notificacoes locais.
      return [];
    }

    return appointments.where((a) {
      return a.status != AppointmentStatus.cancelled &&
          a.status != AppointmentStatus.rejected;
    }).toList(growable: false);
  }
}

