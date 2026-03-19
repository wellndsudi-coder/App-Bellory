/// Opcional: dispara notificações via servidor relay (sem Cloud Functions). Push principal = FCM (Cloud Functions).
abstract class SchedulingNotificationRelay {
  Future<void> notify(String eventKey, String appointmentId);
}

class NoOpSchedulingNotificationRelay implements SchedulingNotificationRelay {
  @override
  Future<void> notify(String eventKey, String appointmentId) async {}
}
