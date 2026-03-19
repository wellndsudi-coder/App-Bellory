import 'package:flutter/foundation.dart';
import 'package:bellory/core/notifications/local_appointment_notifications_service.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/injection/injection.dart';

/// Reagenda lembretes locais após criar/alterar agendamento (Android/iOS).
Future<void> refreshLocalAppointmentRemindersAfterChange() async {
  if (kIsWeb) return;
  try {
    final session = getIt<TenantSession>();
    if (session.tenantId == null || !session.isLogged) return;
    await getIt<LocalAppointmentNotificationsService>().scheduleUpcomingAppointments(
      session: session,
      horizon: const Duration(hours: 26),
    );
  } catch (_) {}
}
