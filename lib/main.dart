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
import 'package:bellory/injection/injection.dart';
import 'firebase_options.dart';

/// Chave do site reCAPTCHA v3 para App Check (Web).
/// Obtenha em: Firebase Console > App Check > registrar app Web > reCAPTCHA v3.
/// Ou em https://www.google.com/recaptcha/admin/create (tipo reCAPTCHA v3).
const String _kRecaptchaSiteKey = '';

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

  // App Check (registro definitivo): Android = Play Integrity, iOS = App Attest, Web = reCAPTCHA v3
  await FirebaseAppCheck.instance.activate(
    androidProvider: kDebugMode
        ? AndroidProvider.debug
        : AndroidProvider.playIntegrity,
    appleProvider: kDebugMode ? AppleProvider.debug : AppleProvider.appAttest,
    webProvider: ReCaptchaV3Provider(_kRecaptchaSiteKey),
  );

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

  final router = createAppRouter();
  _setupFcmNotificationTapHandler(router);
  runApp(BelloryApp(router: router));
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
