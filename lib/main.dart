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
import 'firebase_options.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

void _setupFcmForegroundHandler() {
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    if (message.notification != null) {
      debugPrint('FCM: ${message.notification?.title} - ${message.notification?.body}');
    }
  });
}

bool _isRescheduleNotification(RemoteMessage message) {
  return message.data['type'] == 'reschedule_requested';
}

void _setupFcmNotificationTapHandler(GoRouter router) {
  FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
    if (_isRescheduleNotification(message)) {
      router.go('/client', extra: 2);
    }
  });

  FirebaseMessaging.instance.getInitialMessage().then((RemoteMessage? message) {
    if (message != null && _isRescheduleNotification(message)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        router.go('/client', extra: 2);
      });
    }
  }).catchError((Object _) {
    // Evita exceção não tratada na inicialização (ex.: FCM indisponível)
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

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
  _setupFcmForegroundHandler();

  await initializeDateFormatting('pt_BR');

  await setupInjection();

  await getIt<PlatformBrandingService>().load();

  final navigatorKey = GlobalKey<NavigatorState>();
  final router = createAppRouter(navigatorKey: navigatorKey);
  _setupFcmNotificationTapHandler(router);
  runApp(BelloryApp(router: router));

  // Verificação automática de atualização (após primeira frame).
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = navigatorKey.currentContext;
    if (context != null) {
      checkForUpdate(context);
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
