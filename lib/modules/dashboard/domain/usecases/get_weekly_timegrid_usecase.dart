import 'package:bellory/core/utils/appointment_status_label.dart';
import 'package:bellory/modules/scheduling/domain/entities/appointment.dart';
import 'package:bellory/modules/scheduling/domain/repositories/scheduling_repository.dart';
import 'package:bellory/modules/users/domain/repositories/user_repository.dart';
import 'package:bellory/modules/services/domain/repositories/service_repository.dart';

class TimeGridBlock {
  final String appointmentId;
  final int weekday;
  final int startMinutes;
  final int durationMinutes;

  final AppointmentStatus status;
  final String statusLabel;

  final String clientLabel;
  final String serviceLabel;
  final String? notes;

  final double topFactor;
  final double heightFactor;

  TimeGridBlock({
    required this.appointmentId,
    required this.weekday,
    required this.startMinutes,
    required this.durationMinutes,
    required this.status,
    required this.statusLabel,
    required this.clientLabel,
    required this.serviceLabel,
    this.notes,
    required this.topFactor,
    required this.heightFactor,
  });
}

/// Resolve nome do cliente: guest:Nome usa o nome; senão busca no mapa.
String _clientDisplayName(String clientId, Map<String, String> clientNames) {
  if (clientId.startsWith('guest:') && clientId.length > 6) {
    return clientId.substring(6);
  }
  return clientNames[clientId] ?? 'Cliente';
}

/// Nunca retorna o UID; prioriza name → displayName → email (prefixo) → 'Cliente'.
String _resolveClientName(String? name, String? displayName, String? email, String id) {
  if (name != null && name.trim().isNotEmpty) return name.trim();
  if (displayName != null && displayName.trim().isNotEmpty) return displayName.trim();
  if (email != null && email.isNotEmpty) return email.contains('@') ? email.split('@').first : email;
  return 'Cliente';
}

class GetWeeklyTimeGridUseCase {
  final SchedulingRepository repository;
  final UserRepository? userRepository;
  final ServiceRepository? serviceRepository;

  GetWeeklyTimeGridUseCase(
    this.repository, {
    UserRepository? userRepository,
    ServiceRepository? serviceRepository,
  })  : userRepository = userRepository,
        serviceRepository = serviceRepository;

  Future<List<TimeGridBlock>> call({
    required String professionalId,
    required DateTime referenceDate,
    String? tenantId,
  }) async {
    final startOfWeek =
        referenceDate.subtract(Duration(days: referenceDate.weekday - 1));
    final endOfWeek = startOfWeek.add(const Duration(days: 7));

    // Mesma query em web e APK (APK funciona; web deve usar o mesmo caminho).
    final appointments = await repository.getByProfessionalAndPeriod(
      professionalId: professionalId,
      start: startOfWeek,
      end: endOfWeek,
    );

    Map<String, String> clientNames = {};
    Map<String, String> serviceNames = {};
    if (tenantId != null && tenantId.isNotEmpty) {
      if (userRepository != null) {
        final clientIds = appointments.map((a) => a.clientId).toSet().toList();
        if (clientIds.isNotEmpty) {
          try {
            final users = await userRepository!.getUsersByIds(clientIds);
            for (var i = 0; i < clientIds.length; i++) {
              final id = clientIds[i];
              if (i < users.length) {
                final u = users[i];
                final name = u['name'] as String?;
                final displayName = u['displayName'] as String?;
                final email = u['email'] as String?;
                clientNames[id] = _resolveClientName(name, displayName, email, id);
              }
              clientNames.putIfAbsent(id, () => 'Cliente');
            }
          } catch (_) {
            for (final id in clientIds) {
              clientNames[id] = 'Cliente';
            }
          }
        }
      }
      if (serviceRepository != null) {
        final services = await serviceRepository!.getAll(tenantId);
        for (final s in services) {
          serviceNames[s.id] = s.name.value;
        }
      }
    }

    const gridStart = 7 * 60;
    const gridEnd = 20 * 60;
    const totalMinutes = gridEnd - gridStart;
    final List<TimeGridBlock> blocks = [];

    final activeAppointments = appointments
        .where((a) => a.status != AppointmentStatus.cancelled)
        .toList();

    for (final appointment in activeAppointments) {
      // Para reagendamento solicitado: exibe no horário proposto
      final useProposed = appointment.status == AppointmentStatus.rescheduleRequested &&
          appointment.proposedStart != null &&
          appointment.proposedEnd != null;
      final effectiveStart = useProposed ? appointment.proposedStart! : appointment.scheduledStart;
      final effectiveDuration = useProposed
          ? appointment.proposedEnd!.difference(appointment.proposedStart!).inMinutes
          : appointment.finalDuration;
      final weekday = effectiveStart.weekday;
      final startMinutes = effectiveStart.hour * 60 + effectiveStart.minute;
      final topFactor =
          ((startMinutes - gridStart) / totalMinutes).clamp(0.0, 1.0);
      final heightFactor =
          (effectiveDuration / totalMinutes).clamp(0.0, 1.0);

      blocks.add(
        TimeGridBlock(
          appointmentId: appointment.id,
          weekday: weekday,
          startMinutes: startMinutes,
          durationMinutes: effectiveDuration,
          status: appointment.status,
          statusLabel: getAppointmentStatusLabel(appointment),
          clientLabel: _clientDisplayName(appointment.clientId, clientNames),
          serviceLabel: serviceNames[appointment.serviceId] ?? 'Serviço',
          notes: appointment.notes,
          topFactor: topFactor,
          heightFactor: heightFactor,
        ),
      );
    }

    return blocks;
  }

  /// Converte appointments em blocks. Usado por call() e stream().
  Future<List<TimeGridBlock>> _toBlocks(
    List<Appointment> appointments,
    String? tenantId,
  ) async {
    Map<String, String> clientNames = {};
    Map<String, String> serviceNames = {};
    if (tenantId != null && tenantId.isNotEmpty) {
      if (userRepository != null) {
        final clientIds = appointments.map((a) => a.clientId).toSet().toList();
        if (clientIds.isNotEmpty) {
          try {
            final users = await userRepository!.getUsersByIds(clientIds);
            for (var i = 0; i < clientIds.length; i++) {
              final id = clientIds[i];
              if (i < users.length) {
                final u = users[i];
                final name = u['name'] as String?;
                final displayName = u['displayName'] as String?;
                final email = u['email'] as String?;
                clientNames[id] = _resolveClientName(name, displayName, email, id);
              }
              clientNames.putIfAbsent(id, () => 'Cliente');
            }
          } catch (_) {
            for (final id in clientIds) {
              clientNames[id] = 'Cliente';
            }
          }
        }
      }
      if (serviceRepository != null) {
        final services = await serviceRepository!.getAll(tenantId);
        for (final s in services) {
          serviceNames[s.id] = s.name.value;
        }
      }
    }

    const gridStart = 7 * 60;
    const gridEnd = 20 * 60;
    const totalMinutes = gridEnd - gridStart;
    final List<TimeGridBlock> blocks = [];
    final active = appointments
        .where((a) => a.status != AppointmentStatus.cancelled)
        .toList();

    for (final appointment in active) {
      final useProposed = appointment.status == AppointmentStatus.rescheduleRequested &&
          appointment.proposedStart != null &&
          appointment.proposedEnd != null;
      final effectiveStart = useProposed ? appointment.proposedStart! : appointment.scheduledStart;
      final effectiveDuration = useProposed
          ? appointment.proposedEnd!.difference(appointment.proposedStart!).inMinutes
          : appointment.finalDuration;
      final weekday = effectiveStart.weekday;
      final startMinutes = effectiveStart.hour * 60 + effectiveStart.minute;
      final topFactor = ((startMinutes - gridStart) / totalMinutes).clamp(0.0, 1.0);
      final heightFactor = (effectiveDuration / totalMinutes).clamp(0.0, 1.0);
      blocks.add(
        TimeGridBlock(
          appointmentId: appointment.id,
          weekday: weekday,
          startMinutes: startMinutes,
          durationMinutes: effectiveDuration,
          status: appointment.status,
          statusLabel: getAppointmentStatusLabel(appointment),
          clientLabel: _clientDisplayName(appointment.clientId, clientNames),
          serviceLabel: serviceNames[appointment.serviceId] ?? 'Serviço',
          notes: appointment.notes,
          topFactor: topFactor,
          heightFactor: heightFactor,
        ),
      );
    }
    return blocks;
  }

  /// Stream: primeiro emite fetch do servidor (evita cache vazio/stale na web),
  /// depois continua com stream em tempo real. Na web, snapshots() emite cache
  /// antes do servidor; ignoramos a primeira emissão se tiver menos itens que
  /// o fetch inicial para evitar sobrescrever com cache vazio/desatualizado.
  Stream<List<TimeGridBlock>> stream({
    required String professionalId,
    required DateTime referenceDate,
    String? tenantId,
  }) async* {
    final startOfWeek =
        referenceDate.subtract(Duration(days: referenceDate.weekday - 1));
    final endOfWeek = startOfWeek.add(const Duration(days: 7));

    final initial = await repository.getByProfessionalAndPeriod(
      professionalId: professionalId,
      start: startOfWeek,
      end: endOfWeek,
    );
    final initialBlocks = await _toBlocks(initial, tenantId);
    yield initialBlocks;
    final initialCount = initial.length;

    var isFirstStreamEmission = true;
    await for (final appointments in repository.streamByProfessionalAndPeriod(
      professionalId: professionalId,
      start: startOfWeek,
      end: endOfWeek,
    )) {
      // Na web, a 1ª emissão do stream vem do cache (pode estar vazio).
      // Ignorar se tiver menos itens que o fetch inicial para não sobrescrever.
      if (isFirstStreamEmission) {
        isFirstStreamEmission = false;
        if (appointments.length < initialCount) continue;
      }
      yield await _toBlocks(appointments, tenantId);
    }
  }
}

