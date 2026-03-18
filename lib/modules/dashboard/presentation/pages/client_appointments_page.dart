import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/modules/dashboard/domain/entities/client_appointment_display.dart';
import 'package:bellory/modules/dashboard/domain/usecases/get_client_appointments_display_usecase.dart';
import 'package:bellory/modules/dashboard/presentation/pages/client_appointment_detail_page.dart';
import 'package:bellory/modules/dashboard/presentation/widgets/client_appointment_card.dart';
import 'package:bellory/modules/dashboard/presentation/widgets/appointments_loading_skeleton.dart';
import 'package:bellory/modules/dashboard/presentation/widgets/empty_appointments_state.dart';
import 'package:bellory/modules/scheduling/domain/entities/appointment.dart';
import 'package:bellory/modules/scheduling/domain/usecases/accept_reschedule_usecase.dart';
import 'package:bellory/modules/scheduling/domain/usecases/cancel_appointment_usecase.dart';
import 'package:bellory/modules/scheduling/presentation/pages/create_appointment_page.dart';

class ClientAppointmentsPage extends StatefulWidget {
  final VoidCallback? onRefreshNeeded;
  final VoidCallback? onNavigateToBook;
  final bool isActive;

  const ClientAppointmentsPage({
    super.key,
    this.onRefreshNeeded,
    this.onNavigateToBook,
    this.isActive = true,
  });

  @override
  State<ClientAppointmentsPage> createState() => _ClientAppointmentsPageState();
}

class _ClientAppointmentsPageState extends State<ClientAppointmentsPage> {
  final _session = GetIt.I<TenantSession>();
  final _getAppointments = GetIt.I<GetClientAppointmentsDisplayUseCase>();
  final _cancelAppointment = GetIt.I<CancelAppointmentUseCase>();
  final _acceptReschedule = GetIt.I<AcceptRescheduleUseCase>();

  late Future<List<ClientAppointmentDisplay>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ClientAppointmentsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() {
      _future = _getAppointments(_session.uid!);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ClientAppointmentDisplay>>(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const AppointmentsLoadingSkeleton();
        }

        final all = snapshot.data!;
        final now = DateTime.now();

        final waiting = all
            .where((d) {
              final a = d.appointment;
              if (a.scheduledStart.isBefore(now)) return false;
              return a.status == AppointmentStatus.pending ||
                  a.status == AppointmentStatus.rescheduleRequested;
            })
            .toList()
          ..sort((a, b) {
            final aReschedule = a.appointment.status == AppointmentStatus.rescheduleRequested;
            final bReschedule = b.appointment.status == AppointmentStatus.rescheduleRequested;
            if (aReschedule && !bReschedule) return -1;
            if (!aReschedule && bReschedule) return 1;
            return a.appointment.scheduledStart.compareTo(b.appointment.scheduledStart);
          });

        final confirmed = all
            .where((d) {
              final a = d.appointment;
              return a.status == AppointmentStatus.approved &&
                  a.scheduledStart.isAfter(now);
            })
            .toList()
          ..sort((a, b) => a.appointment.scheduledStart.compareTo(b.appointment.scheduledStart));

        final completed = all
            .where((d) => d.appointment.status == AppointmentStatus.completed)
            .toList()
          ..sort((a, b) => b.appointment.scheduledStart.compareTo(a.appointment.scheduledStart));

        if (all.isEmpty) {
          return EmptyAppointmentsState(onBookTap: widget.onNavigateToBook);
        }

        return RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ClientSection(
                  title: 'Aguardando confirmação',
                  icon: Icons.schedule,
                  color: AppColors.warning(context),
                  appointments: waiting,
                  emptyMessage: 'Nenhum agendamento aguardando confirmação',
                  onAppointmentTap: _openDetail,
                  onCancel: _cancel,
                  onRebook: _rebook,
                  onAcceptReschedule: _acceptRescheduleHandler,
                  onRefuseReschedule: _refuseRescheduleHandler,
                  enableSwipeToCancel: true,
                ),
                const SizedBox(height: 24),
                _ClientSection(
                  title: 'Agendamentos confirmados',
                  icon: Icons.check_circle_outline,
                  color: AppColors.success(context),
                  appointments: confirmed,
                  emptyMessage: 'Nenhum agendamento confirmado',
                  onAppointmentTap: _openDetail,
                  onCancel: _cancel,
                  onRebook: _rebook,
                ),
                const SizedBox(height: 24),
                _ClientSection(
                  title: 'Concluídos',
                  icon: Icons.done_all,
                  color: AppColors.mutedForeground(context),
                  appointments: completed,
                  emptyMessage: 'Nenhum agendamento concluído',
                  onAppointmentTap: _openDetail,
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openDetail(ClientAppointmentDisplay display) {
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
      if (mounted) _load();
      widget.onRefreshNeeded?.call();
    });
  }

  Future<void> _cancel(String appointmentId) async {
    await _cancelAppointment(appointmentId);
    if (mounted) _load();
    widget.onRefreshNeeded?.call();
  }

  Future<void> _acceptRescheduleHandler(ClientAppointmentDisplay display) async {
    final a = display.appointment;
    if (a.status != AppointmentStatus.rescheduleRequested || a.proposedStart == null) return;
    try {
      await _acceptReschedule(a);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Reagendamento confirmado!')),
        );
        _load();
      }
      widget.onRefreshNeeded?.call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<void> _refuseRescheduleHandler(ClientAppointmentDisplay display) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recusar reagendamento?'),
        content: const Text(
          'O agendamento será cancelado e o horário ficará livre.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Voltar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Sim, recusar', style: TextStyle(color: AppColors.error(ctx))),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _cancel(display.appointment.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Agendamento cancelado. Horário liberado.')),
        );
      }
    }
  }

  void _rebook(ClientAppointmentDisplay display) {
    final a = display.appointment;
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => CreateAppointmentPage(
          initialDate: a.scheduledStart,
          initialProfessionalId: a.professionalId,
        ),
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
      if (mounted) _load();
      widget.onRefreshNeeded?.call();
    });
  }
}

class _ClientSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final List<ClientAppointmentDisplay> appointments;
  final String emptyMessage;
  final void Function(ClientAppointmentDisplay)? onAppointmentTap;
  final Future<void> Function(String appointmentId)? onCancel;
  final void Function(ClientAppointmentDisplay)? onRebook;
  final void Function(ClientAppointmentDisplay)? onAcceptReschedule;
  final void Function(ClientAppointmentDisplay)? onRefuseReschedule;
  final bool enableSwipeToCancel;

  const _ClientSection({
    required this.title,
    required this.icon,
    required this.color,
    required this.appointments,
    required this.emptyMessage,
    this.onAppointmentTap,
    this.onCancel,
    this.onRebook,
    this.onAcceptReschedule,
    this.onRefuseReschedule,
    this.enableSwipeToCancel = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 22, color: color),
            const SizedBox(width: 8),
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (appointments.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border(context)),
            ),
            child: Text(
              emptyMessage,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.mutedForeground(context),
              ),
              textAlign: TextAlign.center,
            ),
          )
        else
          ...appointments.map((d) {
            final card = Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClientAppointmentCard(
                display: d,
                onTap: onAppointmentTap != null ? () => onAppointmentTap!(d) : null,
                onCancel: onCancel != null
                    ? () async {
                        await onCancel!(d.appointment.id);
                      }
                    : null,
                onRebook: onRebook != null ? () => onRebook!(d) : null,
                onAcceptReschedule: onAcceptReschedule != null ? () => onAcceptReschedule!(d) : null,
                onRefuseReschedule: onRefuseReschedule != null ? () => onRefuseReschedule!(d) : null,
              ),
            );
            if (enableSwipeToCancel && onCancel != null) {
              return Dismissible(
                key: ValueKey(d.appointment.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.error,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.delete_outline, color: Colors.white, size: 28),
                ),
                confirmDismiss: (_) async {
                  return await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Cancelar agendamento?'),
                      content: const Text('Tem certeza que deseja cancelar este agendamento?'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Não'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text('Sim', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                        ),
                      ],
                    ),
                  );
                },
                onDismissed: (_) => onCancel!(d.appointment.id),
                child: card,
              );
            }
            return card;
          }),
      ],
    );
  }
}

