import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:bellory/core/auth/auth_state.dart';
import 'package:bellory/core/auth/session_manager.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/debug_agent_log.dart';
import 'package:bellory/injection/injection.dart';

/// Screen shown during app startup while validating session.
/// Redirects to dashboard if valid, login if not.
/// Na web, evita FlutterSecureStorage (pode travar) indo direto ao login.
class SessionCheckScreen extends StatefulWidget {
  const SessionCheckScreen({super.key});

  @override
  State<SessionCheckScreen> createState() => _SessionCheckScreenState();
}

class _SessionCheckScreenState extends State<SessionCheckScreen> {
  @override
  void initState() {
    super.initState();
    _validateAndRedirect();
  }

  Future<void> _validateAndRedirect() async {
    // #region agent log
    if (kIsWeb) {
      try {
        agentDebugLog(
          location: 'session_check_screen.dart:_validateAndRedirect_start',
          message: 'Session check started (web)',
          data: {},
          hypothesisId: 'H4',
        );
      } catch (_) {}
    }
    // #endregion
    try {
      final sessionManager = getIt<SessionManager>();

      // Usa Firebase Auth + Firestore em ambas plataformas para evitar
      // FlutterSecureStorage no path crítico (pode travar APK na splash).
      if (kIsWeb) {
        await Future.delayed(const Duration(milliseconds: 300));
        if (!mounted) return;
      }

      final valid = await sessionManager.validateSessionForWeb().timeout(
        const Duration(seconds: 8),
        onTimeout: () => false,
      );

      if (!mounted) return;
      if (valid) {
        final session = getIt<TenantSession>();
        final roles = session.roles;
        if (roles.contains('master') || roles.contains('super_admin')) {
          context.go('/master');
        } else if (roles.contains('owner') || roles.contains('admin')) {
          context.go('/admin');
        } else if (roles.contains('professional')) {
          context.go('/professional');
        } else {
          context.go('/client');
        }
      } else {
        getIt<AuthState>().setUnauthenticated();
        context.go('/');
      }
    } catch (e) {
      // #region agent log
      if (kIsWeb) {
        try {
          agentDebugLog(
            location: 'session_check_screen.dart:_validateAndRedirect_catch',
            message: 'Session check threw',
            data: {'exceptionType': e.runtimeType.toString()},
            hypothesisId: 'H4',
          );
        } catch (_) {}
      }
      // #endregion
      if (mounted) {
        getIt<AuthState>().setUnauthenticated();
        context.go('/');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}

