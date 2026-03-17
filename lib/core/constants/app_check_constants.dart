/// Constantes para Firebase App Check (Web = reCAPTCHA v3).
///
/// Configuração definitiva:
/// 1. Obtenha a chave do site em Firebase Console > App Check > Web > reCAPTCHA v3
///    ou crie em https://www.google.com/recaptcha/admin/create (tipo reCAPTCHA v3).
/// 2. No Firebase Console, registre o app Web no App Check e informe a **chave secreta**
///    (a contraparte da chave do site que você usa aqui).
/// 3. Defina [recaptchaV3SiteKey] abaixo ou passe em build:
///    flutter build web --dart-define=BELLORY_RECAPTCHA_SITE_KEY=sua_chave
///
/// Ver docs/APP_CHECK_WEB.md para o passo a passo completo.
class AppCheckConstants {
  AppCheckConstants._();

  /// Chave pública do site reCAPTCHA v3 (pode ser commitada; a secreta fica no Firebase Console).
  /// Sobrescrita por: --dart-define=BELLORY_RECAPTCHA_SITE_KEY=xxx
  static const String _defaultRecaptchaSiteKey =
      '6LeK2YwsAAAAALSbtgcMtyGoYZssaiEenqWVI72y';

  static String get recaptchaV3SiteKey =>
      String.fromEnvironment(
        'BELLORY_RECAPTCHA_SITE_KEY',
        defaultValue: _defaultRecaptchaSiteKey,
      ).trim();

  static bool get hasRecaptchaSiteKey => recaptchaV3SiteKey.isNotEmpty;
}
