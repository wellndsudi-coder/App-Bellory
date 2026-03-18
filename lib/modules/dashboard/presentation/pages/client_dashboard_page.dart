// ALTERAÇÃO FOX LINK DASHBOARD — Refatoração UX estilo SaaS (Booksy, Fresha, Trinks)

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/intl.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/modules/tenant/domain/usecases/get_tenant_config_usecase.dart';
import 'package:bellory/modules/users/domain/repositories/user_repository.dart';
import 'package:bellory/core/storage/acknowledged_cancellations_storage.dart';
import 'package:bellory/core/utils/date_formatter.dart';
import 'package:bellory/modules/dashboard/domain/entities/client_appointment_display.dart';
import 'package:bellory/modules/dashboard/domain/usecases/stream_client_appointments_display_usecase.dart';
import 'package:bellory/modules/dashboard/presentation/pages/client_appointment_detail_page.dart';
import 'package:bellory/modules/scheduling/domain/entities/appointment.dart';
import 'package:bellory/modules/scheduling/domain/usecases/accept_reschedule_usecase.dart';
import 'package:bellory/modules/scheduling/domain/usecases/approve_appointment_usecase.dart';
import 'package:bellory/modules/scheduling/domain/usecases/cancel_appointment_usecase.dart';
import 'package:bellory/modules/scheduling/domain/usecases/reject_appointment_usecase.dart';
import 'package:bellory/modules/dashboard/domain/usecases/get_top_services_usecase.dart'
    show GetTopServicesUseCase, TopServiceItem;
import 'package:bellory/modules/booking_intelligence/presentation/widgets/first_available_slot_card.dart';
import 'package:bellory/modules/booking_intelligence/presentation/widgets/repeat_appointment_card.dart';
import 'package:bellory/modules/booking_intelligence/presentation/widgets/waiting_list_card.dart';
import 'package:bellory/modules/booking_intelligence/presentation/widgets/client_offered_slots_section.dart';
import 'package:bellory/modules/booking_intelligence/presentation/widgets/favorites_professionals_section.dart';
import 'package:bellory/modules/booking_intelligence/presentation/widgets/client_history_section.dart';
import 'package:bellory/shared/widgets/app_header.dart';
import 'package:bellory/shared/widgets/app_button.dart';
import 'package:bellory/shared/widgets/app_card.dart';

class ClientDashboardPage extends StatefulWidget {
  final void Function(int pageIndex)? onNavigateToPage;
  final void Function({
    required DateTime slot,
    required String professionalId,
    required String professionalName,
    required String serviceId,
  })? onAgendarWithSlot;
  final bool isActive;

  const ClientDashboardPage({
    this.onNavigateToPage,
    this.onAgendarWithSlot,
    this.isActive = true,
  });

  @override
  State<ClientDashboardPage> createState() => _ClientDashboardPageState();
}

class _ClientDashboardPageState extends State<ClientDashboardPage> {
  final _session = GetIt.I<TenantSession>();
  final _userRepo = GetIt.I<UserRepository>();
  final _getTenantConfig = GetIt.I<GetTenantConfigUseCase>();
  final _streamAppointments = GetIt.I<StreamClientAppointmentsDisplayUseCase>();
  final _ackStorage = GetIt.I<AcknowledgedCancellationsStorage>();
  final _acceptReschedule = GetIt.I<AcceptRescheduleUseCase>();
  final _approveAppointment = GetIt.I<ApproveAppointmentUseCase>();
  final _rejectAppointment = GetIt.I<RejectAppointmentUseCase>();
  final _cancelAppointment = GetIt.I<CancelAppointmentUseCase>();

  late Future<Set<String>> _futureAcknowledged;
  String? _userDisplayName;
  /// Só exibe o card "Aguardando confirmação" quando o salão usa confirmação do profissional.
  bool? _appointmentRequiresConfirmation;

  @override
  void initState() {
    super.initState();
    _loadAcknowledged();
    _loadUserDisplayName();
    _loadTenantConfig();
  }

  Future<void> _loadTenantConfig() async {
    final tenantId = _session.tenantId;
    if (tenantId == null) return;
    try {
      final config = await _getTenantConfig(tenantId);
      if (mounted) {
        setState(() => _appointmentRequiresConfirmation = config.appointmentRequiresConfirmation);
      }
    } catch (_) {
      if (mounted) setState(() => _appointmentRequiresConfirmation = true);
    }
  }

  @override
  void didUpdateWidget(covariant ClientDashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _loadAcknowledged();
    }
  }

  void _loadAcknowledged() {
    final uid = _session.uid ?? '';
    _futureAcknowledged = _ackStorage.getAcknowledged(uid);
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

  String _getUserName() {
    if (_userDisplayName != null && _userDisplayName!.isNotEmpty) {
      return _userDisplayName!;
    }
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.displayName;
    if (name != null && name.isNotEmpty) return name.split(' ').first;
    final email = _session.email ?? user?.email;
    if (email != null && email.isNotEmpty) return email.split('@').first;
    return 'Cliente';
  }

  void _openDetail(BuildContext context, ClientAppointmentDisplay display) {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => ClientAppointmentDetailPage(display: display),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    ).then((_) {
      if (mounted) {
        _loadAcknowledged();
        setState(() {});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async {
          _loadAcknowledged();
          _loadUserDisplayName();
          _loadTenantConfig();
          setState(() {});
        },
        child: FutureBuilder<Set<String>>(
          future: _futureAcknowledged,
          builder: (context, ackSnapshot) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppHeader(
                    title: 'Olá, ${_getUserName()}',
                    subtitle: 'Pronto para seu próximo horário?',
                    isGreeting: true,
                  ),
                  const SizedBox(height: 16),
                  StreamBuilder<List<ClientAppointmentDisplay>>(
                    stream: _session.uid != null
                        ? _streamAppointments(_session.uid!)
                        : Stream.value(<ClientAppointmentDisplay>[]),
                    builder: (context, snap) {
                      final all = snap.data ?? [];
                      final now = DateTime.now();
                      final nextApproved = all
                          .where((d) =>
                              d.appointment.scheduledStart.isAfter(now) &&
                              d.appointment.status == AppointmentStatus.approved)
                          .toList()
                        ..sort((a, b) => a.appointment.scheduledStart.compareTo(b.appointment.scheduledStart));
                      final waiting = all
                          .where((d) {
                            final a = d.appointment;
                            if (!a.scheduledStart.isAfter(now)) return false;
                            return a.status == AppointmentStatus.pending ||
                                a.status == AppointmentStatus.rescheduleRequested;
                          })
                          .toList()
                        ..sort((a, b) {
                          final aRes = a.appointment.status == AppointmentStatus.rescheduleRequested;
                          final bRes = b.appointment.status == AppointmentStatus.rescheduleRequested;
                          if (aRes && !bRes) return -1;
                          if (!aRes && bRes) return 1;
                          return a.appointment.scheduledStart.compareTo(b.appointment.scheduledStart);
                        });
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _ClientNextAppointmentSection(
                            nextAppointments: nextApproved,
                            onVerAgendamentos: () => widget.onNavigateToPage?.call(2),
                            onTapAppointment: (d) => _openDetail(context, d),
                          ),
                          if (_appointmentRequiresConfirmation == true) ...[
                            const SizedBox(height: 24),
                            _ClientWaitingConfirmationCarousel(
                              waiting: waiting,
                            onAccept: (a) async {
                              try {
                                await _approveAppointment(a);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Agendamento confirmado!')),
                                  );
                                  setState(() {});
                                }
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.toString())),
                                  );
                                }
                              }
                            },
                            onReject: (ClientAppointmentDisplay display) async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Recusar horário?'),
                                  content: const Text(
                                    'O agendamento proposto será recusado e o horário ficará disponível.',
                                  ),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: Text('Sim, recusar', style: TextStyle(color: AppColors.error(ctx))),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                try {
                                  await _rejectAppointment(display.appointment);
                                  if (mounted) {
                                    setState(() {});
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Horário recusado.')),
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(e.toString())),
                                    );
                                  }
                                }
                              }
                            },
                            onAcceptReschedule: (a) async {
                              try {
                                await _acceptReschedule(a);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Reagendamento confirmado!')),
                                  );
                                  setState(() {});
                                }
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.toString())),
                                  );
                                }
                              }
                            },
                            onRefuseReschedule: (ClientAppointmentDisplay display) async {
                              final confirm = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Recusar reagendamento?'),
                                  content: const Text('O agendamento será cancelado.'),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: Text('Sim', style: TextStyle(color: AppColors.error(ctx))),
                                    ),
                                  ],
                                ),
                              );
                              if (confirm == true) {
                                await _cancelAppointment(display.appointment.id);
                                if (mounted) {
                                  _loadAcknowledged();
                                  setState(() {});
                                }
                              }
                            },
                            onTapDetail: (ClientAppointmentDisplay d) => _openDetail(context, d),
                            ),
                          ],
                          const SizedBox(height: 16),
                          AppButton(
                            text: '+ Agendar horário',
                            onPressed: () => widget.onNavigateToPage?.call(1),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  // FOX LINK BOOKING INTELLIGENCE: Primeiro horário disponível
                      FirstAvailableSlotCard(
                        onNavigateToPage: widget.onNavigateToPage,
                        onAgendarWithSlot: widget.onAgendarWithSlot,
                      ),
                      const SizedBox(height: 16),
                      WaitingListCard(
                        onNavigateToPage: widget.onNavigateToPage,
                      ),
                      const SizedBox(height: 16),
                      RepeatAppointmentCard(
                    onNavigateToPage: widget.onNavigateToPage,
                  ),
                      _PopularServicesSection(
                    onNavigateToPage: widget.onNavigateToPage,
                  ),
                      const SizedBox(height: 16),
                      FavoritesProfessionalsSection(
                        onNavigateToPage: widget.onNavigateToPage,
                      ),
                      ClientOfferedSlotsSection(
                        onNavigateToPage: widget.onNavigateToPage,
                      ),
                      const SizedBox(height: 16),
                      ClientHistorySection(
                        onNavigateToPage: widget.onNavigateToPage,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
  }
}

enum DashboardCardType { rescheduleRequested, pendingConfirmation, cancelled, nextAppointment, empty }

/// Envolve o card em rolagem horizontal (arrastar).
class _CardCarousel extends StatelessWidget {
  final Widget child;

  const _CardCarousel({required this.child});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: SizedBox(
        width: width,
        child: child,
      ),
    );
  }
}

/// Seção "Próximos agendamentos" em carrossel (deslizar para o lado), igual a Aguardando confirmação.
class _ClientNextAppointmentSection extends StatefulWidget {
  final List<ClientAppointmentDisplay> nextAppointments;
  final VoidCallback? onVerAgendamentos;
  final void Function(ClientAppointmentDisplay display)? onTapAppointment;

  const _ClientNextAppointmentSection({
    required this.nextAppointments,
    this.onVerAgendamentos,
    this.onTapAppointment,
  });

  @override
  State<_ClientNextAppointmentSection> createState() =>
      _ClientNextAppointmentSectionState();
}

class _ClientNextAppointmentSectionState extends State<_ClientNextAppointmentSection> {
  final _pageController = PageController();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appointments = widget.nextAppointments;
    final hasMultiple = appointments.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: hasMultiple
                    ? IconButton(
                        icon: const Icon(Icons.arrow_back_ios, size: 20),
                        onPressed: () {
                          _pageController.previousPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut,
                          );
                        },
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      )
                    : const SizedBox(width: 40),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    'Próximos agendamentos',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 40,
                child: hasMultiple
                    ? IconButton(
                        icon: const Icon(Icons.arrow_forward_ios, size: 20),
                        onPressed: () {
                          _pageController.nextPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut,
                          );
                        },
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      )
                    : const SizedBox(width: 40),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 150,
          child: appointments.isEmpty
              ? _ClientEmptyNextCard(onVerAgendamentos: widget.onVerAgendamentos ?? () {})
              : PageView.builder(
                  controller: _pageController,
                  scrollDirection: Axis.horizontal,
                  itemCount: appointments.length,
                  itemBuilder: (context, index) {
                    final d = appointments[index];
                    return _ClientNextAppointmentCard(
                      display: d,
                      onTap: widget.onTapAppointment != null
                          ? () => widget.onTapAppointment!(d)
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ClientEmptyNextCard extends StatelessWidget {
  final VoidCallback onVerAgendamentos;

  const _ClientEmptyNextCard({required this.onVerAgendamentos});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = AppColors.primary(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: primaryColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.event_available_outlined,
              size: 32,
              color: AppColors.mutedForeground(context),
            ),
            const SizedBox(height: 8),
            Text(
              'Nenhum horário agendado',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.mutedForeground(context),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onVerAgendamentos,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Ver meus agendamentos',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: primaryColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClientNextAppointmentCard extends StatelessWidget {
  final ClientAppointmentDisplay display;
  final VoidCallback? onTap;

  const _ClientNextAppointmentCard({
    required this.display,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = AppColors.primary(context);
    final a = display.appointment;
    final dateStr = DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(a.scheduledStart);
    final timeStr = DateFormat('HH:mm', 'pt_BR').format(a.scheduledStart);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: primary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.shadow.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.calendar_today_outlined, color: primary, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Próximo agendamento',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: primary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Confirmado',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                display.serviceName,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                display.professionalName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.mutedForeground(context),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                '$dateStr • $timeStr',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.mutedForeground(context),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Carrossel "Aguardando confirmação" no estilo de "Agendamentos para confirmar" do profissional.
class _ClientWaitingConfirmationCarousel extends StatefulWidget {
  final List<ClientAppointmentDisplay> waiting;
  final void Function(Appointment a)? onAccept;
  final void Function(ClientAppointmentDisplay display)? onReject;
  final void Function(Appointment a)? onAcceptReschedule;
  final void Function(ClientAppointmentDisplay display)? onRefuseReschedule;
  final void Function(ClientAppointmentDisplay display)? onTapDetail;

  const _ClientWaitingConfirmationCarousel({
    required this.waiting,
    this.onAccept,
    this.onReject,
    this.onAcceptReschedule,
    this.onRefuseReschedule,
    this.onTapDetail,
  });

  @override
  State<_ClientWaitingConfirmationCarousel> createState() =>
      _ClientWaitingConfirmationCarouselState();
}

class _ClientWaitingConfirmationCarouselState
    extends State<_ClientWaitingConfirmationCarousel> {
  final _pageController = PageController();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appointments = widget.waiting;
    final hasMultiple = appointments.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: hasMultiple
                    ? IconButton(
                        icon: const Icon(Icons.arrow_back_ios, size: 20),
                        onPressed: () {
                          _pageController.previousPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut,
                          );
                        },
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      )
                    : const SizedBox(width: 40),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    'Aguardando confirmação',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 40,
                child: hasMultiple
                    ? IconButton(
                        icon: const Icon(Icons.arrow_forward_ios, size: 20),
                        onPressed: () {
                          _pageController.nextPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut,
                          );
                        },
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      )
                    : const SizedBox(width: 40),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 180,
          child: appointments.isEmpty
              ? _ClientEmptyWaitingCard()
              : PageView.builder(
                  controller: _pageController,
                  scrollDirection: Axis.horizontal,
                  itemCount: appointments.length,
                  itemBuilder: (context, index) {
                    final d = appointments[index];
                    return _ClientWaitingCard(
                      display: d,
                      onAccept: d.appointment.initiatedBy == 'professional' && widget.onAccept != null
                          ? () => widget.onAccept!(d.appointment)
                          : null,
                      onReject: d.appointment.initiatedBy == 'professional' && widget.onReject != null
                          ? () => widget.onReject!(d)
                          : null,
                      onAcceptReschedule: d.appointment.status == AppointmentStatus.rescheduleRequested &&
                              widget.onAcceptReschedule != null
                          ? () => widget.onAcceptReschedule!(d.appointment)
                          : null,
                      onRefuseReschedule: d.appointment.status == AppointmentStatus.rescheduleRequested &&
                              widget.onRefuseReschedule != null
                          ? () => widget.onRefuseReschedule!(d)
                          : null,
                      onTap: widget.onTapDetail != null ? () => widget.onTapDetail!(d) : null,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ClientEmptyWaitingCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warning = AppColors.warning(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: warning.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: warning.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.schedule, size: 32, color: AppColors.mutedForeground(context)),
            const SizedBox(height: 8),
            Text(
              'Nenhum agendamento aguardando confirmação',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.mutedForeground(context),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ClientWaitingCard extends StatelessWidget {
  final ClientAppointmentDisplay display;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onAcceptReschedule;
  final VoidCallback? onRefuseReschedule;
  final VoidCallback? onTap;

  const _ClientWaitingCard({
    required this.display,
    this.onAccept,
    this.onReject,
    this.onAcceptReschedule,
    this.onRefuseReschedule,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warning = AppColors.warning(context);
    final a = display.appointment;
    final dateStr = DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(a.scheduledStart);
    final timeStr = DateFormat('HH:mm', 'pt_BR').format(a.scheduledStart);
    final isReschedule = a.status == AppointmentStatus.rescheduleRequested;
    final showAcceptReject = (onAccept != null && onReject != null) || (onAcceptReschedule != null && onRefuseReschedule != null);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        decoration: BoxDecoration(
          color: warning.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: theme.colorScheme.shadow.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.schedule, color: warning, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        isReschedule ? 'Reagendamento' : 'Pendente',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: warning,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: warning.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Aguardando',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: warning,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  display.serviceName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '$dateStr $timeStr',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.mutedForeground(context),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (showAcceptReject) ...[
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (onAccept != null && onReject != null) ...[
                        _ClientChipButton(
                          label: 'Aceitar',
                          onTap: onAccept!,
                          color: AppColors.success(context),
                        ),
                        const SizedBox(width: 8),
                        _ClientChipButton(
                          label: 'Recusar',
                          onTap: onReject!,
                          color: AppColors.error(context),
                        ),
                      ] else if (onAcceptReschedule != null && onRefuseReschedule != null) ...[
                        _ClientChipButton(
                          label: 'Aceitar',
                          onTap: onAcceptReschedule!,
                          color: AppColors.success(context),
                        ),
                        const SizedBox(width: 8),
                        _ClientChipButton(
                          label: 'Recusar',
                          onTap: onRefuseReschedule!,
                          color: AppColors.error(context),
                        ),
                      ],
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 6),
                  Text(
                    'Aguardando confirmação do profissional',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.mutedForeground(context),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClientChipButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Color color;

  const _ClientChipButton({
    required this.label,
    required this.onTap,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color, width: 2),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _DashboardAppointmentCard extends StatelessWidget {
  final Stream<List<ClientAppointmentDisplay>> stream;
  final Set<String> acknowledgedIds;
  final void Function(Appointment a)? onAcceptAppointment;
  final void Function(ClientAppointmentDisplay display)? onRejectAppointment;
  final void Function(Appointment a) onAcceptReschedule;
  final void Function(ClientAppointmentDisplay display) onRefuseReschedule;
  final void Function(String appointmentId) onAcknowledgeCancelled;
  final VoidCallback? onSeeDetails;
  final VoidCallback? onAgendar;
  final void Function(ClientAppointmentDisplay display)? onCancelAppointment;

  const _DashboardAppointmentCard({
    required this.stream,
    required this.acknowledgedIds,
    this.onAcceptAppointment,
    this.onRejectAppointment,
    required this.onAcceptReschedule,
    required this.onRefuseReschedule,
    required this.onAcknowledgeCancelled,
    this.onSeeDetails,
    this.onAgendar,
    this.onCancelAppointment,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ClientAppointmentDisplay>>(
      stream: stream,
      builder: (context, snapshot) {
        final all = snapshot.data ?? [];
        final now = DateTime.now();

        final rescheduleRequested = all
            .where((d) =>
                d.appointment.scheduledStart.isAfter(now) &&
                d.appointment.status == AppointmentStatus.rescheduleRequested)
            .toList()
          ..sort((a, b) => a.appointment.scheduledStart.compareTo(b.appointment.scheduledStart));
        final pendingConfirmation = all
            .where((d) =>
                d.appointment.scheduledStart.isAfter(now) &&
                d.appointment.status == AppointmentStatus.pending)
            .toList()
          ..sort((a, b) => a.appointment.scheduledStart.compareTo(b.appointment.scheduledStart));
        final recentCancelled = all
            .where((d) =>
                d.appointment.status == AppointmentStatus.cancelled &&
                !acknowledgedIds.contains(d.appointment.id) &&
                d.appointment.cancelledAt != null &&
                d.appointment.cancelledAt!.isAfter(now.subtract(const Duration(days: 7))))
            .toList()
          ..sort((a, b) => (b.appointment.cancelledAt ?? DateTime.now())
              .compareTo(a.appointment.cancelledAt ?? DateTime.now()));
        final upcomingApproved = all
            .where((d) =>
                d.appointment.scheduledStart.isAfter(now) &&
                d.appointment.status == AppointmentStatus.approved)
            .toList()
          ..sort((a, b) => a.appointment.scheduledStart.compareTo(b.appointment.scheduledStart));
        final nextAppointment = upcomingApproved.isNotEmpty ? upcomingApproved.first : null;

        DashboardCardType cardType;
        ClientAppointmentDisplay? cardDisplay;
        if (rescheduleRequested.isNotEmpty) {
          cardType = DashboardCardType.rescheduleRequested;
          cardDisplay = rescheduleRequested.first;
        } else if (pendingConfirmation.isNotEmpty) {
          cardType = DashboardCardType.pendingConfirmation;
          cardDisplay = pendingConfirmation.first;
        } else if (recentCancelled.isNotEmpty) {
          cardType = DashboardCardType.cancelled;
          cardDisplay = recentCancelled.first;
        } else if (nextAppointment != null) {
          cardType = DashboardCardType.nextAppointment;
          cardDisplay = nextAppointment;
        } else {
          cardType = DashboardCardType.empty;
        }

        if (snapshot.connectionState == ConnectionState.waiting && all.isEmpty) {
          return const SizedBox(
            height: 120,
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (cardType == DashboardCardType.rescheduleRequested && cardDisplay != null) {
          final d = cardDisplay;
          return _CardCarousel(
            child: _RescheduleRequestedCard(
              display: d,
              onAccept: () => onAcceptReschedule(d.appointment),
              onRefuse: () => onRefuseReschedule(d),
              onSeeDetails: onSeeDetails,
            ),
          );
        }
        if (cardType == DashboardCardType.pendingConfirmation && cardDisplay != null) {
          final d = cardDisplay;
          final isProfessionalProposed = d.appointment.initiatedBy == 'professional';
          return _CardCarousel(
            child: _PendingConfirmationCard(
              display: d,
              onAccept: isProfessionalProposed && onAcceptAppointment != null
                  ? () => onAcceptAppointment!(d.appointment)
                  : null,
              onReject: isProfessionalProposed && onRejectAppointment != null
                  ? () => onRejectAppointment!(d)
                  : null,
              onSeeDetails: onSeeDetails,
            ),
          );
        }
        if (cardType == DashboardCardType.cancelled && cardDisplay != null) {
          final d = cardDisplay;
          return _CardCarousel(
            child: _CancelledNoticeCard(
              display: d,
              appointmentId: d.appointment.id,
              onOk: onAcknowledgeCancelled,
            ),
          );
        }
        if (cardType == DashboardCardType.nextAppointment && cardDisplay != null) {
          final d = cardDisplay;
          return _CardCarousel(
            child: _NextAppointmentCard(
              display: d,
              onTap: onSeeDetails,
              onReagendar: onSeeDetails,
              onCancelar: onCancelAppointment != null
                  ? () => onCancelAppointment!(d)
                  : null,
            ),
          );
        }
        return _EmptyNextAppointmentCard(onTap: onAgendar);
      },
    );
  }
}

class _RescheduleRequestedCard extends StatelessWidget {
  final ClientAppointmentDisplay display;
  final VoidCallback onAccept;
  final VoidCallback onRefuse;
  final VoidCallback? onSeeDetails;

  const _RescheduleRequestedCard({
    required this.display,
    required this.onAccept,
    required this.onRefuse,
    this.onSeeDetails,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = display.appointment;
    final warning = AppColors.warning(context);

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.schedule_send, color: warning, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Reagendamento solicitado',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: warning,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            display.serviceName,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            'Seu horário de ${AppDateFormatter.friendlyDateAndTime(a.scheduledStart)} foi alterado para ${a.proposedStart != null ? AppDateFormatter.friendlyDateAndTime(a.proposedStart!) : "novo horário"}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.mutedForeground(context),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              FilledButton(
                onPressed: onAccept,
                child: const Text('Aceitar'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onRefuse,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.error(context),
                ),
                child: const Text('Recusar'),
              ),
              if (onSeeDetails != null) ...[
                const Spacer(),
                TextButton(
                  onPressed: onSeeDetails,
                  child: const Text('Ver detalhes'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _PendingConfirmationCard extends StatelessWidget {
  final ClientAppointmentDisplay display;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onSeeDetails;

  const _PendingConfirmationCard({
    required this.display,
    this.onAccept,
    this.onReject,
    this.onSeeDetails,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = display.appointment;
    final primary = theme.colorScheme.primary;
    final wasProposedByProfessional = a.initiatedBy == 'professional';

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                wasProposedByProfessional ? Icons.person_add : Icons.schedule,
                color: primary,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  wasProposedByProfessional
                      ? 'Horário proposto por ${display.professionalName}'
                      : 'Aguardando confirmação do profissional',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: primary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            display.serviceName,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            DateFormat("EEEE, d 'de' MMMM • HH:mm", 'pt_BR').format(a.scheduledStart),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.mutedForeground(context),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (wasProposedByProfessional && onAccept != null && onReject != null) ...[
                FilledButton(
                  onPressed: onAccept,
                  child: const Text('Aceitar'),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: onReject,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error(context),
                  ),
                  child: const Text('Recusar'),
                ),
              ],
              if (onSeeDetails != null) ...[
                const Spacer(),
                TextButton(
                  onPressed: onSeeDetails,
                  child: const Text('Ver detalhes'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CancelledNoticeCard extends StatelessWidget {
  final ClientAppointmentDisplay display;
  final String appointmentId;
  final void Function(String appointmentId) onOk;

  const _CancelledNoticeCard({
    required this.display,
    required this.appointmentId,
    required this.onOk,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = display.appointment;
    final muted = AppColors.mutedForeground(context);

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.event_busy, color: muted, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Agendamento cancelado',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: muted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${display.serviceName} • ${AppDateFormatter.friendlyDateAndTime(a.scheduledStart)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.mutedForeground(context),
            ),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: () => onOk(appointmentId),
              child: const Text('Ok'),
            ),
          ),
        ],
      ),
    );
  }
}

class _NextAppointmentCard extends StatelessWidget {
  final ClientAppointmentDisplay display;
  final VoidCallback? onTap;
  final VoidCallback? onReagendar;
  final VoidCallback? onCancelar;

  const _NextAppointmentCard({
    required this.display,
    this.onTap,
    this.onReagendar,
    this.onCancelar,
  });

  String _statusLabel(AppointmentStatus s) {
    switch (s) {
      case AppointmentStatus.approved:
        return 'Confirmado';
      case AppointmentStatus.pending:
        return 'Pendente';
      default:
        return s.toString().split('.').last;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.calendar_today, color: primary, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Próximo agendamento',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: primary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _statusLabel(display.appointment.status),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            DateFormat("EEEE, d 'de' MMMM", 'pt_BR')
                .format(display.appointment.scheduledStart),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            DateFormat('HH:mm', 'pt_BR').format(display.appointment.scheduledStart),
            style: theme.textTheme.bodyLarge?.copyWith(
              color: AppColors.mutedForeground(context),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton(
                onPressed: onReagendar,
                child: const Text('Reagendar'),
              ),
              TextButton(
                onPressed: onCancelar,
                child: Text(
                  'Cancelar',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ALTERAÇÃO FOX LINK DASHBOARD: Empty state do card principal
class _EmptyNextAppointmentCard extends StatelessWidget {
  final VoidCallback? onTap;

  const _EmptyNextAppointmentCard({this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.calendar_today,
            color: theme.colorScheme.primary,
            size: 48,
          ),
          const SizedBox(height: 16),
          Text(
            'Próximo agendamento',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Nenhum agendamento em breve',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.mutedForeground(context),
            ),
          ),
        ],
      ),
    );
  }
}

// ALTERAÇÃO FOX LINK DASHBOARD: Seção Serviços populares
class _PopularServicesSection extends StatelessWidget {
  final void Function(int pageIndex)? onNavigateToPage;

  const _PopularServicesSection({this.onNavigateToPage});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return FutureBuilder<List<TopServiceItem>>(
      future: GetIt.I<GetTopServicesUseCase>()(limit: 6),
      builder: (context, snapshot) {
        final items = snapshot.data ?? [];
        if (items.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Serviços populares',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 100,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  final name = item.serviceName;
                  return Padding(
                    padding: EdgeInsets.only(
                      right: index < items.length - 1 ? 12 : 0,
                    ),
                    child: _ServiceChip(
                      label: name,
                      onTap: () => onNavigateToPage?.call(1),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ServiceChip extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;

  const _ServiceChip({required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: theme.colorScheme.primary.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 90,
          padding: const EdgeInsets.all(12),
          child: Center(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardSkeleton extends StatefulWidget {
  @override
  State<_DashboardSkeleton> createState() => _DashboardSkeletonState();
}

class _DashboardSkeletonState extends State<_DashboardSkeleton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.3, end: 0.6).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _shimmerBox(double width, double height) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: Colors.grey.shade300.withValues(
              alpha: _animation.value,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _shimmerBox(180, 28),
          const SizedBox(height: 8),
          _shimmerBox(220, 18),
          const SizedBox(height: 16),
          _shimmerBox(double.infinity, 160),
          const SizedBox(height: 16),
          _shimmerBox(double.infinity, 52),
          const SizedBox(height: 16),
          _shimmerBox(120, 20),
          const SizedBox(height: 8),
          _shimmerBox(double.infinity, 100),
          const SizedBox(height: 16),
          _shimmerBox(double.infinity, 80),
          const SizedBox(height: 16),
          _shimmerBox(double.infinity, 100),
        ],
      ),
    );
  }
}

