import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:bellory/debug_agent_log.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:bellory/core/theme/app_theme.dart';
import 'package:bellory/core/widgets/auth_welcome_layout.dart';
import 'package:bellory/injection/injection.dart';
import 'package:bellory/core/auth/auth_state.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/modules/auth/domain/entities/onboarding_data.dart';
import 'package:bellory/modules/auth/domain/repositories/auth_repository.dart';
import 'package:bellory/modules/auth/domain/repositories/invite_repository.dart';
import 'package:bellory/modules/users/infra/datasources/user_remote_datasource.dart';
import 'package:bellory/modules/tenant/infra/datasources/tenant_remote_datasource.dart';
import 'package:bellory/modules/professionals/infra/datasources/professional_remote_datasource.dart';
import 'package:bellory/core/white_label/white_label_service.dart';


class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final _authRepository = getIt<AuthRepository>();
  final _userRemote = getIt<UserRemoteDataSource>();
  final _tenantRemote = getIt<TenantRemoteDataSource>();
  final _tenantSession = getIt<TenantSession>();
  final _professionalRemote = getIt<ProfessionalRemoteDataSource>();
  final _inviteRepository = getIt<InviteRepository>();
  final _whiteLabel = getIt<WhiteLabelService>();

  bool _showPassword = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _isLoading = true);
    // #region agent log
    if (kIsWeb) {
      agentDebugLog(
        location: 'login_page.dart:_submit_start',
        message: 'Login submit started (web)',
        data: {},
        hypothesisId: 'H2,H3',
      );
    }
    // #endregion
    try {
      final email = _emailController.text.trim();
      // #region agent log
      if (kIsWeb) {
        agentDebugLog(
          location: 'login_page.dart:before_signIn',
          message: 'About to call authRepository.signIn',
          data: {},
          hypothesisId: 'H2',
        );
      }
      // #endregion
      final user = await _authRepository.signIn(
        email,
        _passwordController.text.trim(),
      );

      // Usuário existente que recebeu convite: processar e redirecionar
      final invite = await _inviteRepository.getInviteByEmail(email);
      if (invite != null) {
        final professionalId =
            await _professionalRemote.linkUidToProfessionalByEmailInTenant(
          tenantId: invite.tenantId,
          email: email,
          uid: user.uid,
        );

        await _userRemote.createUser(
          uid: user.uid,
          email: email,
          role: invite.role,
          tenantId: invite.tenantId,
          name: invite.name,
        );

        await _inviteRepository.deleteInvite(email);

        final tenantSnapshot = await _tenantRemote.getTenant(invite.tenantId);
        final tenantData = tenantSnapshot.data();
        if (tenantData == null) throw Exception('Tenant não encontrado.');

        final status = tenantData['status'] ?? 'active';
        if (status != 'active') throw Exception('Seu salão está suspenso.');

        final planExpire = tenantData['planExpireDate'] ?? tenantData['expiresAt'];
        if (planExpire != null) {
          final DateTime dt = planExpire is Timestamp ? planExpire.toDate() : planExpire as DateTime;
          if (DateTime.now().isAfter(dt)) {
            _tenantSession.setSessionWithRoles(
              tenantId: invite.tenantId,
              roles: [invite.role],
              uid: user.uid,
              email: email,
            );
            if (professionalId != null) _tenantSession.setProfessionalId(professionalId);
            await _whiteLabel.load(invite.tenantId);
            if (!mounted) return;
            context.go('/trial-expired');
            return;
          }
        }

        _tenantSession.setSessionWithRoles(
          tenantId: invite.tenantId,
          roles: [invite.role],
          uid: user.uid,
          email: email,
        );
        if (professionalId != null) _tenantSession.setProfessionalId(professionalId);
        await _whiteLabel.load(invite.tenantId);

        if (!mounted) return;
        context.go('/professional');
        return;
      }

      final userData = await _userRemote.getUser(user.uid);
      final tenantId = userData['tenantId'] as String?;
      final rolesRaw = userData['roles'];
      final roleSingle = userData['role'] as String?;
      final List<String> roles = rolesRaw != null
          ? List<String>.from(rolesRaw as List)
          : (roleSingle != null ? [roleSingle] : <String>[]);

      // Master/Super Admin: pode acessar sem tenantId
      if (roles.contains('master') || roles.contains('super_admin')) {
        _tenantSession.setSessionWithRoles(
          tenantId: tenantId ?? '',
          roles: roles,
          uid: user.uid,
          email: user.email ?? userData['email'] as String? ?? '',
        );
        getIt<AuthState>().setAuthenticated();
        if (!mounted) return;
        context.go('/master');
        return;
      }

      // Perfil incompleto: criou conta mas não completou "Criar salão"
      if (tenantId == null || roles.isEmpty) {
        final email = userData['email'] as String? ?? user.email;
        final name = userData['name'] as String? ?? (email != null ? email.split('@').first : '');
        final phone = userData['phone'] as String? ?? '';
        if (!mounted) return;
        context.go('/onboarding', extra: OnboardingData(
          uid: user.uid,
          email: email ?? '',
          name: name,
          phone: phone,
        ));
        return;
      }

      final tenantSnapshot =
          await _tenantRemote.getTenant(tenantId);
      final tenantData = tenantSnapshot.data();

      if (tenantData == null) {
        throw Exception('Tenant não encontrado.');
      }

      final status = tenantData['status'] ?? 'active';
      DateTime? expiresAt;
      if (tenantData['expiresAt'] != null) {
        expiresAt = (tenantData['expiresAt'] as Timestamp).toDate();
      }

      if (status != 'active') {
        throw Exception('Seu salão está suspenso.');
      }

      if (expiresAt != null && DateTime.now().isAfter(expiresAt)) {
        context.go('/trial-expired');
        return;
      }

      _tenantSession.setSessionWithRoles(
        tenantId: userData['tenantId'] as String,
        roles: roles,
        uid: user.uid,
        email: user.email,
      );

      if (roles.contains('professional')) {
        String? professionalId;
        professionalId = await _professionalRemote
            .linkUidToProfessionalByEmail(
          email: user.email,
          uid: user.uid,
        );
        if (professionalId == null) {
          final prof = await _professionalRemote.getProfessionalByUid(
            user.uid,
          );
          if (prof != null && prof['id'] != null) {
            professionalId = prof['id'] as String;
          }
        }
        if (professionalId != null) {
          _tenantSession.setProfessionalId(professionalId);
        } else if (!roles.contains('owner') && !roles.contains('admin')) {
          throw Exception('Profissional não encontrado para este email.');
        }
      }

      _redirectByRoles(roles);
    } catch (e) {
      // #region agent log
      if (kIsWeb) {
        final code = e is FirebaseAuthException ? e.code : null;
        agentDebugLog(
          location: 'login_page.dart:catch',
          message: 'Login failed',
          data: {
            'exceptionType': e.runtimeType.toString(),
            'code': code,
            'message': e.toString().length > 200 ? e.toString().substring(0, 200) : e.toString(),
          },
          hypothesisId: 'H2,H3',
        );
      }
      // #endregion
      if (mounted) {
        final msg = e is FirebaseAuthException &&
                (e.code == 'network-request-failed' ||
                    (e.message ?? '').toLowerCase().contains('network'))
            ? 'Verifique sua conexão e tente novamente.'
            : e.toString();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _redirectByRoles(List<String> roles) {
    if (roles.contains('owner') || roles.contains('admin')) {
      context.go('/admin');
    } else if (roles.contains('professional')) {
      context.go('/professional');
    } else {
      context.go('/client');
    }
  }

  @override
  Widget build(BuildContext context) {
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
                    child: Image.asset(
                      'assets/images/logo_bellory.png',
                      height: 56,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Text(
                        'Bellory',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: AuthWelcomeColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Agendamento inteligente',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: AuthWelcomeColors.textMuted,
                    ),
                  ),

                  const SizedBox(height: 32),

                  Text(
                    'E-mail',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AuthWelcomeColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _emailController,
                    style: const TextStyle(
                      color: AuthWelcomeColors.inputTextColor,
                      fontSize: 16,
                    ),
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) =>
                        FocusScope.of(context).nextFocus(),
                    decoration: InputDecoration(
                      hintText: 'E-mail',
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
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  const Text(
                    'Senha',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: AuthWelcomeColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Stack(
                    alignment: Alignment.centerRight,
                    children: [
                      TextField(
                        controller: _passwordController,
                        style: const TextStyle(
                          color: AuthWelcomeColors.inputTextColor,
                          fontSize: 16,
                        ),
                        obscureText: !_showPassword,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) =>
                            _isLoading ? null : _submit(),
                        decoration: InputDecoration(
                          hintText: 'Senha',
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
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                          color: AuthWelcomeColors.textMuted,
                          size: 20,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 8),

                  GestureDetector(
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Em breve')),
                      );
                    },
                    child: const Text(
                      'Esqueceu a senha?',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AuthWelcomeColors.primary,
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: Material(
                      color: _isLoading
                          ? AuthWelcomeColors.primary.withValues(alpha: 0.8)
                          : AuthWelcomeColors.primary,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: _isLoading ? null : _submit,
                        borderRadius: BorderRadius.circular(14),
                        child: Center(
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
                                  'Entrar',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Não tem conta? ',
                        style: TextStyle(
                          fontSize: 14,
                          color: AuthWelcomeColors.textMuted,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => context.go('/register'),
                        child: const Text(
                          'Criar conta',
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
      ),
    );
  }
}

