import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:bellory/core/notification/user_push_integration.dart';
import 'package:bellory/core/storage/owner_notifications_preference.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/core/theme/app_theme.dart';
import 'package:bellory/injection/injection.dart';

/// Tela de preferências de notificações (Configurações > Conta).
/// Por enquanto apenas Push; e-mail e SMS ficam para depois.
class NotificationsSettingsPage extends StatefulWidget {
  const NotificationsSettingsPage({super.key});

  @override
  State<NotificationsSettingsPage> createState() =>
      _NotificationsSettingsPageState();
}

class _NotificationsSettingsPageState extends State<NotificationsSettingsPage> {
  final _pref = getIt<OwnerNotificationsPreference>();
  final _push = getIt<UserPushIntegration>();

  bool _pushEnabled = true;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await _pref.getPushEnabled();
    if (mounted) {
      setState(() {
        _pushEnabled = enabled;
        _loading = false;
      });
    }
  }

  Future<void> _onPushChanged(bool value) async {
    if (_saving) return;
    setState(() => _saving = true);

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sessão inválida. Faça login novamente.')),
        );
      }
      return;
    }

    try {
      if (value) {
        await _push.onSignedIn(uid);
        await _pref.setPushEnabled(true);
      } else {
        try {
          await _push.onSignedOut(uid);
        } catch (_) {
          // Doc pode não existir; preferência é salva mesmo assim
        }
        await _pref.setPushEnabled(false);
      }
      if (mounted) {
        setState(() {
          _pushEnabled = value;
          _saving = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro: ${e.toString()}')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificações'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildPushRow(),
                ],
              ),
            ),
    );
  }

  Widget _buildPushRow() {
    return Container(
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
              Icons.notifications_active_outlined,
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
                  'Notificações push',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary(context),
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Receber avisos no celular',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.mutedForeground(context),
                      ),
                ),
              ],
            ),
          ),
          if (_saving)
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Switch(
              value: _pushEnabled,
              onChanged: _onPushChanged,
            ),
        ],
      ),
    );
  }
}
