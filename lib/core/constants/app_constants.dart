class AppConstants {
  static const String appName = 'Bellory';

  /// URL da política de privacidade (obrigatória para Play Store).
  /// Use a URL onde você publicou a página (ex.: Firebase Hosting, GitHub Pages, seu domínio).
  /// Uma página modelo está em web/privacy.html — faça deploy e coloque a URL aqui.
  static const String privacyPolicyUrl =
      'https://bellory-a9b94.web.app/privacy';

  // Roles (admin unificado em owner)
  static const String roleOwner = 'owner';
  static const String roleProfessional = 'professional';
  static const String roleClient = 'client';

  /// URL do relay de notificações (ex.: https://bellory-relay.onrender.com).
  /// Vazio = não chama relay (use Cloud Functions ou nada).
  static const String notificationRelayBaseUrl = '';
}