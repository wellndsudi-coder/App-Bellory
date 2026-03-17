import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/intl.dart';

import 'package:bellory/core/auth/session_manager.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/utils/date_formatter.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/core/theme/app_theme.dart';
import 'package:bellory/modules/dashboard/domain/usecases/get_weekly_timegrid_usecase.dart' show GetWeeklyTimeGridUseCase, TimeGridBlock;
import 'package:bellory/modules/scheduling/domain/entities/appointment.dart';
import 'package:bellory/modules/scheduling/domain/entities/manual_block.dart';
import 'package:bellory/modules/scheduling/domain/repositories/scheduling_repository.dart';
import 'package:bellory/modules/scheduling/domain/usecases/cancel_appointment_usecase.dart';
import 'package:bellory/modules/scheduling/domain/usecases/complete_appointment_usecase.dart';
import 'package:bellory/modules/scheduling/domain/usecases/request_reschedule_usecase.dart';
import 'package:bellory/modules/scheduling/domain/usecases/approve_appointment_usecase.dart';
import 'package:bellory/modules/scheduling/domain/usecases/reject_appointment_usecase.dart';
import 'package:bellory/modules/scheduling/domain/usecases/get_manual_blocks_by_period_usecase.dart';
import 'package:bellory/modules/scheduling/domain/usecases/get_monthly_agenda_stats_usecase.dart' show GetMonthlyAgendaStatsUseCase, DayAgendaStats;
import 'package:bellory/shared/widgets/app_button.dart';
import 'package:bellory/modules/scheduling/presentation/widgets/agenda_create_appointment_sheet.dart';
import 'package:bellory/modules/professionals/presentation/pages/admin_team_list_page.dart';
import 'package:bellory/modules/booking_intelligence/presentation/widgets/professional_waiting_list_section.dart';
import 'package:bellory/modules/professionals/infra/datasources/professional_remote_datasource.dart';
import 'package:bellory/modules/availability/domain/usecases/get_professional_availability.dart';
import 'package:bellory/modules/availability/domain/entities/availability.dart';
import 'package:bellory/modules/availability/domain/repositories/availability_repository.dart';
import 'package:bellory/modules/scheduling/presentation/widgets/appointment_block.dart' show AppointmentDragPayload;
import 'package:bellory/modules/tenant/domain/entities/tenant_config.dart';
import 'package:bellory/modules/tenant/domain/usecases/get_tenant_config_usecase.dart';

class ProfessionalAgendaPage extends StatefulWidget {
  final bool isActive;
  /// When set (e.g. by admin viewing a professional's agenda), uses this instead of session.professionalId.
  final String? professionalIdOverride;
  /// Data inicial para exibir na agenda (ex: ao navegar de Agendamentos).
  final DateTime? initialDate;

  const ProfessionalAgendaPage({
    super.key,
    required this.isActive,
    this.professionalIdOverride,
    this.initialDate,
  });

  @override
  State<ProfessionalAgendaPage> createState() =>
      _ProfessionalAgendaPageState();
}

class _ProfessionalAgendaPageState
    extends State<ProfessionalAgendaPage> {

  final _session = GetIt.I<TenantSession>();
  final _timeGridUseCase =
  GetIt.I<GetWeeklyTimeGridUseCase>();
  final _availabilityUseCase =
  GetIt.I<GetProfessionalAvailability>();
  final _availabilityRepo = GetIt.I<AvailabilityRepository>();
  final _getTenantConfig = GetIt.I<GetTenantConfigUseCase>();

  final _schedulingRepo = GetIt.I<SchedulingRepository>();
  final _cancelUseCase = GetIt.I<CancelAppointmentUseCase>();
  final _completeUseCase = GetIt.I<CompleteAppointmentUseCase>();
  final _rescheduleUseCase = GetIt.I<RequestRescheduleUseCase>();
  final _approveUseCase = GetIt.I<ApproveAppointmentUseCase>();
  final _rejectUseCase = GetIt.I<RejectAppointmentUseCase>();
  final _getManualBlocksUseCase = GetIt.I<GetManualBlocksByPeriodUseCase>();
  final _getMonthlyStatsUseCase = GetIt.I<GetMonthlyAgendaStatsUseCase>();
  final _professionalRemote = GetIt.I<ProfessionalRemoteDataSource>();
  final _sessionManager = GetIt.I<SessionManager>();
  DateTime selectedDate = DateTime.now();
  Map<DateTime, DayAgendaStats>? _monthlyStats;
  final _agendaColumnKey = GlobalKey();
  final _scrollController = ScrollController();

  /// Mesmo padrão da agenda admin: _load() com call(), sem stream (funciona na web)
  bool _agendaLoading = true;
  Availability? _agendaAvailability;
  List<TimeGridBlock> _agendaBlocks = [];
  List<ManualBlock> _agendaManualBlocks = [];
  /// Horário do salão para o dia (para grade de horas)
  int? _tenantGridMin;
  int? _tenantGridMax;

  /// Preview ao arrastar: posição onde o bloco será solto
  int? _dragPreviewStartMinutes;
  int? _dragPreviewDurationMinutes;

  /// 0 = Dia, 1 = Semana, 2 = Mês
  int _viewMode = 0;

  @override
  void initState() {
    super.initState();
    _loadAgenda();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(
      covariant ProfessionalAgendaPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.isActive && !oldWidget.isActive) {
      _loadAgenda();
      if (widget.initialDate != null) {
        selectedDate = DateTime(
          widget.initialDate!.year,
          widget.initialDate!.month,
          widget.initialDate!.day,
        );
      }
      setState(() {});
    }
    if (widget.initialDate != null &&
        (oldWidget.initialDate == null ||
            !DateUtils.isSameDay(oldWidget.initialDate!, widget.initialDate!))) {
      selectedDate = DateTime(
        widget.initialDate!.year,
        widget.initialDate!.month,
        widget.initialDate!.day,
      );
      setState(() {});
    }
  }

  String? get _effectiveProfessionalId =>
      widget.professionalIdOverride ?? _session.professionalId;

  /// Resolve professionalId (com retry para web/Firebase quando sessão demora a hidratar)
  Future<String?> _resolveProfessionalId() async {
    var professionalId = _effectiveProfessionalId;
    if (professionalId != null) return professionalId;
    if (_session.uid == null) return null;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) await Future.delayed(Duration(milliseconds: 300 * attempt));
      final prof = await _professionalRemote.getProfessionalByUid(_session.uid!);
      if (prof != null && prof['id'] != null) {
        professionalId = prof['id'] as String;
        _session.setProfessionalId(professionalId);
        return professionalId;
      }
    }
    return null;
  }

  /// Igual à agenda admin: usa call() direto, sem stream (funciona na web).
  Future<void> _loadAgenda() async {
    if (_session.tenantId == null) {
      await _sessionManager.validateSessionForWeb();
    }
    final professionalId = await _resolveProfessionalId();
    if (professionalId == null) {
      if (mounted) setState(() {
        _agendaLoading = false;
        _agendaAvailability = null;
        _agendaBlocks = [];
        _agendaManualBlocks = [];
        _tenantGridMin = null;
        _tenantGridMax = null;
      });
      return;
    }

    if (mounted) setState(() => _agendaLoading = true);
    try {
      final daysSinceSunday = selectedDate.weekday == 7 ? 0 : selectedDate.weekday;
      final weekStart = selectedDate.subtract(Duration(days: daysSinceSunday));

      final dailyOverride = await _availabilityRepo.getDailyOverride(
        professionalId: professionalId,
        date: selectedDate,
      );
      Availability? todayAvailability;

      if (dailyOverride != null && dailyOverride.shifts.isNotEmpty) {
        todayAvailability = Availability(
          id: dailyOverride.id,
          professionalId: dailyOverride.professionalId,
          weekday: selectedDate.weekday,
          isActive: true,
          shifts: dailyOverride.shifts,
          slotIntervalMinutes: dailyOverride.slotIntervalMinutes,
          breakTimes: const [],
        );
      }
      if (todayAvailability == null) {
        final list = await _availabilityUseCase(professionalId);
        final byWeekday = {for (final a in list) a.weekday: a};
        todayAvailability = byWeekday[selectedDate.weekday];
      }
      if (todayAvailability == null || !todayAvailability.isActive || todayAvailability.shifts.isEmpty) {
        final tenantId = _session.tenantId;
        if (tenantId != null) {
          final config = await _getTenantConfig(tenantId);
          todayAvailability ??= _availabilityFromTenantConfig(config, selectedDate.weekday);
        }
      }

      final manualBlocks = await _getManualBlocksUseCase(
        professionalId: professionalId,
        start: weekStart,
        end: weekStart.add(const Duration(days: 7)),
      );

      int? tenantGridMin;
      int? tenantGridMax;
      final tenantId = _session.tenantId;
      if (tenantId != null) {
        final config = await _getTenantConfig(tenantId);
        var ranges = config.getOpeningRangesMinutes(selectedDate.weekday);
        if (ranges.isEmpty) {
          int? gMin;
          int? gMax;
          for (var wd = 1; wd <= 7; wd++) {
            final r = config.getOpeningRangesMinutes(wd);
            if (r.isNotEmpty) {
              final mn = r.map((x) => x.start).reduce((a, b) => a < b ? a : b);
              final mx = r.map((x) => x.end).reduce((a, b) => a > b ? a : b);
              gMin = gMin == null ? mn : (mn < gMin ? mn : gMin);
              gMax = gMax == null ? mx : (mx > gMax ? mx : gMax);
            }
          }
          tenantGridMin = gMin;
          tenantGridMax = gMax;
        } else {
          tenantGridMin = ranges.map((r) => r.start).reduce((a, b) => a < b ? a : b);
          tenantGridMax = ranges.map((r) => r.end).reduce((a, b) => a > b ? a : b);
        }
      }

      // Igual ao admin: call() direto no servidor (sem stream)
      final allBlocks = await _timeGridUseCase(
        professionalId: professionalId,
        referenceDate: selectedDate,
        tenantId: _session.tenantId,
      );
      final blocksForDay = allBlocks.where((b) => b.weekday == selectedDate.weekday).toList();

      if (mounted) {
        setState(() {
          _agendaLoading = false;
          _agendaAvailability = todayAvailability;
          _agendaBlocks = blocksForDay;
          _agendaManualBlocks = manualBlocks;
          _tenantGridMin = tenantGridMin;
          _tenantGridMax = tenantGridMax;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _agendaLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar agenda: ${e.toString()}')),
        );
      }
    }
  }

  Widget _buildAgendaBody({
    required Availability? availability,
    required List<TimeGridBlock> blocks,
    required List<ManualBlock> manualBlocks,
    int? tenantGridMin,
    int? tenantGridMax,
  }) {
    final hasValidAvailability = availability != null &&
        availability.isActive &&
        availability.shifts.isNotEmpty;

    int minStart;
    int maxEnd;
    List<TimeRange> breaks;

    // Usar horário do salão como base; expandir com disponibilidade do profissional e blocos
    int availMin = tenantGridMin ?? 7 * 60;
    int availMax = tenantGridMax ?? 20 * 60;
    if (hasValidAvailability) {
      final shifts = availability.shifts;
      final profMin = shifts.map((s) => s.startMinutes).reduce((a, b) => a < b ? a : b);
      final profMax = shifts.map((s) => s.endMinutes).reduce((a, b) => a > b ? a : b);
      availMin = (tenantGridMin != null && tenantGridMin < profMin) ? tenantGridMin : profMin;
      availMax = (tenantGridMax != null && tenantGridMax > profMax) ? tenantGridMax : profMax;
      breaks = availability.breakTimes;
    } else {
      breaks = [];
    }

    int blockMin = 24 * 60;
    int blockMax = 0;
    for (final b in blocks) {
      final start = b.startMinutes;
      final end = start + b.durationMinutes;
      if (start < blockMin) blockMin = start;
      if (end > blockMax) blockMax = end;
    }
    final manualOnDay = manualBlocks.where((m) => _hasManualBlockOnDate(m, selectedDate)).toList();
    final dayStart = DateTime(selectedDate.year, selectedDate.month, selectedDate.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    for (final b in manualOnDay) {
      final blockStart = b.start.isBefore(dayStart) ? dayStart : b.start;
      final blockEnd = b.end.isAfter(dayEnd) ? dayEnd : b.end;
      final startMin = blockStart.hour * 60 + blockStart.minute;
      final endMin = blockEnd.hour * 60 + blockEnd.minute;
      if (startMin < blockMin) blockMin = startMin;
      if (endMin > blockMax) blockMax = endMin;
    }

    if (!hasValidAvailability && blocks.isEmpty && manualOnDay.isEmpty) {
      return const Center(
        child: Text(
          "Você não atende neste dia.",
          style: TextStyle(fontSize: 16),
        ),
      );
    }

    const margin = 60;
    if (blockMax > blockMin) {
      final rangeMin = (blockMin - margin).clamp(0, 24 * 60);
      final rangeMax = (blockMax + margin).clamp(0, 24 * 60);
      minStart = rangeMin < availMin ? rangeMin : availMin;
      maxEnd = rangeMax > availMax ? rangeMax : availMax;
      if (maxEnd - minStart < 120) {
        maxEnd = (minStart + 120).clamp(0, 24 * 60);
      }
    } else {
      minStart = availMin.clamp(0, 24 * 60);
      maxEnd = availMax.clamp(0, 24 * 60);
    }

    if (maxEnd <= minStart) {
      minStart = 7 * 60;
      maxEnd = 20 * 60;
    }
    final totalMinutes = (maxEnd - minStart).clamp(60, 24 * 60);
    const int slotIntervalMinutes = 30;
    final slotCount = (totalMinutes / slotIntervalMinutes).ceil();
    // Altura mínima do card (25 min = 70px). Se o conteúdo (ex.: anotações) precisar de mais espaço, a escala aumenta e a barra acompanha.
    const double kMinCardHeight = 70.0;
    const int kReferenceDurationMinutes = 25;
    double pixelsPerMinute = kMinCardHeight / kReferenceDurationMinutes;
    for (final block in blocks) {
      final minContentHeight = _minContentHeightForBlock(block);
      final blockHeightFromScale = block.durationMinutes * pixelsPerMinute;
      if (minContentHeight > blockHeightFromScale && block.durationMinutes > 0) {
        final required = minContentHeight / block.durationMinutes;
        if (required > pixelsPerMinute) pixelsPerMinute = required;
      }
    }
    final double totalHeight = totalMinutes * pixelsPerMinute;
    final double effectiveSlotHeight = slotIntervalMinutes * pixelsPerMinute;
    // Garantir que coluna de horários e grade tenham exatamente totalHeight (último slot menor se totalMinutes não for múltiplo de 30)
    final double lastSlotHeight = totalHeight - (slotCount - 1) * effectiveSlotHeight;
    double slotHeightAt(int index) =>
        index < slotCount - 1 ? effectiveSlotHeight : lastSlotHeight;

    return SizedBox(
      height: totalHeight,
      child: Row(
            children: [
              SizedBox(
                width: 52,
                child: Column(
                  children: List.generate(
                    slotCount,
                    (index) {
                      final minutes = minStart + (index * slotIntervalMinutes);
                      final hour = minutes ~/ 60;
                      final minute = minutes % 60;
                      return SizedBox(
                        height: slotHeightAt(index),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Text(
                            "${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}",
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.mutedForeground(context),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              Expanded(
                child: DragTarget<AppointmentDragPayload>(
                  onMove: (details) {
                    final payload = details.data;
                    final box = _agendaColumnKey.currentContext?.findRenderObject() as RenderBox?;
                    if (box == null) return;
                    final local = box.globalToLocal(details.offset);
                    final dy = local.dy;
                    final totalMinutesD = totalMinutes.toDouble();
                    if (totalHeight <= 0 || totalMinutesD <= 0) return;
                    final minutesPerPx = totalMinutesD / totalHeight;
                    int newStartMinutes = (minStart + (dy * minutesPerPx).round())
                        .clamp(minStart, 24 * 60 - payload.durationMinutes).toInt();
                    const snap = 15;
                    newStartMinutes = (newStartMinutes / snap).round() * snap;
                    setState(() {
                      _dragPreviewStartMinutes = newStartMinutes;
                      _dragPreviewDurationMinutes = payload.durationMinutes;
                    });
                  },
                  onLeave: (_) {
                    setState(() {
                      _dragPreviewStartMinutes = null;
                      _dragPreviewDurationMinutes = null;
                    });
                  },
                  onAcceptWithDetails: (details) async {
                    setState(() {
                      _dragPreviewStartMinutes = null;
                      _dragPreviewDurationMinutes = null;
                    });
                    final payload = details.data;
                    final box = _agendaColumnKey.currentContext?.findRenderObject() as RenderBox?;
                    if (box == null) return;
                    final local = box.globalToLocal(details.offset);
                    final dy = local.dy;
                    final totalMinutesD = totalMinutes.toDouble();
                    if (totalHeight <= 0 || totalMinutesD <= 0) return;
                    final minutesPerPx = totalMinutesD / totalHeight;
                    int newStartMinutes = (minStart + (dy * minutesPerPx).round())
                        .clamp(minStart, 24 * 60 - payload.durationMinutes).toInt();
                    const snap = 15;
                    newStartMinutes = (newStartMinutes / snap).round() * snap;
                    final newStart = DateTime(
                      selectedDate.year,
                      selectedDate.month,
                      selectedDate.day,
                      newStartMinutes ~/ 60,
                      newStartMinutes % 60,
                    );
                    final newEnd = newStart.add(Duration(minutes: payload.durationMinutes));
                    final appointment = await _schedulingRepo.getById(payload.appointmentId);
                    if (!mounted || appointment == null) return;
                    final oldStart = appointment.scheduledStart;
                    final defaultMessage =
                        'Seu horário de ${AppDateFormatter.friendlyDateAndTime(oldStart)} foi alterado para ${AppDateFormatter.friendlyDateAndTime(newStart)}. Por favor confirme sua disponibilidade.';
                    final message = await showDialog<String>(
                      context: context,
                      barrierDismissible: false,
                      builder: (ctx) {
                        final controller = TextEditingController(text: defaultMessage);
                        return AlertDialog(
                          title: const Text('Solicitar reagendamento'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'O cliente será notificado. Mensagem:',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: AppColors.mutedForeground(ctx),
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: controller,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ],
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Cancelar'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
                              child: const Text('Confirmar'),
                            ),
                          ],
                        );
                      },
                    );
                    if (!mounted || message == null) return;
                    try {
                      await _rescheduleUseCase(
                        appointment: appointment,
                        newStart: newStart,
                        newEnd: newEnd,
                        message: message.isEmpty ? null : message,
                      );
                      if (mounted) {
                        _loadAgenda();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Reagendamento solicitado! O cliente será notificado.')),
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(e.toString())),
                        );
                      }
                    }
                  },
                  builder: (context, candidateData, rejectedData) {
                    return Stack(
                      key: _agendaColumnKey,
                      children: [
                        if (_dragPreviewStartMinutes != null &&
                            _dragPreviewDurationMinutes != null) ...[
                          Positioned(
                            top: (_dragPreviewStartMinutes! - minStart) * pixelsPerMinute,
                            left: 8,
                            right: 8,
                            height: _dragPreviewDurationMinutes! * pixelsPerMinute,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.primary(context).withOpacity(0.25),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppColors.primary(context).withOpacity(0.7),
                                  width: 2,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '${(_dragPreviewStartMinutes! ~/ 60).toString().padLeft(2, '0')}:${(_dragPreviewStartMinutes! % 60).toString().padLeft(2, '0')} - ${((_dragPreviewStartMinutes! + _dragPreviewDurationMinutes!) ~/ 60).toString().padLeft(2, '0')}:${((_dragPreviewStartMinutes! + _dragPreviewDurationMinutes!) % 60).toString().padLeft(2, '0')}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary(context),
                                ),
                              ),
                            ),
                          ),
                        ],
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.translucent,
                            onTapUp: (details) {
                              final professionalId = _effectiveProfessionalId;
                              if (professionalId == null) return;
                              final dy = details.localPosition.dy;
                              if (dy < 0 || dy > totalHeight) return;
                              final totalMinutesD = totalMinutes.toDouble();
                              if (totalMinutesD <= 0) return;
                              final startMinutes = (minStart + (dy / totalHeight) * totalMinutesD).round();
                              const snap = 15;
                              final snapped = (startMinutes / snap).round() * snap;
                              final slot = DateTime(
                                selectedDate.year,
                                selectedDate.month,
                                selectedDate.day,
                                snapped ~/ 60,
                                snapped % 60,
                              );
                              _showSelectClientAndCreate(selectedDate, slot);
                            },
                          ),
                        ),
                        Column(
                          children: List.generate(
                            slotCount,
                            (index) {
                              final slotStartMinutes = minStart + index * slotIntervalMinutes;
                              final isFullHour = slotStartMinutes % 60 == 0;
                              return Container(
                                height: slotHeightAt(index),
                                decoration: BoxDecoration(
                                  border: isFullHour
                                      ? Border(
                                          top: BorderSide(
                                            color: AppColors.border(context),
                                            width: 0.5,
                                          ),
                                        )
                                      : null,
                                ),
                              );
                            },
                          ),
                        ),
                        ...breaks.map((b) {
                          final top = (b.startMinutes - minStart) * pixelsPerMinute;
                          final height = (b.endMinutes - b.startMinutes) * pixelsPerMinute;
                          return Positioned(
                            top: top,
                            left: 8,
                            right: 8,
                            height: height,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.mutedForeground(context).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: AppColors.mutedForeground(context).withValues(alpha: 0.3)),
                              ),
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Intervalo',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textPrimary(context),
                                  fontWeight: FontWeight.w500,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          );
                        }),
                        ..._manualBlocksForDay(manualBlocks, selectedDate, minStart, totalMinutes, totalHeight),
                        ...blocks.map((block) {
                          final top = (block.startMinutes - minStart) * pixelsPerMinute;
                          final blockHeight = block.durationMinutes * pixelsPerMinute;
                          return Positioned(
                            top: top,
                            left: 4,
                            right: 4,
                            height: blockHeight,
                            child: GestureDetector(
                              onTap: () => _showDetails(block),
                              child: _blockChip(block),
                            ),
                          );
                        }),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
  }

  /// Cria Availability a partir dos horários do salão quando o profissional não tem disponibilidade.
  static Availability? _availabilityFromTenantConfig(TenantConfig config, int weekday) {
    if (!config.isOpenOnWeekday(weekday)) return null;
    final ranges = config.getOpeningRangesMinutes(weekday);
    if (ranges.isEmpty) return null;
    final shifts = ranges
        .map((r) => TimeRange(startMinutes: r.start, endMinutes: r.end))
        .toList();
    return Availability(
      id: 'tenant-fallback',
      professionalId: '',
      weekday: weekday,
      isActive: true,
      shifts: shifts,
      slotIntervalMinutes: 30,
      breakTimes: const [],
    );
  }

  void _onDaySelected(DateTime day) {
    setState(() => selectedDate = day);
    _loadAgenda();
  }

  Future<void> _loadMonthlyStats() async {
    final professionalId = _session.professionalId;
    if (professionalId == null) return;
    try {
      final stats = await _getMonthlyStatsUseCase(
        professionalId: professionalId,
        year: selectedDate.year,
        month: selectedDate.month,
      );
      if (mounted) setState(() => _monthlyStats = stats);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao carregar estatísticas: ${e.toString()}')),
        );
      }
    }
  }

  void _goToPreviousWeek() {
    setState(() {
      selectedDate = selectedDate.subtract(const Duration(days: 7));
    });
    _loadAgenda();
  }

  void _goToNextWeek() {
    setState(() {
      selectedDate = selectedDate.add(const Duration(days: 7));
    });
    _loadAgenda();
  }

  void _goToPreviousMonth() {
    setState(() {
      final d = selectedDate;
      selectedDate = DateTime(d.year, d.month - 1, d.day.clamp(1, 28));
    });
    _loadMonthlyStats();
    _loadAgenda();
  }

  void _goToNextMonth() {
    setState(() {
      final d = selectedDate;
      selectedDate = DateTime(d.year, d.month + 1, d.day.clamp(1, 28));
    });
    _loadMonthlyStats();
    _loadAgenda();
  }

  /// Semana começa no domingo (para seletor de dias e calendário mensal)
  DateTime _weekStart(DateTime date) {
    final daysSinceSunday = date.weekday == 7 ? 0 : date.weekday;
    return date.subtract(Duration(days: daysSinceSunday));
  }

  static const _dayLabels = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];

  Widget _buildMonthCalendar(DateTime weekStart) {
    final monthStart = DateTime(selectedDate.year, selectedDate.month, 1);
    final calendarStart = _weekStart(monthStart);
    final lastDay = DateTime(selectedDate.year, selectedDate.month + 1, 0);
    final weeks = ((lastDay.difference(calendarStart).inDays + 1) / 7).ceil().clamp(4, 6);

    const colWidth = FlexColumnWidth(1);

    return Container(
      color: AppColors.card(context),
      padding: const EdgeInsets.all(12),
      child: Table(
        columnWidths: {for (var i = 0; i < 7; i++) i: colWidth},
        children: [
          TableRow(
            children: List.generate(7, (i) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Center(
                child: Text(
                  _dayLabels[i],
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.mutedForeground(context),
                  ),
                ),
              ),
            )),
          ),
          ...List.generate(weeks, (weekIndex) {
            return TableRow(
              children: List.generate(7, (dayIndex) {
                final day = calendarStart.add(
                  Duration(days: weekIndex * 7 + dayIndex),
                );
                final isCurrentMonth = day.month == selectedDate.month;
                final isSelected = DateUtils.isSameDay(day, selectedDate);
                final isToday = DateUtils.isSameDay(day, DateTime.now());
                final dateOnly = DateTime(day.year, day.month, day.day);
                final stats = _monthlyStats?[dateOnly];

                return GestureDetector(
                  onTap: () => _onDaySelected(day),
                  child: Container(
                    margin: const EdgeInsets.all(4),
                    height: 48,
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.primary(context) : null,
                      borderRadius: BorderRadius.circular(8),
                      border: isToday ? Border.all(color: AppColors.primary(context), width: 2) : null,
                    ),
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          day.day.toString(),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                            color: isSelected
                                ? AppColors.card(context)
                                : isCurrentMonth
                                    ? AppColors.textPrimary(context)
                                    : AppColors.mutedForeground(context),
                          ),
                        ),
                        if (stats != null && stats.capacityMinutes > 0)
                          Text(
                            '${stats.appointmentCount} • ${(stats.occupancyPct).toStringAsFixed(0)}%',
                            style: TextStyle(
                              fontSize: 9,
                              color: isSelected ? AppColors.card(context) : AppColors.mutedForeground(context),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }),
            );
          }),
        ],
      ),
    );
  }

  Color _colorForBlockStatus(AppointmentStatus status) {
    switch (status) {
      case AppointmentStatus.completed:
        return AppColors.success(context);
      case AppointmentStatus.approved:
        return AppColors.primary(context);
      case AppointmentStatus.pending:
      case AppointmentStatus.rescheduleRequested:
        return AppColors.warning(context);
      case AppointmentStatus.cancelled:
      case AppointmentStatus.rejected:
        return AppColors.error(context);
      case AppointmentStatus.noShow:
      case AppointmentStatus.waitingList:
        return AppColors.mutedForeground(context);
    }
  }

  /// Estima a altura mínima necessária para o conteúdo do card (status, cliente, serviço, anotações).
  static double _minContentHeightForBlock(TimeGridBlock block) {
    const padding = 12.0;
    const lineHeight = 14.0;
    const spacing = 4.0;
    // Status+horário, cliente, serviço
    double h = padding + (lineHeight * 3) + (spacing * 2);
    if (block.notes != null && block.notes!.isNotEmpty) {
      h += spacing + lineHeight; // ícone + primeira linha
      // ~12 caracteres por linha (conservador) + margem para evitar overflow
      final lines = (block.notes!.length / 12).ceil().clamp(1, 20);
      h += lines * lineHeight + 20; // +20px margem de segurança
    }
    h += padding;
    return h;
  }

  Widget _blockChip(TimeGridBlock block) {
    final Color color = _colorForBlockStatus(block.status);
    final textColor = AppColors.textPrimary(context);
    final startH = block.startMinutes ~/ 60;
    final startM = block.startMinutes % 60;
    final endMinutes = block.startMinutes + block.durationMinutes;
    final endH = endMinutes ~/ 60;
    final endM = endMinutes % 60;
    final timeStr =
        '${startH.toString().padLeft(2, '0')}:${startM.toString().padLeft(2, '0')} - '
        '${endH.toString().padLeft(2, '0')}:${endM.toString().padLeft(2, '0')}';
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.access_time_rounded, size: 10, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${block.statusLabel} • $timeStr',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color),
                  softWrap: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.person_outline_rounded, size: 10, color: textColor),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  block.clientLabel.isNotEmpty ? block.clientLabel : 'Cliente',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11, color: textColor),
                  softWrap: true,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.settings_outlined, size: 10, color: textColor),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  block.serviceLabel.isNotEmpty ? block.serviceLabel : 'Serviço',
                  style: TextStyle(fontSize: 10, color: textColor),
                  softWrap: true,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          ),
          if (block.notes != null && block.notes!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.note_outlined, size: 10, color: AppColors.mutedForeground(context)),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    block.notes!,
                    style: TextStyle(fontSize: 10, fontStyle: FontStyle.italic, color: AppColors.mutedForeground(context)),
                    softWrap: true,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Retorna true se o bloco manual cobre (ou cruza) o dia.
  static bool _hasManualBlockOnDate(ManualBlock b, DateTime day) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    return !(b.end.isBefore(dayStart) || b.start.isAfter(dayEnd));
  }

  List<Widget> _manualBlocksForDay(
    List<ManualBlock> manualBlocks,
    DateTime day,
    int minStart,
    int totalMinutes,
    double totalHeight,
  ) {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final int maxEnd = minStart + totalMinutes;
    final list = <Widget>[];
    for (final b in manualBlocks) {
      if (b.end.isBefore(dayStart) || b.start.isAfter(dayEnd)) continue;
      final blockStart = b.start.isBefore(dayStart) ? dayStart : b.start;
      final blockEnd = b.end.isAfter(dayEnd) ? dayEnd : b.end;
      final startMinutes = blockStart.hour * 60 + blockStart.minute;
      final endMinutes = blockEnd.hour * 60 + blockEnd.minute;
      if (endMinutes <= minStart || startMinutes >= maxEnd) continue;
      final top = ((startMinutes - minStart) / totalMinutes) * totalHeight;
      final height = ((endMinutes - startMinutes) / totalMinutes) * totalHeight;
      list.add(
        Positioned(
          top: top,
          left: 8,
          right: 8,
          height: height,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.warning(context).withOpacity(0.25),
              borderRadius: BorderRadius.circular(AppTheme.borderRadiusSm),
              border: Border.all(color: AppColors.warning(context)),
            ),
            alignment: Alignment.centerLeft,
            child: Text(
              b.label,
              style: TextStyle(fontSize: 11, color: AppColors.textPrimary(context)),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    }
    return list;
  }

  void _onAddAppointment() {
    final profId = _effectiveProfessionalId;
    if (profId == null) return;
    final slot = DateTime(selectedDate.year, selectedDate.month, selectedDate.day, 9, 0);
    _showSelectClientAndCreate(selectedDate, slot);
  }

  @override
  Widget build(BuildContext context) {
    final weekStart = _weekStart(selectedDate);

    return Stack(
      children: [
        Container(
          color: AppColors.background(context),
          child: SafeArea(
            child: RefreshIndicator(
              onRefresh: _loadAgenda,
              child: CustomScrollView(
                controller: _scrollController,
          slivers: [
            /// Seletor Dia / Semana / Mês
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    _ViewChip(
                      label: 'Hoje',
                      selected: DateUtils.isSameDay(selectedDate, DateTime.now()),
                      onTap: () {
                        setState(() => selectedDate = DateTime.now());
                        _loadAgenda();
                      },
                    ),
                    const SizedBox(width: 8),
                    _ViewChip(
                      label: 'Semana',
                      selected: _viewMode == 1,
                      onTap: () => setState(() => _viewMode = 1),
                    ),
                    const SizedBox(width: 8),
                _ViewChip(
                  label: 'Mês',
                  selected: _viewMode == 2,
                  onTap: () {
                    setState(() => _viewMode = 2);
                    _loadMonthlyStats();
                  },
                ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.people),
                      tooltip: 'Gerenciar equipe',
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const AdminTeamListPage(),
                          ),
                        ).then((_) {
                          if (mounted) setState(() {});
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
            /// Navegação mês + seta
            SliverToBoxAdapter(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                color: AppColors.card(context),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: _viewMode == 2 ? _goToPreviousMonth : _goToPreviousWeek,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                    ),
                    Text(
                      DateFormat.yMMMM('pt_BR').format(selectedDate),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary(context),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: _viewMode == 2 ? _goToNextMonth : _goToNextWeek,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                    ),
                  ],
                ),
              ),
            ),
            /// Semana: 7 dias fixos (Dom–Sáb) | Dia: scroll de dias | Mês: calendário
            if (_viewMode == 2) ...[
              SliverToBoxAdapter(
                child: _buildMonthCalendar(weekStart),
              ),
            ] else if (_viewMode == 1) ...[
              SliverToBoxAdapter(
                child: Container(
                  color: AppColors.card(context),
                  height: 72,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: List.generate(7, (index) {
                      final day = weekStart.add(Duration(days: index));
                      final isSelected = DateUtils.isSameDay(day, selectedDate);
                      final dayLabel = _dayLabels[index];
                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _onDaySelected(day),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                dayLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                  color: isSelected ? AppColors.primary(context) : AppColors.mutedForeground(context),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: isSelected ? AppColors.primary(context) : Colors.transparent,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  day.day.toString(),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isSelected ? AppColors.card(context) : AppColors.textPrimary(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ] else ...[
              SliverToBoxAdapter(
                child: Container(
                  color: AppColors.card(context),
                  height: 72,
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: List.generate(7, (index) {
                      final day = weekStart.add(Duration(days: index));
                      final isSelected = DateUtils.isSameDay(day, selectedDate);
                      final dayLabel = _dayLabels[index];
                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _onDaySelected(day),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                dayLabel,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                                  color: isSelected ? AppColors.primary(context) : AppColors.mutedForeground(context),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: isSelected ? AppColors.primary(context) : Colors.transparent,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  day.day.toString(),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isSelected ? AppColors.card(context) : AppColors.textPrimary(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ],

            if (_effectiveProfessionalId != null)
              SliverToBoxAdapter(
                child: ProfessionalWaitingListSection(
                  professionalId: _effectiveProfessionalId!,
                  date: selectedDate,
                  tenantId: _session.tenantId,
                ),
              ),

            /// CORPO - agenda como sliver para scroll único (rola corretamente no APK)
            SliverToBoxAdapter(
              child: _agendaLoading
                  ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
                  : _buildAgendaBody(
                      availability: _agendaAvailability,
                      blocks: _agendaBlocks,
                      manualBlocks: _agendaManualBlocks,
                      tenantGridMin: _tenantGridMin,
                      tenantGridMax: _tenantGridMax,
                    ),
            ),
          ],
        ),
      ),
    ),
    ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton(
            onPressed: _onAddAppointment,
            backgroundColor: AppColors.primary(context),
            child: Icon(Icons.add, color: Theme.of(context).colorScheme.onPrimary),
          ),
        ),
      ],
    );
  }

  Future<void> _showSelectClientAndCreate(DateTime date, DateTime slot) async {
    final profId = _effectiveProfessionalId;
    if (profId == null) return;

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => AgendaCreateAppointmentSheet(
        date: date,
        slot: slot,
        professionalId: profId,
        onSuccess: () {
          _loadAgenda();
          setState(() {});
        },
      ),
    );

    if (result == true && mounted) {
      _loadAgenda();
      setState(() {});
    }
  }

  void _showDetails(TimeGridBlock block) async {
    final appointment = await _schedulingRepo.getById(block.appointmentId);
    if (!mounted || appointment == null) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
        builder: (ctx) => _AppointmentDetailSheet(
        block: block,
        appointment: appointment,
        onReschedule: () async {
          if (!ctx.mounted) return;
          Navigator.pop(ctx);
          final date = await showDatePicker(
            context: context,
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 365)),
            initialDate: appointment.scheduledStart,
          );
          if (!mounted || date == null) return;
          final time = await showTimePicker(
            context: context,
            initialTime: TimeOfDay.fromDateTime(appointment.scheduledStart),
          );
          if (!mounted || time == null) return;
          final newStart = DateTime(date.year, date.month, date.day, time.hour, time.minute);
          final newEnd = newStart.add(Duration(minutes: appointment.finalDuration));
          final oldStart = appointment.scheduledStart;
          final defaultMessage =
              'Seu horário de ${AppDateFormatter.friendlyDateAndTime(oldStart)} foi alterado para ${AppDateFormatter.friendlyDateAndTime(newStart)}. Por favor confirme sua disponibilidade.';
          final message = await showDialog<String>(
            context: context,
            builder: (c) {
              final controller = TextEditingController(text: defaultMessage);
              return AlertDialog(
                title: const Text('Solicitar reagendamento'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'O cliente será notificado. Mensagem:',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.mutedForeground(c),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Cancelar'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(c, controller.text.trim()),
                    child: const Text('Confirmar'),
                  ),
                ],
              );
            },
          );
          if (!mounted || message == null) return;
          try {
            await _rescheduleUseCase(
              appointment: appointment,
              newStart: newStart,
              newEnd: newEnd,
              message: message.isEmpty ? null : message,
            );
            _loadAgenda();
            setState(() {});
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Reagendamento solicitado! O cliente será notificado e poderá aceitar ou recusar.',
                  ),
                ),
              );
            }
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
            }
          }
        },
        onComplete: () async {
          try {
            await _completeUseCase(appointment);
            if (ctx.mounted) Navigator.pop(ctx);
            _loadAgenda();
            setState(() {});
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Serviço concluído!')),
              );
            }
          } catch (e) {
            if (ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString())));
            }
          }
        },
        onCancel: () async {
          final confirm = await showDialog<bool>(
            context: ctx,
            builder: (c) => AlertDialog(
              title: const Text('Cancelar agendamento?'),
              content: const Text('O horário ficará livre. Tem certeza?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Não'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: Text('Sim', style: TextStyle(color: AppColors.error(c))),
                ),
              ],
            ),
          );
          if (confirm != true) return;
          try {
            await _cancelUseCase(appointment.id);
            if (ctx.mounted) Navigator.pop(ctx);
            _loadAgenda();
            setState(() {});
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Agendamento cancelado. Horário liberado.')),
              );
            }
          } catch (e) {
            if (ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString())));
            }
          }
        },
        onAccept: appointment.initiatedBy != 'professional'
            ? () async {
                try {
                  await _approveUseCase(appointment);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadAgenda();
                  setState(() {});
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Agendamento aceito!')),
                    );
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString())));
                  }
                }
              }
            : null,
        onReject: appointment.initiatedBy != 'professional'
            ? () async {
                final confirm = await showDialog<bool>(
                  context: ctx,
                  builder: (c) => AlertDialog(
                    title: const Text('Recusar agendamento?'),
                    content: const Text(
                      'O cliente será notificado. O horário ficará livre. Tem certeza?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Não'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(c, true),
                        child: Text('Sim', style: TextStyle(color: AppColors.error(c))),
                      ),
                    ],
                  ),
                );
                if (confirm != true) return;
                try {
                  await _rejectUseCase(appointment);
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadAgenda();
                  setState(() {});
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Agendamento recusado. Cliente notificado.')),
                    );
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text(e.toString())));
                  }
                }
              }
            : null,
      ),
    );
  }
}

class _AppointmentDetailSheet extends StatelessWidget {
  final TimeGridBlock block;
  final Appointment appointment;
  final VoidCallback onReschedule;
  final VoidCallback onComplete;
  final VoidCallback onCancel;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;

  const _AppointmentDetailSheet({
    required this.block,
    required this.appointment,
    required this.onReschedule,
    required this.onComplete,
    required this.onCancel,
    this.onAccept,
    this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final statusLabel = block.statusLabel;
    final isPending = block.status == AppointmentStatus.pending;
    final isApproved = block.status == AppointmentStatus.approved;
    final isRescheduleRequested = block.status == AppointmentStatus.rescheduleRequested;
    final isClientInitiated = appointment.initiatedBy != 'professional';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(24, 24, 24, 24 + MediaQuery.of(context).padding.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            block.clientLabel,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            block.serviceLabel,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: AppColors.mutedForeground(context),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Status: $statusLabel',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.mutedForeground(context),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 24),
          if (isPending) ...[
            Text(
              isClientInitiated
                  ? 'O cliente escolheu este horário. Você pode aceitar, reagendar ou recusar.'
                  : 'O cliente precisa aceitar ou recusar o horário. Você pode reagendar ou cancelar.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.mutedForeground(context),
              ),
            ),
            const SizedBox(height: 12),
            if (onAccept != null) ...[
              AppButton(text: 'Aceitar', onPressed: onAccept),
              const SizedBox(height: 12),
            ],
            AppButton(text: 'Reagendar', onPressed: onReschedule),
            const SizedBox(height: 12),
            if (onReject != null)
              AppButton(
                text: 'Recusar',
                variant: AppButtonVariant.outline,
                onPressed: onReject,
              )
            else
              AppButton(
                text: 'Cancelar agendamento',
                variant: AppButtonVariant.outline,
                onPressed: onCancel,
              ),
          ],
          if (isApproved || isRescheduleRequested) ...[
            AppButton(text: 'Concluir serviço', onPressed: onComplete),
            const SizedBox(height: 12),
            AppButton(
              text: 'Cancelar agendamento',
              variant: AppButtonVariant.outline,
              onPressed: onCancel,
            ),
          ],
          if (!isPending && !isApproved && !isRescheduleRequested)
            AppButton(
              text: 'Fechar',
              variant: AppButtonVariant.secondary,
              onPressed: () => Navigator.pop(context),
            ),
        ],
      ),
    );
  }
}


class _ViewChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ViewChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(AppTheme.borderRadius),
          border: Border.all(
            color: selected ? AppColors.primary(context) : AppColors.border(context),
            width: selected ? 2 : 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? AppColors.primary(context) : AppColors.mutedForeground(context),
          ),
        ),
      ),
    );
  }
}
