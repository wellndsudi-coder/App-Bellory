import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/intl.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/storage/client_history_hidden_storage.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/modules/scheduling/domain/usecases/get_client_appointments_usecase.dart';
import 'package:bellory/modules/scheduling/domain/entities/appointment.dart';
import 'package:bellory/shared/widgets/app_card.dart';

class ClientHistoryPage extends StatefulWidget {
  const ClientHistoryPage({super.key});

  @override
  State<ClientHistoryPage> createState() => _ClientHistoryPageState();
}

class _ClientHistoryPageState extends State<ClientHistoryPage> {
  final _session = GetIt.I<TenantSession>();
  final _getAppointments = GetIt.I<GetClientAppointmentsUseCase>();
  final _hiddenStorage = GetIt.I<ClientHistoryHiddenStorage>();

  static const _loadTimeout = Duration(seconds: 15);

  late Future<List<Appointment>> _future;
  Set<String> _hiddenIds = {};

  @override
  void initState() {
    super.initState();
    _load();
    _hiddenStorage.getHiddenIds().then((set) {
      if (mounted) setState(() => _hiddenIds = set);
    });
  }

  Future<List<Appointment>> _loadFuture() async {
    if (_session.uid == null) return [];
    return _getAppointments(_session.uid!).timeout(
      _loadTimeout,
      onTimeout: () => throw TimeoutException('Demorou demais. Puxe para atualizar.'),
    );
  }

  void _load() {
    _future = _loadFuture();
  }

  List<Appointment> _pastAppointments(List<Appointment> all) {
    final now = DateTime.now();
    final past = all
        .where((a) =>
            a.scheduledStart.isBefore(now) ||
            a.status == AppointmentStatus.completed ||
            a.status == AppointmentStatus.cancelled ||
            a.status == AppointmentStatus.rejected ||
            a.status == AppointmentStatus.noShow)
        .where((a) => !_hiddenIds.contains(a.id))
        .toList();
    past.sort((a, b) => b.scheduledStart.compareTo(a.scheduledStart));
    return past;
  }

  Future<void> _clearHistory(List<Appointment> visiblePast) async {
    if (visiblePast.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Limpar histórico'),
        content: const Text(
          'Isso vai ocultar todos os agendamentos exibidos do seu histórico. Você pode puxar para atualizar a lista depois.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Limpar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ids = visiblePast.map((a) => a.id).toList();
    await _hiddenStorage.hideIds(ids);
    if (!mounted) return;
    setState(() => _hiddenIds = {..._hiddenIds, ...ids});
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Histórico limpo. Puxe para atualizar a lista.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        _load();
        final ids = await _hiddenStorage.getHiddenIds();
        if (mounted) setState(() => _hiddenIds = ids);
      },
      child: FutureBuilder<List<Appointment>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline, size: 64, color: AppColors.error(context)),
                    const SizedBox(height: 16),
                    Text(
                      snapshot.error.toString().replaceFirst('TimeoutException: ', ''),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: AppColors.mutedForeground(context),
                          ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: () {
                        _load();
                        setState(() {});
                      },
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tentar de novo'),
                    ),
                  ],
                ),
              ),
            );
          }

          final all = snapshot.data ?? [];
          final past = _pastAppointments(all);

          if (past.isEmpty) {
            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (past.isEmpty && all.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await _hiddenStorage.clearAll();
                          if (mounted) setState(() => _hiddenIds = {});
                        },
                        icon: const Icon(Icons.restore, size: 20),
                        label: const Text('Mostrar histórico oculto'),
                      ),
                    ),
                  ),
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.history, size: 64, color: AppColors.mutedForeground(context)),
                        const SizedBox(height: 16),
                        Text(
                          'Nenhum agendamento no histórico',
                          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                                color: AppColors.mutedForeground(context),
                              ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }

          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: () => _clearHistory(past),
                        icon: const Icon(Icons.delete_sweep, size: 20),
                        label: const Text('Limpar meu histórico'),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.all(16),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, index) {
                      final a = past[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    DateFormat('dd/MM/yyyy HH:mm').format(a.scheduledStart),
                                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                  _StatusChip(status: a.status),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Serviço agendado',
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                      color: AppColors.mutedForeground(context),
                                    ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    childCount: past.length,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final AppointmentStatus status;

  const _StatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final (label, color) = _labelAndColor(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  (String, Color) _labelAndColor(BuildContext context) {
    switch (status) {
      case AppointmentStatus.completed:
        return ('Concluído', AppColors.success(context));
      case AppointmentStatus.cancelled:
        return ('Cancelado', AppColors.mutedForeground(context));
      case AppointmentStatus.rejected:
        return ('Rejeitado', AppColors.error(context));
      case AppointmentStatus.noShow:
        return ('Não compareceu', AppColors.error(context));
      default:
        return ('Outro', AppColors.mutedForeground(context));
    }
  }
}

