import 'package:flutter/material.dart';
import 'package:bellory/core/platform_branding/platform_branding_service.dart';
import 'package:bellory/core/widgets/auth_welcome_layout.dart';
import 'package:bellory/injection/injection.dart';
import 'package:bellory/modules/auth/domain/entities/onboarding_data.dart';
import 'package:bellory/modules/onboarding/presentation/pages/create_salon_page.dart';
import 'package:bellory/modules/onboarding/presentation/pages/join_salon_page.dart';

class OnboardingPage extends StatelessWidget {
  final OnboardingData data;

  const OnboardingPage({
    super.key,
    required this.data,
  });

  @override
  Widget build(BuildContext context) {
    final branding = getIt<PlatformBrandingService>();
    return ListenableBuilder(
      listenable: branding,
      builder: (context, _) {
        final logoUrl = branding.logoUrl;
        final primary = AuthWelcomeColors.primary;
        return Theme(
          data: AuthWelcomeColors.authTheme(context),
          child: Scaffold(
            body: Container(
              decoration: AuthWelcomeColors.backgroundDecoration,
              child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 448),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 32),

                      Center(
                        child: logoUrl.isNotEmpty
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.network(
                                  logoUrl,
                                  width: 64,
                                  height: 64,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => _defaultIcon(primary),
                                ),
                              )
                            : _defaultIcon(primary),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Bem-vindo!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: AuthWelcomeColors.textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Como você gostaria de começar?',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: AuthWelcomeColors.textMuted,
                        ),
                      ),

                      const SizedBox(height: 40),

                      _OptionCard(
                        icon: Icons.store,
                        title: 'Criar salão',
                        subtitle: 'Cadastre seu estabelecimento e comece a agendar',
                        onTap: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => CreateSalonPage(data: data),
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 12),

                      _OptionCard(
                        icon: Icons.login,
                        title: 'Entrar em um salão',
                        subtitle:
                            'Use um código de convite para entrar como profissional',
                        useAccent: false,
                        onTap: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => JoinSalonPage(data: data),
                            ),
                          );
                        },
                      ),

                      const SizedBox(height: 32),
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

  static Widget _defaultIcon(Color primary) {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: AuthWelcomeColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AuthWelcomeColors.border),
      ),
      child: Icon(Icons.pets, size: 32, color: primary),
    );
  }
}

class _OptionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool useAccent;

  const _OptionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.useAccent = true,
  });

  @override
  Widget build(BuildContext context) {
    final iconBg = useAccent
        ? AuthWelcomeColors.primary.withValues(alpha: 0.12)
        : AuthWelcomeColors.cardFill;
    final iconFg = useAccent
        ? AuthWelcomeColors.primary
        : AuthWelcomeColors.textPrimary;

    return Material(
      color: AuthWelcomeColors.cardFill,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AuthWelcomeColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 24, color: iconFg),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AuthWelcomeColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: AuthWelcomeColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

