import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:bellory/core/auth/auth_state.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/storage/client_notifications_preference.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/core/theme/app_theme.dart';
import 'package:bellory/modules/auth/domain/repositories/auth_repository.dart';
import 'package:bellory/modules/settings/presentation/widgets/settings_section.dart';
import 'package:bellory/modules/users/domain/repositories/user_repository.dart';
import 'package:bellory/modules/users/infra/datasources/user_remote_datasource.dart';
import 'package:bellory/shared/widgets/app_header.dart';
import 'package:bellory/shared/widgets/app_card.dart';

class ClientProfilePage extends StatefulWidget {
  const ClientProfilePage({super.key});

  @override
  State<ClientProfilePage> createState() => _ClientProfilePageState();
}

class _ClientProfilePageState extends State<ClientProfilePage> {
  final _session = GetIt.I<TenantSession>();
  final _userRepo = GetIt.I<UserRepository>();
  final _userRemote = GetIt.I<UserRemoteDataSource>();
  final _authRepo = GetIt.I<AuthRepository>();
  final _notificationsPref = GetIt.I<ClientNotificationsPreference>();

  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  bool _notificationsEnabled = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final uid = _session.uid;
    if (uid == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    try {
      final data = await _userRepo.getUser(uid);
      final enabled = await _notificationsPref.getEnabled();
      if (mounted) {
        setState(() {
          _notificationsEnabled = enabled;
          _nameController.text = (data['name'] as String?) ?? '';
          _addressController.text = (data['address'] as String?) ?? '';
          _phoneController.text = (data['phone'] as String?) ?? '';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _nameController.text = _session.email?.split('@').first ?? '';
          _addressController.text = '';
          _phoneController.text = '';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String get _roleLabel {
    final role = _session.role;
    if (role == null) return 'Cliente';
    switch (role) {
      case 'owner':
      case 'admin':
        return 'Admin';
      case 'professional':
        return 'Profissional';
      default:
        return 'Cliente';
    }
  }

  Future<void> _saveProfile() async {
    final uid = _session.uid;
    if (uid == null) return;
    setState(() => _saving = true);
    try {
      await _userRepo.updateUser(uid, {
        'address': _addressController.text.trim(),
        'phone': _phoneController.text.trim(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Perfil atualizado')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _alterarSenha() async {
    final email = _session.email;
    if (email == null || email.isEmpty) return;
    try {
      await _authRepo.sendPasswordResetEmail(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('E-mail para redefinir senha enviado. Verifique sua caixa de entrada.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao enviar e-mail: $e')),
        );
      }
    }
  }

  Future<void> _excluirConta() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Excluir conta'),
        content: const Text(
          'Tem certeza? Todos os seus dados serão removidos e você não poderá acessar o app com esta conta. Esta ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('Excluir conta'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _authRepo.deleteCurrentUser();
      final uid = _session.uid;
      if (uid != null) {
        await _userRemote.deleteUser(uid);
      }
      _session.clear();
      GetIt.I<AuthState>().setUnauthenticated();
      // Router (refreshListenable: AuthState) redirects to login
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.toString().contains('requires-recent-login')
                  ? 'Por segurança, faça login novamente antes de excluir a conta.'
                  : 'Erro: $e',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final email = _session.email ?? '';

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppHeader(
            title: 'Meu perfil',
            subtitle: 'Dados e preferências da sua conta',
          ),
          const SizedBox(height: 24),

          AppCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Dados pessoais',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary(context),
                      ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Nome',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppColors.mutedForeground(context),
                      ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.person_outline, size: 20, color: AppColors.mutedForeground(context)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _nameController.text.isEmpty ? '—' : _nameController.text,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: AppColors.textPrimary(context),
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Definido na criação da conta e não pode ser alterado.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.mutedForeground(context),
                      ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _addressController,
                  decoration: const InputDecoration(
                    labelText: 'Endereço',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: email,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'E-mail',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  decoration: const InputDecoration(
                    labelText: 'Telefone',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: _roleLabel,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Cargo ou tipo de conta',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _saving ? null : _saveProfile,
                    child: _saving
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Salvar alterações'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          SettingsSection(
            label: 'Conta',
            children: [
              InkWell(
                onTap: _alterarSenha,
                borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.lock_outline,
                          color: Theme.of(context).colorScheme.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Alterar senha',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary(context),
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Receber link por e-mail para redefinir',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.mutedForeground(context),
                                  ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.arrow_forward_ios, size: 14, color: AppColors.mutedForeground(context)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.notifications_outlined,
                        color: Theme.of(context).colorScheme.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Notificações',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary(context),
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _notificationsEnabled ? 'Ativadas' : 'Desativadas',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: AppColors.mutedForeground(context),
                                ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _notificationsEnabled,
                      onChanged: (value) async {
                        await _notificationsPref.setEnabled(value);
                        if (mounted) setState(() => _notificationsEnabled = value);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _excluirConta,
                borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                    border: Border.all(color: AppColors.error(context).withValues(alpha: 0.5)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.error(context).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.delete_outline, color: AppColors.error(context), size: 22),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          'Excluir conta',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.error(context),
                              ),
                        ),
                      ),
                      Icon(Icons.arrow_forward_ios, size: 14, color: AppColors.error(context)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
