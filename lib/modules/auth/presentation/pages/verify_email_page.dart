import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:bellory/core/widgets/auth_welcome_layout.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/white_label/white_label_service.dart';
import 'package:bellory/injection/injection.dart';
import 'package:bellory/modules/auth/domain/entities/onboarding_data.dart';
import 'package:bellory/modules/auth/domain/repositories/auth_repository.dart';

/// Payload para a rota /verify-email após o registro.
class VerifyEmailPayload {
  final String email;
  final OnboardingData? onboardingData;
  final bool isProfessional;

  const VerifyEmailPayload({
    required this.email,
    this.onboardingData,
    this.isProfessional = false,
  });
}

class VerifyEmailPage extends StatefulWidget {
  const VerifyEmailPage({super.key, this.payload});

  final VerifyEmailPayload? payload;

  @override
  State<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends State<VerifyEmailPage> {
  final _authRepository = getIt<AuthRepository>();
  bool _isResending = false;
  bool _isChecking = false;
  String? _resendMessage;

  String get _email => widget.payload?.email ?? '';

  Future<void> _resendEmail() async {
    setState(() {
      _isResending = true;
      _resendMessage = null;
    });
    try {
      await _authRepository.sendEmailVerification();
      if (!mounted) return;
      setState(() {
        _resendMessage = 'E-mail reenviado. Verifique sua caixa de entrada.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _resendMessage = 'Erro ao reenviar. Tente novamente.';
      });
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _continue() async {
    setState(() => _isChecking = true);
    try {
      final verified = await _authRepository.isEmailVerified();
      if (!mounted) return;
      if (verified) {
        final payload = widget.payload;
        if (payload?.isProfessional == true) {
          await getIt<WhiteLabelService>().load(getIt<TenantSession>().tenantId ?? '');
          if (!mounted) return;
          context.go('/professional');
        } else if (payload?.onboardingData != null) {
          context.go('/onboarding', extra: payload!.onboardingData);
        } else {
          context.go('/');
        }
      } else {
        setState(() {
          _resendMessage = 'E-mail ainda não verificado. Confira sua caixa de entrada e spam.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _resendMessage = 'Erro ao verificar. Tente novamente.');
      }
    } finally {
      if (mounted) setState(() => _isChecking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthWelcomeLayout(
      showLogo: true,
      showFooter: true,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 24),
            Icon(
              Icons.mark_email_unread_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 24),
            Text(
              'Confirme seu e-mail',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              'Enviamos um link de confirmação para\n$_email',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Clique no link no e-mail para ativar sua conta. Se não encontrar, verifique a pasta de spam.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            if (_resendMessage != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _resendMessage!.startsWith('Erro')
                      ? Theme.of(context).colorScheme.errorContainer
                      : Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _resendMessage!,
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: _isChecking ? null : _continue,
              icon: _isChecking
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_circle_outline),
              label: Text(_isChecking ? 'Verificando...' : 'Já verifiquei, continuar'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _isResending ? null : _resendEmail,
              icon: _isResending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(_isResending ? 'Enviando...' : 'Reenviar e-mail'),
            ),
            const SizedBox(height: 24),
            TextButton(
              onPressed: () async {
                await _authRepository.signOut();
                if (!mounted) return;
                context.go('/');
              },
              child: const Text('Voltar ao login'),
            ),
          ],
        ),
      ),
    );
  }
}
