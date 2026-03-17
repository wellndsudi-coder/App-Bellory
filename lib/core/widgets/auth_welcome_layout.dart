import 'package:flutter/material.dart';
import 'package:bellory/core/platform_branding/platform_branding_service.dart';
import 'package:bellory/injection/injection.dart';

/// Paleta Bellory para telas de auth (login, registro, criar salão): rose gold, lavanda, fundo suave.
class AuthWelcomeColors {
  AuthWelcomeColors._();

  static const Color primary = Color(0xFFB76E79);
  static const Color primaryDark = Color(0xFF9A5A64);
  static const Color lavender = Color(0xFF9B8BB5);
  static const Color lavenderLight = Color(0xFFE6E0F0);
  static const Color textPrimary = Color(0xFF1F2937);
  static const Color textMuted = Color(0xFF6B7280);
  static const Color border = Color(0xFFE8E0ED);
  static const Color cardFill = Color(0xFFFFFFFF);
  static const Color background = Color(0xFFFAF8FC);
  static const Color backgroundGradientStart = Color(0xFFF5F2F8);
  static const Color backgroundGradientEnd = Color(0xFFFFFFFF);

  static const BoxDecoration backgroundDecoration = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [backgroundGradientStart, backgroundGradientEnd],
    ),
  );

  /// Cor do texto digitado e do hint nos campos (contraste garantido em qualquer dispositivo).
  static const Color inputTextColor = Color(0xFF1F2937);
  static const Color hintTextColor = Color(0xFF6B7280);

  /// Tema apenas Bellory para telas de auth/onboarding. Ignora o tema global (laranja).
  static ThemeData authTheme(BuildContext context) {
    final base = Theme.of(context);
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: primary,
        onPrimary: Colors.white,
        surface: cardFill,
        surfaceContainerLowest: background,
        surfaceContainerHighest: cardFill,
        outline: border,
        outlineVariant: border,
        onSurface: textPrimary,
        onSurfaceVariant: textMuted,
      ),
      scaffoldBackgroundColor: background,
      textTheme: base.textTheme.copyWith(
        bodyLarge: base.textTheme.bodyLarge?.copyWith(color: inputTextColor),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(color: inputTextColor),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.all(primary),
          foregroundColor: WidgetStateProperty.all(Colors.white),
          overlayColor: WidgetStateProperty.all(
            primaryDark.withValues(alpha: 0.2),
          ),
          elevation: WidgetStateProperty.all(0),
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (_) => primary,
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        focusColor: primary,
        hintStyle: const TextStyle(color: hintTextColor, fontSize: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
      ),
    );
  }
}

/// Layout padrão para telas de auth com logo e footer.
/// Usa ícone/logo e cor do tema configurados pelo Master (platform branding).
class AuthWelcomeLayout extends StatelessWidget {
  final bool showLogo;
  final bool showFooter;
  final Widget child;

  const AuthWelcomeLayout({
    super.key,
    this.showLogo = true,
    this.showFooter = true,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final branding = getIt<PlatformBrandingService>();
    final primary = Theme.of(context).colorScheme.primary;

    return ListenableBuilder(
      listenable: branding,
      builder: (context, _) {
        final logoUrl = branding.logoUrl;

        return Scaffold(
          body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AuthWelcomeColors.backgroundGradientStart,
                  AuthWelcomeColors.backgroundGradientEnd,
                ],
              ),
            ),
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (showLogo) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 20,
                            ),
                            decoration: BoxDecoration(
                              color: AuthWelcomeColors.cardFill,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AuthWelcomeColors.border,
                              ),
                            ),
                            child: Center(
                              child: logoUrl.isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(14),
                                      child: Image.network(
                                        logoUrl,
                                        height: 88,
                                        fit: BoxFit.contain,
                                        errorBuilder: (_, __, ___) =>
                                            _buildDefaultLogo(primary),
                                      ),
                                    )
                                  : _buildDefaultLogo(primary),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Agendamento inteligente',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AuthWelcomeColors.primary,
                            ),
                          ),
                          const SizedBox(height: 48),
                        ],
                        child,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  static Widget _buildDefaultLogo(Color primary) {
    return Image.asset(
      'assets/images/logo_bellory.png',
      height: 88,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => Icon(Icons.pets, size: 64, color: primary),
    );
  }
}

/// Botão primário para auth (usa cor do tema configurada pelo Master).
class AuthWelcomePrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final bool showArrow;

  const AuthWelcomePrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.isLoading = false,
    this.showArrow = true,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: isLoading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AuthWelcomeColors.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: isLoading
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(label),
                  if (showArrow) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward, size: 18),
                  ],
                ],
              ),
      ),
    );
  }
}

