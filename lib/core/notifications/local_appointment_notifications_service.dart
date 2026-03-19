import 'dart:async';

import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/modules/scheduling/domain/entities/appointment.dart';
import 'package:bellory/modules/scheduling/domain/usecases/get_upcoming_appointments_for_notifications_usecase.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class LocalAppointmentNotificationsService {
  static const _prefsLastOpenAtKey = 'local_notif_last_open_at_v1';
  static const _prefsScheduledAppointmentIdsKey =
      'local_notif_scheduled_appointment_ids_v2';

  final SharedPreferences _prefs;
  final GetUpcomingAppointmentsForNotificationsUseCase _getUpcoming;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  LocalAppointmentNotificationsService({
    required SharedPreferences prefs,
    required GetUpcomingAppointmentsForNotificationsUseCase getUpcoming,
  })  : _prefs = prefs,
        _getUpcoming = getUpcoming;

  Future<void> ensureInitialized() async {
    if (_initialized) return;
    if (kIsWeb) return;

    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings();
    const init = InitializationSettings(android: androidInit, iOS: darwinInit);

    await _plugin.initialize(
      settings: init,
      onDidReceiveNotificationResponse: (NotificationResponse _) {},
    );

    // Garante que o channel existe (necessário para push FCM visível no Android).
    // O channelId deve bater com o channelId usado nas mensagens enviadas via FCM.
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(
          const AndroidNotificationChannel(
            'appointments_local',
            'Agendamentos',
            description: 'Lembretes de agendamentos',
            importance: Importance.max,
          ),
        );

    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    _initialized = true;
  }

  /// Mostra notificação imediata (principalmente para FCM recebido em foreground).
  Future<void> showImmediate({
    required String title,
    required String body,
    String? payload,
  }) async {
    if (kIsWeb) return;
    await ensureInitialized();

    final id = DateTime.now().millisecondsSinceEpoch.hashCode & 0x7fffffff;

    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'appointments_local',
          'Agendamentos',
          channelDescription: 'Lembretes de agendamentos',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: payload,
    );
  }

  /// Lembretes locais: 24 h antes e 15 min antes (só [AppointmentStatus.approved]).
  Future<void> scheduleUpcomingAppointments({
    required TenantSession session,
    required Duration horizon,
  }) async {
    if (kIsWeb) return;
    await ensureInitialized();

    final now = DateTime.now();
    final end = now.add(horizon);

    final upcoming = await _getUpcoming(
      session: session,
      start: now,
      end: end,
    );

    final approved =
        upcoming.where((a) => a.status == AppointmentStatus.approved).toList();

    final scheduledIds = _prefs.getStringList(_prefsScheduledAppointmentIdsKey) ??
        const <String>[];
    final scheduledSet = scheduledIds.toSet();

    const profiles = <_LocalReminderProfile>[
      _LocalReminderProfile(
        suffix: '24h',
        offset: Duration(hours: 24),
        title: 'Lembrete',
        bodyPrefix: 'Seu atendimento é amanhã às ',
      ),
      _LocalReminderProfile(
        suffix: '15m',
        offset: Duration(minutes: 15),
        title: 'Agendamento',
        bodyPrefix: '',
      ),
    ];

    for (final a in approved) {
      for (final p in profiles) {
        final key = '${a.id}|${p.suffix}';
        if (scheduledSet.contains(key)) continue;

        final notifyAt = a.scheduledStart.subtract(p.offset);
        if (!notifyAt.isAfter(now)) continue;

        final id = _notificationIdFor(a.id, p.suffix);

        final body = p.suffix == '15m'
            ? 'Daqui a ${_formatTimeDiff(notifyAt, a.scheduledStart)} — ${_formatTimeOfDay(a.scheduledStart)}'
            : '${p.bodyPrefix}${_formatTimeOfDay(a.scheduledStart)}';

        await _plugin.zonedSchedule(
          id: id,
          scheduledDate: tz.TZDateTime.from(notifyAt, tz.local),
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              'appointments_local',
              'Agendamentos',
              channelDescription: 'Lembretes de agendamentos',
              importance: Importance.max,
              priority: Priority.high,
              playSound: true,
            ),
            iOS: const DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          title: p.title,
          body: body,
          payload: a.id,
        );

        scheduledSet.add(key);
      }
    }

    await _prefs.setStringList(
      _prefsScheduledAppointmentIdsKey,
      scheduledSet.toList(),
    );
  }

  Future<void> showNewAppointmentsPopup({
    required TenantSession session,
    required GlobalKey<NavigatorState> navigatorKey,
    required Duration horizon,
  }) async {
    if (kIsWeb) return;
    if (session.tenantId == null) return;

    final now = DateTime.now();
    final end = now.add(horizon);

    final lastOpenAt = _readLastOpenAt(now: now);
    final allUpcoming = await _getUpcoming(
      session: session,
      start: now,
      end: end,
    );

    final newAppointments = allUpcoming
        .where((a) => a.createdAt.isAfter(lastOpenAt))
        .toList(growable: false);

    if (newAppointments.isEmpty) {
      _prefs.setInt(_prefsLastOpenAtKey, now.millisecondsSinceEpoch);
      return;
    }

    newAppointments.sort((a, b) => a.scheduledStart.compareTo(b.scheduledStart));

    final times = newAppointments
        .map((a) => _formatTimeOfDay(a.scheduledStart))
        .toList(growable: false);

    final shownTimes = times.take(5).join(', ');
    final count = newAppointments.length;

    final ctx = navigatorKey.currentContext;
    if (ctx == null) return;

    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 50), () {
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
            content: Text(
              'Novos agendamentos ($count): $shownTimes',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        );
      }),
    );

    _prefs.setInt(_prefsLastOpenAtKey, now.millisecondsSinceEpoch);
  }

  DateTime _readLastOpenAt({required DateTime now}) {
    final millis = _prefs.getInt(_prefsLastOpenAtKey);
    if (millis == null) {
      return now.subtract(const Duration(days: 1));
    }
    return DateTime.fromMillisecondsSinceEpoch(millis);
  }

  int _notificationIdFor(String appointmentId, String suffix) {
    return ('$appointmentId|$suffix').hashCode & 0x7fffffff;
  }

  String _formatTimeOfDay(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _formatTimeDiff(DateTime notifyAt, DateTime start) {
    final diff = start.difference(notifyAt);
    final minutes = diff.inMinutes;
    if (minutes <= 0) return 'agora';
    if (minutes < 60) return '$minutes min';
    final hours = minutes ~/ 60;
    return '$hours h';
  }
}

class _LocalReminderProfile {
  const _LocalReminderProfile({
    required this.suffix,
    required this.offset,
    required this.title,
    required this.bodyPrefix,
  });

  final String suffix;
  final Duration offset;
  final String title;
  final String bodyPrefix;
}
