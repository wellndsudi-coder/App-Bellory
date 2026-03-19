import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:bellory/core/constants/app_constants.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/modules/scheduling/domain/services/scheduling_notification_relay.dart';

/// POST para relay (Render/Railway/…) com ID token Firebase.
class SchedulingNotificationRelayHttp implements SchedulingNotificationRelay {
  SchedulingNotificationRelayHttp({
    required TenantSession session,
    Dio? dio,
  })  : _session = session,
        _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 12),
            ));

  final TenantSession _session;
  final Dio _dio;

  String get _base =>
      AppConstants.notificationRelayBaseUrl.trim().replaceAll(RegExp(r'/$'), '');

  @override
  Future<void> notify(String eventKey, String appointmentId) async {
    if (_base.isEmpty) return;
    final tenantId = _session.tenantId;
    if (tenantId == null || tenantId.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) return;

    try {
      await _dio.post<Map<String, dynamic>>(
        '$_base/v1/notify',
        data: <String, dynamic>{
          'tenantId': tenantId,
          'appointmentId': appointmentId,
          'event': eventKey,
        },
        options: Options(
          headers: <String, dynamic>{
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          validateStatus: (s) => s != null && s < 500,
        ),
      );
    } catch (_) {
      // Falha silenciosa: agendamento já foi salvo
    }
  }
}
