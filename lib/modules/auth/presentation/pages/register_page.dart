import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:bellory/core/widgets/auth_welcome_layout.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/injection/injection.dart';
import 'package:bellory/modules/auth/domain/usecases/register_user_usecase.dart';
import 'package:bellory/modules/auth/presentation/pages/verify_email_page.dart';

class RegisterPage extends StatefulWidget {
  const RegisterPage({super.key});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  final _registerUseCase = getIt<RegisterUserUseCase>();
  final _session = getIt<TenantSession>();

  bool _showPassword = false;
  bool _showConfirmPassword = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// Apenas dígitos do telefone (para validação e envio).
  String _getPhoneDigits() {
    return _phoneController.text.replaceAll(RegExp(r'\D'), '');
  }

  String? _validate() {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final phoneDigits = _getPhoneDigits();
    final password = _passwordController.text;
    final confirm = _confirmPasswordController.text;

    if (name.isEmpty) return 'Informe seu nome.';
    if (email.isEmpty) return 'Informe seu email.';
    if (!email.contains('@')) return 'Email inválido.';
    if (phoneDigits.isEmpty) return 'Informe seu telefone.';
    if (phoneDigits.length < 10 || phoneDigits.length > 11) {
      return 'Telefone inválido. Use (XX) XXXX-XXXX ou (XX) 9XXXX-XXXX.';
    }
    if (password.isEmpty) return 'Informe a senha.';
    if (password.length < 6) return 'Senha deve ter no mínimo 6 caracteres.';
    if (password != confirm) return 'As senhas não coincidem.';

    return null;
  }

  Future<void> _submit() async {
    final error = _validate();
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final result = await _registerUseCase.execute(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        phone: _getPhoneDigits(),
        password: _passwordController.text,
      );

      if (!mounted) return;

      if (result.isProfessional && result.tenantId != null) {
        _session.setSessionWithRoles(
          tenantId: result.tenantId!,
          roles: [result.role ?? 'professional'],
          uid: result.uid,
          email: result.email,
        );
        if (result.professionalId != null) {
          _session.setProfessionalId(result.professionalId!);
        }
        final payload = VerifyEmailPayload(
          email: result.email,
          isProfessional: true,
        );
        if (!mounted) return;
        context.go('/verify-email', extra: payload);
        return;
      }

      if (result.onboardingData == null) {
        throw Exception('Erro ao processar cadastro.');
      }

      final payload = VerifyEmailPayload(
        email: result.email,
        onboardingData: result.onboardingData,
        isProfessional: false,
      );
      context.go('/verify-email', extra: payload);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: AuthWelcomeColors.hintTextColor,
        fontSize: 16,
      ),
      filled: true,
      fillColor: AuthWelcomeColors.cardFill,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AuthWelcomeColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AuthWelcomeColors.border),
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
  }

  static const _inputTextStyle = TextStyle(
    color: AuthWelcomeColors.inputTextColor,
    fontSize: 16,
  );

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AuthWelcomeColors.authTheme(context),
      child: Scaffold(
        body: Container(
          decoration: AuthWelcomeColors.backgroundDecoration,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 24),

                GestureDetector(
                  onTap: () => context.go('/'),
                  child: Row(
                    children: [
                      Icon(Icons.arrow_back,
                          size: 18, color: AuthWelcomeColors.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        'Voltar',
                        style: TextStyle(
                          fontSize: 14,
                          color: AuthWelcomeColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 32),

                const Text(
                  'Criar conta',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AuthWelcomeColors.primary,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Preencha seus dados para começar',
                  style: TextStyle(
                    fontSize: 14,
                    color: AuthWelcomeColors.textMuted,
                  ),
                ),

                const SizedBox(height: 32),

                const Text(
                  'Nome completo',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AuthWelcomeColors.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'O nome não poderá ser alterado após a criação da conta.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AuthWelcomeColors.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _nameController,
                  style: _inputTextStyle,
                  textCapitalization: TextCapitalization.words,
                  decoration: _inputDecoration('Nome completo'),
                ),

                const SizedBox(height: 16),

                const Text(
                  'E-mail',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AuthWelcomeColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _emailController,
                  style: _inputTextStyle,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: _inputDecoration('E-mail'),
                ),

                const SizedBox(height: 16),

                const Text(
                  'Telefone (obrigatório)',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AuthWelcomeColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _phoneController,
                  style: _inputTextStyle,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [_BrazilianPhoneInputFormatter()],
                  decoration: _inputDecoration('(00) 00000-0000'),
                ),

                const SizedBox(height: 16),

                const Text(
                  'Senha',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AuthWelcomeColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Stack(
                  alignment: Alignment.centerRight,
                  children: [
                    TextField(
                      controller: _passwordController,
                      style: _inputTextStyle,
                      obscureText: !_showPassword,
                      decoration: _inputDecoration('Senha'),
                    ),
                    IconButton(
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: AuthWelcomeColors.primary,
                        size: 20,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                const Text(
                  'Confirmar senha',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AuthWelcomeColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Stack(
                  alignment: Alignment.centerRight,
                  children: [
                    TextField(
                      controller: _confirmPasswordController,
                      style: _inputTextStyle,
                      obscureText: !_showConfirmPassword,
                      decoration: _inputDecoration('Confirmar senha'),
                    ),
                    IconButton(
                      onPressed: () => setState(
                          () => _showConfirmPassword = !_showConfirmPassword),
                      icon: Icon(
                        _showConfirmPassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: AuthWelcomeColors.primary,
                        size: 20,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 32),

                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AuthWelcomeColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'Criar conta',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                ),
              ),

                const SizedBox(height: 24),

                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Já tem conta? ',
                      style: TextStyle(
                        fontSize: 14,
                        color: AuthWelcomeColors.textMuted,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => context.go('/'),
                      child: const Text(
                        'Entrar',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AuthWelcomeColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Formata o campo de telefone no padrão brasileiro: (XX) XXXX-XXXX ou (XX) 9XXXX-XXXX.
class _BrazilianPhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 11) return oldValue;

    String formatted;
    if (digits.length <= 2) {
      formatted = digits.isEmpty ? '' : '($digits';
    } else if (digits.length <= 6) {
      formatted = '(${digits.substring(0, 2)}) ${digits.substring(2)}';
    } else if (digits.length <= 10) {
      formatted =
          '(${digits.substring(0, 2)}) ${digits.substring(2, 6)}-${digits.substring(6)}';
    } else {
      formatted =
          '(${digits.substring(0, 2)}) ${digits.substring(2, 7)}-${digits.substring(7, 11)}';
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

