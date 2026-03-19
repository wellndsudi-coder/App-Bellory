import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:bellory/core/auth/session_manager.dart';
import 'package:bellory/core/layout/app_layout.dart';
import 'package:bellory/core/layout/app_sidebar.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/white_label/white_label_service.dart';
import 'package:bellory/core/notification/user_push_integration.dart';
import 'package:bellory/core/storage/owner_notifications_preference.dart';
import 'package:bellory/injection/injection.dart';
import 'package:bellory/modules/dashboard/presentation/pages/professional_dashboard.dart';
import 'package:bellory/modules/dashboard/presentation/pages/professional_reports_page.dart';
import 'package:bellory/modules/scheduling/presentation/pages/professional_agenda_page.dart';
import 'package:bellory/modules/clients/presentation/pages/clients_page.dart';
import 'package:bellory/modules/scheduling/domain/usecases/get_clients_by_professional_usecase.dart' show ClientDisplay;
import 'package:bellory/modules/scheduling/presentation/widgets/agenda_create_appointment_sheet.dart';
import 'package:bellory/modules/professionals/presentation/pages/professional_services_page.dart';
import 'package:bellory/modules/professionals/presentation/pages/professional_settings_page.dart';
import 'package:bellory/modules/availability/presentation/pages/professional_availability_page.dart';
import 'package:bellory/modules/scheduling/presentation/pages/professional_appointments_page.dart';
import 'package:bellory/modules/subscription/presentation/widgets/trial_banner.dart';

class ProfessionalShell extends StatefulWidget {
  const ProfessionalShell({super.key});

  @override
  State<ProfessionalShell> createState() => _ProfessionalShellState();
}

class _ProfessionalShellState extends State<ProfessionalShell> {
  final _session = getIt<TenantSession>();
  final _whiteLabel = getIt<WhiteLabelService>();
  final _sessionManager = getIt<SessionManager>();

  int _currentPageIndex = 0;
  DateTime? _agendaInitialDate;

  static const _titles = [
    'Painel de controle',
    'Minha Agenda',
    'Agendamentos',
    'Horários',
    'Clientes',
    'Serviços',
    'Relatórios pessoais',
    'Configurações',
  ];

  @override
  void initState() {
    super.initState();
    _session.setActiveMode('professional');
    _ensureSessionAndLoadWhiteLabel();
    _registerFcmIfEnabled();
  }

  Future<void> _registerFcmIfEnabled() async {
    final enabled = await getIt<OwnerNotificationsPreference>().getPushEnabled();
    if (!enabled) return;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      getIt<UserPushIntegration>().onSignedIn(uid);
    }
  }

  Future<void> _ensureSessionAndLoadWhiteLabel() async {
    var tenantId = _session.tenantId;
    // Sempre validar sessão ao entrar no modo professional para garantir
    // tenantId e professionalId corretos (evita pendentes não aparecerem na agenda web).
    final needRefresh = tenantId == null ||
        (_session.professionalId == null &&
            (_session.hasRole('professional') || _session.isOwner));
    if (needRefresh) {
      await _sessionManager.validateSessionForWeb();
      tenantId = _session.tenantId;
    }
    if (tenantId != null && mounted) {
      _whiteLabel.load(tenantId);
    }
    if (mounted) setState(() {});
  }

  String _getUserInitials() {
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName;
    if (name != null && name.isNotEmpty) {
      final parts = name.trim().split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        return '${parts[0][0]}${parts[1][0]}';
      }
      return parts[0].length >= 2 ? parts[0].substring(0, 2) : parts[0];
    }
    final email = user?.email;
    if (email != null && email.length >= 2) {
      return email.substring(0, 2).toUpperCase();
    }
    return '?';
  }

  void _onPageSelected(int index) {
    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
      Navigator.pop(context);
    }
    setState(() {
      if (index != 1) _agendaInitialDate = null;
      _currentPageIndex = index;
    });
  }

  void _openAgendarForClient(BuildContext context, ClientDisplay client) {
    final profId = _session.professionalId;
    if (profId == null || profId.isEmpty) return;
    final now = DateTime.now();
    var date = DateTime(now.year, now.month, now.day);
    var slot = DateTime(now.year, now.month, now.day, 9, 0);
    if (slot.isBefore(now)) {
      date = date.add(const Duration(days: 1));
      slot = DateTime(date.year, date.month, date.day, 9, 0);
    }
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => AgendaCreateAppointmentSheet(
        date: date,
        slot: slot,
        professionalId: profId,
        initialClientId: client.id,
        initialClientName: client.name,
        onSuccess: () => setState(() {}),
      ),
    );
  }

  void _navigateToAgendaWithDate(DateTime date) {
    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
      Navigator.pop(context);
    }
    setState(() {
      _agendaInitialDate = date;
      _currentPageIndex = 1;
    });
  }

  void _onSwitchToAdmin() {
    if (Scaffold.maybeOf(context)?.isDrawerOpen ?? false) {
      Navigator.pop(context);
    }
    _session.setActiveMode('admin');
    if (!mounted) return;
    context.go('/admin');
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

  @override
  Widget build(BuildContext context) {
    final config = _whiteLabel.config;

    return AppLayout(
      title: _titles[_currentPageIndex.clamp(0, _titles.length - 1)],
      userInitials: _getUserInitials(),
      sidebarBuilder: (isTablet) => AppSidebar(
        mode: SidebarMode.professional,
        currentPageIndex: _currentPageIndex,
        canSwitchToProfessional: _session.canSwitchToProfessional,
        tenantName: config.name,
        logoUrl: config.logoUrl,
        onPageSelected: _onPageSelected,
        onSwitchToAdmin: _onSwitchToAdmin,
        onSignOut: _onSignOut,
        wrapInDrawer: !isTablet,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TrialBanner(),
          Expanded(
            child: IndexedStack(
              index: _currentPageIndex,
              children: [
                ProfessionalDashboard(
                  isActive: _currentPageIndex == 0,
                  onNavigateToAgenda: () => setState(() => _currentPageIndex = 1),
                  onNavigateToPage: _onPageSelected,
                ),
                ProfessionalAgendaPage(
                  isActive: _currentPageIndex == 1,
                  initialDate: _agendaInitialDate,
                ),
                ProfessionalAppointmentsPage(
                  isActive: _currentPageIndex == 2,
                  onNavigateToAgendaWithDate: _navigateToAgendaWithDate,
                ),
                const ProfessionalAvailabilityPage(),
                ClientsPage(
                  onClientSelected: (c) => _openAgendarForClient(context, c),
                ),
                const ProfessionalServicesPage(),
                const ProfessionalReportsPage(),
                const ProfessionalSettingsPage(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

