import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:bellory/core/theme/app_theme.dart';
import 'package:bellory/core/platform_branding/platform_branding_service.dart';
import 'package:bellory/core/white_label/white_label_service.dart';
import 'package:bellory/core/routes/app_router.dart';
import 'package:bellory/core/update/app_update_check_service.dart';
import 'package:bellory/core/constants/app_check_constants.dart';
import 'package:bellory/core/utils/app_check_web_stub.dart'
    if (dart.library.html) 'package:bellory/core/utils/app_check_web_web.dart'
    as app_check_web;
import 'package:bellory/injection/injection.dart';
import 'package:bellory/debug_agent_log.dart';
import 'package:bellory/core/notifications/local_appointment_notifications_service.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'firebase_options.dart';
import 'package:bellory/core/notification/fcm_navigation.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

void _setupFcmHandlers(GoRouter router) {
  // Foreground: ao receber notificação, navegar se tiver data (screen / eventType).
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    if (message.notification != null) {
      debugPrint(
        'FCM: ${message.notification?.title} - ${message.notification?.body}',
      );
    }
    if (message.data.isNotEmpty) {
      routeFromFcmData(router, Map<String, dynamic>.from(message.data));
    }

    // Também mostramos uma notificação local quando o app está em foreground.
    // Assim o usuário vê mesmo sem depender do sistema renderizar.
    final n = message.notification;
    if (n != null && n.title != null && n.body != null && n.title!.isNotEmpty) {
      try {
        getIt<LocalAppointmentNotificationsService>().showImmediate(
              title: n.title ?? '',
              body: n.body ?? '',
              payload: message.data['appointmentId']?.toString(),
            );
      } catch (_) {}
    }
  });

  // Usuário tocou na notificação (app em background).
  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    if (message.data.isNotEmpty) {
      routeFromFcmData(router, Map<String, dynamic>.from(message.data));
    }
  });

  // App aberto a partir da notificação (estava encerrado).
  FirebaseMessaging.instance.getInitialMessage().then((RemoteMessage? message) {
    if (message != null && message.data.isNotEmpty) {
      routeFromFcmData(router, Map<String, dynamic>.from(message.data));
    }
  });
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // App Check: Android = Play Integrity, iOS = App Attest, Web = reCAPTCHA v3.
  // Web: desativado até App Check estar estável (evita network AuthError no login).
  try {
    final recaptchaKey = AppCheckConstants.recaptchaV3SiteKey;
    String host = '';
    if (kIsWeb) {
      try {
        host = app_check_web.currentWebHost;
      } catch (_) {
        host = '';
      }
    }
    final isLocalhost =
        host == 'localhost' || host.startsWith('127.0.0.1') || host.isEmpty;
    const bool enableAppCheckOnWeb = false; // true quando reCAPTCHA/Console estiver ok
    final webProvider = (recaptchaKey.isEmpty ||
            (kIsWeb && isLocalhost) ||
            (kIsWeb && !enableAppCheckOnWeb))
        ? null
        : ReCaptchaV3Provider(recaptchaKey);
    await FirebaseAppCheck.instance.activate(
      androidProvider: kDebugMode
          ? AndroidProvider.debug
          : AndroidProvider.playIntegrity,
      appleProvider: kDebugMode ? AppleProvider.debug : AppleProvider.appAttest,
      webProvider: webProvider,
    );
    // #region agent log
    if (kIsWeb) {
      try {
        agentDebugLog(
          location: 'main.dart:after_app_check',
          message: 'App Check (web)',
          data: {
            'recaptchaKeyEmpty': recaptchaKey.isEmpty,
            'host': host,
            'isLocalhost': isLocalhost,
            'webProviderActive': webProvider != null,
          },
          hypothesisId: 'H1',
        );
      } catch (_) {}
    }
    // #endregion
  } catch (e, st) {
    debugPrint('App Check init failed (app continues): $e');
    if (kDebugMode) debugPrint('$st');
  }

  // Web: desabilita cache do Firestore (agendas, usuários, etc. sempre vêm do servidor)
  if (kIsWeb) {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: false,
    );
  }

  final navigatorKey = GlobalKey<NavigatorState>();

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  await initializeDateFormatting('pt_BR');

  await setupInjection();

  // Garante que o channel existe mesmo antes do agendamento local.
  try {
    await getIt<LocalAppointmentNotificationsService>().ensureInitialized();
  } catch (_) {}

  await getIt<PlatformBrandingService>().load();

  final router = createAppRouter(navigatorKey: navigatorKey);
  _setupFcmHandlers(router);
  runApp(BelloryApp(router: router));

  // Verificação automática de atualização (após primeira frame).
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    final context = navigatorKey.currentContext;
    if (context != null) {
      checkForUpdate(context);
    }

    // Notificacoes locais: agendar proximos avisos + mostrar popup de novidades.
    try {
      final session = getIt<TenantSession>();
      if (session.tenantId != null && session.isLogged) {
        final localNotif = getIt<LocalAppointmentNotificationsService>();
        const horizon = Duration(hours: 26);

        await localNotif.scheduleUpcomingAppointments(
          session: session,
          horizon: horizon,
        );

        await localNotif.showNewAppointmentsPopup(
          session: session,
          navigatorKey: navigatorKey,
          horizon: horizon,
        );
      }
    } catch (e, st) {
      debugPrint('Local notifications init failed: $e');
      debugPrint('$st');
    }
  });
}

class BelloryApp extends StatelessWidget {
  const BelloryApp({super.key, required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    final whiteLabel = getIt<WhiteLabelService>();
    final platformBranding = getIt<PlatformBrandingService>();

    return ListenableBuilder(
      listenable: Listenable.merge([whiteLabel, platformBranding]),
      builder: (context, _) {
        return MaterialApp.router(
          title: 'Bellory',
          debugShowCheckedModeBanner: false,
          theme: whiteLabel.theme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.system,
          routerConfig: router,
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('pt', 'BR'),
            Locale('en'),
          ],
        );
      },
    );
  }
}
