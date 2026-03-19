import 'package:go_router/go_router.dart';

/// Roteamento a partir do payload de dados da notificação FCM (agendamentos).
void routeFromFcmData(GoRouter router, Map<String, dynamic> data) {
  String? s(String key) {
    final v = data[key];
    return v == null ? null : v.toString();
  }

  final screen = s('screen');
  final eventType = s('eventType');
  // Preferir navegar para a seção correta do shell.
  if (screen == 'admin') {
    // Para eventos de agendamento, abre a Agenda do Salão.
    // Como payloads podem variar entre versões, consideramos "evento de agendamento"
    // quando o backend manda `appointmentId` e/ou `eventType`.
    final isAppointmentEvent = (eventType != null && eventType.isNotEmpty) ||
        (s('appointmentId') != null && s('appointmentId')!.isNotEmpty);
    // Usa query param para funcionar mesmo se o usuário já estiver em '/admin'.
    router.go('/admin?tab=${isAppointmentEvent ? 'agenda' : 'dashboard'}');
    return;
  }
  if (screen == 'professional') {
    router.go('/professional');
    return;
  }
  if (screen == 'client') {
    // Eventos principais para o cliente: leva direto para "Meus agendamentos".
    router.go('/client', extra: 2);
    return;
  }

  if (eventType == 'appointment_cancelled' ||
      eventType == 'appointment_confirmed' ||
      eventType == 'appointment_rescheduled') {
    router.go('/client', extra: 2);
    return;
  }

  final type = s('type');
  if (type == 'reschedule_requested') {
    router.go('/client', extra: 2);
    return;
  }
  if (type == 'appointment_reminder') {
    if (s('recipientType') == 'professional') {
      router.go('/professional');
    } else {
      router.go('/client', extra: 2);
    }
    return;
  }
  if (type == 'new_appointment') {
    if (s('recipientType') == 'professional') {
      router.go('/professional');
    } else {
      router.go('/client', extra: 2);
    }
  }
}
