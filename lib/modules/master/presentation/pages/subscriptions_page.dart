import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/injection/injection.dart';
import '../../domain/entities/subscription_entity.dart';
import '../controllers/master_controller.dart';
import '../controllers/subscription_controller.dart';

class MasterSubscriptionsPage extends StatefulWidget {
  final SubscriptionController controller;

  const MasterSubscriptionsPage({super.key, required this.controller});

  @override
  State<MasterSubscriptionsPage> createState() => _MasterSubscriptionsPageState();
}

class _MasterSubscriptionsPageState extends State<MasterSubscriptionsPage> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadSubscriptions();
  }

  String _tempoRestante(DateTime? renewalDate) {
    if (renewalDate == null) return '-';
    final now = DateTime.now();
    final end = DateTime(renewalDate.year, renewalDate.month, renewalDate.day, 23, 59, 59);
    if (end.isBefore(now)) return 'Expirado';
    final diff = end.difference(now);
    if (diff.inDays > 0) return '${diff.inDays} dias';
    if (diff.inHours > 0) return '${diff.inHours}h';
    return 'Hoje';
  }

  String _planLabel(String p) {
    final m = {'basic': 'Basic', 'pro': 'Pro', 'premium': 'Premium'};
    return m[p] ?? p;
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  void _openDetail(SubscriptionEntity sub) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _SubscriptionDetailSheet(
        sub: sub,
        planLabel: _planLabel(sub.plan),
        tempoRestante: _tempoRestante(sub.renewalDate),
        expiraEm: sub.renewalDate != null ? _fmt(sub.renewalDate!) : '-',
        onRenovar: () async {
          Navigator.pop(ctx);
          await _renovar(sub);
        },
        onDefinirExpiracao: () async {
          Navigator.pop(ctx);
          await _definirExpiracao(sub);
        },
      ),
    );
  }

  Future<void> _renovar(SubscriptionEntity sub) async {
    final master = getIt<MasterController>();
    final days = await showDialog<int>(
      context: context,
      builder: (ctx) => _RenovarDialog(
        tenantName: sub.tenantName,
        currentEnd: sub.renewalDate,
      ),
    );
    if (days != null && days > 0 && mounted) {
      await master.extendTrial(sub.tenantId, days);
      await widget.controller.loadSubscriptions();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Assinatura renovada: +$days dias')),
        );
      }
    }
  }

  Future<void> _definirExpiracao(SubscriptionEntity sub) async {
    final master = getIt<MasterController>();
    final now = DateTime.now();
    final initial = sub.renewalDate ?? now.add(const Duration(days: 30));
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 3650)),
      helpText: 'Data em que a assinatura expira',
    );
    if (date != null && mounted) {
      await master.setTenantExpiration(sub.tenantId, date);
      await widget.controller.loadSubscriptions();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Expira em ${DateFormat("dd/MM/yyyy").format(date)}')),
        );
      }
    }
  }

  int _gridCrossAxisCount(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w > 900) return 4;
    if (w > 600) return 3;
    if (w > 400) return 2;
    return 1;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        if (widget.controller.loading && widget.controller.subscriptions.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        final subs = widget.controller.subscriptions;
        return RefreshIndicator(
          onRefresh: () => widget.controller.loadSubscriptions(),
          child: subs.isEmpty
              ? SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        'Nenhuma assinatura encontrada',
                        style: TextStyle(color: AppColors.mutedForeground(context)),
                      ),
                    ),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: _gridCrossAxisCount(context),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.65,
                  ),
                  itemCount: subs.length,
                  itemBuilder: (_, i) {
                    final s = subs[i];
                    return _SubscriptionCard(
                      subscription: s,
                      planLabel: _planLabel(s.plan),
                      tempoRestante: _tempoRestante(s.renewalDate),
                      onTap: () => _openDetail(s),
                    );
                  },
                ),
        );
      },
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  final SubscriptionEntity subscription;
  final String planLabel;
  final String tempoRestante;
  final VoidCallback onTap;

  const _SubscriptionCard({
    required this.subscription,
    required this.planLabel,
    required this.tempoRestante,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.subscriptions,
                size: 28,
                color: AppColors.primary(context),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Text(
                  subscription.tenantName,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '$planLabel • $tempoRestante',
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.mutedForeground(context),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubscriptionDetailSheet extends StatelessWidget {
  final SubscriptionEntity sub;
  final String planLabel;
  final String tempoRestante;
  final String expiraEm;
  final VoidCallback onRenovar;
  final VoidCallback onDefinirExpiracao;

  const _SubscriptionDetailSheet({
    required this.sub,
    required this.planLabel,
    required this.tempoRestante,
    required this.expiraEm,
    required this.onRenovar,
    required this.onDefinirExpiracao,
  });

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, scrollController) => SingleChildScrollView(
        controller: scrollController,
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 16,
          bottom: MediaQuery.of(context).viewPadding.bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.mutedForeground(context).withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              sub.tenantName,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Assinatura',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.mutedForeground(context),
              ),
            ),
            const SizedBox(height: 20),
            _DetailRow(label: 'Plano', value: planLabel),
            _DetailRow(label: 'Status', value: sub.status == 'trial' ? 'Trial' : sub.status),
            _DetailRow(label: 'Tempo restante', value: tempoRestante),
            _DetailRow(label: 'Expira em', value: expiraEm),
            _DetailRow(label: 'Início', value: _fmt(sub.startDate)),
            _DetailRow(label: 'Valor', value: 'R\$ ${sub.value.toStringAsFixed(2).replaceAll('.', ',')}/mês'),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRenovar,
              icon: const Icon(Icons.refresh, size: 20),
              label: const Text('Renovar (adicionar dias)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onDefinirExpiracao,
              icon: const Icon(Icons.event, size: 20),
              label: const Text('Definir data de expiracao'),
            ),
          ],
        ),
      ),
    );
  }

  String _fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                color: AppColors.mutedForeground(context),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RenovarDialog extends StatefulWidget {
  final String tenantName;
  final DateTime? currentEnd;

  const _RenovarDialog({required this.tenantName, this.currentEnd});

  @override
  State<_RenovarDialog> createState() => _RenovarDialogState();
}

class _RenovarDialogState extends State<_RenovarDialog> {
  final _daysController = TextEditingController(text: '30');

  @override
  void dispose() {
    _daysController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Renovar assinatura'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Salão: ${widget.tenantName}'),
          if (widget.currentEnd != null) ...[
            const SizedBox(height: 8),
            Text(
              'Expira em: ${DateFormat('dd/MM/yyyy').format(widget.currentEnd!)}',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _daysController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Adicionar quantos dias?',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final n = int.tryParse(_daysController.text.trim());
            Navigator.pop(context, n != null && n > 0 ? n : 30);
          },
          child: const Text('Renovar'),
        ),
      ],
    );
  }
}

