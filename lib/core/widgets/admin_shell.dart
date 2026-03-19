import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:bellory/core/auth/session_manager.dart';
import 'package:bellory/core/layout/app_layout.dart';
import 'package:bellory/core/white_label/white_label_service.dart';
import 'package:bellory/core/layout/app_sidebar.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/notification/user_push_integration.dart';
import 'package:bellory/core/storage/owner_notifications_preference.dart';
import 'package:bellory/injection/injection.dart';
import 'package:bellory/modules/dashboard/presentation/pages/admin_dashboard.dart';
import 'package:bellory/modules/professionals/presentation/pages/professionals_page.dart';
import 'package:bellory/modules/scheduling/presentation/pages/admin_agenda_page.dart';
import 'package:bellory/modules/services/presentation/pages/admin_services_page.dart';
import 'package:bellory/modules/clients/presentation/pages/clients_page.dart';
import 'package:bellory/modules/settings/presentation/pages/settings_page.dart';
import 'package:bellory/modules/subscription/presentation/pages/plans_page.dart';
import 'package:bellory/modules/subscription/presentation/widgets/trial_banner.dart';
import 'package:bellory/modules/reports/presentation/pages/reports_page.dart';
import 'package:bellory/modules/users/domain/repositories/user_repository.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    this.initialPageIndex = 0,
  });

  final int initialPageIndex;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  final _session = getIt<TenantSession>();
  final _whiteLabel = getIt<WhiteLabelService>();
  final _sessionManager = getIt<SessionManager>();
  final _userRepo = getIt<UserRepository>();
  final _dashboardRefreshTrigger = ValueNotifier(0);

  late int _currentPageIndex;
  String? _userDisplayName;

  @override
  void dispose() {
    _dashboardRefreshTrigger.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _currentPageIndex = widget.initialPageIndex.clamp(0, 7);
    _session.setActiveMode('admin');
    _ensureSessionAndLoadWhiteLabel();
    _registerFcmIfEnabled();
    _loadUserDisplayName();
  }

  Future<void> _ensureSessionAndLoadWhiteLabel() async {
    var tenantId = _session.tenantId;
    if (tenantId == null || tenantId.isEmpty) {
      await _sessionManager.validateSessionForWeb();
      tenantId = _session.tenantId;
    }
    if (tenantId != null && mounted) {
      _whiteLabel.load(tenantId);
    }
    if (mounted) setState(() {});
  }

  Future<void> _loadUserDisplayName() async {
    final uid = _session.uid ?? FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final data = await _userRepo.getUser(uid);
      final name = data['name'] as String?;
      if (mounted && name != null && name.trim().isNotEmpty) {
        setState(() => _userDisplayName = name.trim());
      }
    } catch (_) {}
  }

  Future<void> _registerFcmIfEnabled() async {
    final enabled = await getIt<OwnerNotificationsPreference>().getPushEnabled();
    if (!enabled) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      getIt<UserPushIntegration>().onSignedIn(uid);
    }
  }

  void _onPageSelected(int index) {
    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
      Navigator.pop(context);
    }
    setState(() => _currentPageIndex = index);
  }

  void _onSwitchToProfessional() {
    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
      Navigator.pop(context);
    }
    _session.setActiveMode('professional');
    if (!mounted) return;
    context.go('/professional');
  }

  void _onSwitchToAdmin() {
    Navigator.pop(context);
    setState(() => _session.setActiveMode('admin'));
  }

  Future<void> _onSignOut() async {
    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
      Navigator.pop(context);
    }
    _whiteLabel.clear();
    await _sessionManager.logout();
    if (!mounted) return;
    context.go('/');
  }

  String _getTitle() {
    const titles = [
      'Painel de controle',
      'Agenda do Salão',
      'Clientes',
      'Profissionais',
      'Serviços',
      'Relatórios',
      'Configurações',
      'Planos',
    ];
    return titles[_currentPageIndex.clamp(0, titles.length - 1)];
  }

  List<Widget>? _getActions() {
    if (_session.activeMode == 'admin' && _currentPageIndex == 0) {
      return [
        IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: () => _dashboardRefreshTrigger.value++,
        ),
      ];
    }
    return null;
  }

  Widget _buildBody() {
    return IndexedStack(
      index: _currentPageIndex,
      children: [
        AdminDashboard(
          refreshTrigger: _dashboardRefreshTrigger,
          onNavigateToPage: _onPageSelected,
          isActive: _currentPageIndex == 0,
        ),
        AdminAgendaPage(isActive: _currentPageIndex == 1),
        const ClientsPage(),
        const ProfessionalsPage(),
        const AdminServicesPage(),
        const ReportsPage(),
        const SettingsPage(),
        const PlansPage(showCloseButton: false),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppLayout(
      title: _getTitle(),
      actions: _getActions(),
      userInitials: _getUserInitials(),
      sidebarBuilder: (isTablet) => _buildDrawer(wrapInDrawer: !isTablet),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TrialBanner(onNavigateToPlans: () => _onPageSelected(7)),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  String _getUserInitials() {
    final name = _userDisplayName;
    if (name != null && name.isNotEmpty) {
      final parts = name.trim().split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        final a = parts[0].isNotEmpty ? parts[0][0] : '';
        final b = parts[1].isNotEmpty ? parts[1][0] : '';
        return '$a$b'.toUpperCase();
      }
      final s = parts[0];
      return s.length >= 2 ? s.substring(0, 2).toUpperCase() : s.toUpperCase();
    }
    final user = FirebaseAuth.instance.currentUser;
    final displayName = user?.displayName;
    if (displayName != null && displayName.isNotEmpty) {
      final parts = displayName.trim().split(RegExp(r'\s+'));
      if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
      return parts[0].length >= 2 ? parts[0].substring(0, 2).toUpperCase() : parts[0].toUpperCase();
    }
    final email = user?.email;
    if (email != null && email.isNotEmpty) {
      return email.substring(0, 2).toUpperCase();
    }
    return '?';
  }

  Widget _buildDrawer({bool wrapInDrawer = true}) {
    final config = _whiteLabel.config;
    const mode = SidebarMode.owner;
    return AppSidebar(
      mode: mode,
      currentPageIndex: _currentPageIndex,
      canSwitchToProfessional: _session.canSwitchToProfessional,
      tenantName: config.name,
      logoUrl: config.logoUrl,
      onPageSelected: _onPageSelected,
      onSwitchToProfessional: _onSwitchToProfessional,
      onSwitchToAdmin: _onSwitchToAdmin,
      onSignOut: _onSignOut,
      wrapInDrawer: wrapInDrawer,
    );
  }
}

