import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/white_label/white_label_service.dart';
import 'package:bellory/injection/injection.dart';
import '../../domain/entities/tenant_entity.dart';
import '../controllers/master_controller.dart';

class TenantsPage extends StatefulWidget {
  final MasterController controller;

  const TenantsPage({super.key, required this.controller});

  @override
  State<TenantsPage> createState() => _TenantsPageState();
}

class _TenantsPageState extends State<TenantsPage> {
  @override
  void initState() {
    super.initState();
    widget.controller.loadTenants();
  }

  Future<void> _showEditPlan(TenantEntity tenant) async {
    await widget.controller.loadPlans();
    if (!mounted) return;

    final plans = widget.controller.plans;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Editar plano - ${tenant.name}'),
        content: SizedBox(
          width: 300,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: plans.length,
            itemBuilder: (_, i) {
              final p = plans[i];
              return ListTile(
                title: Text(p.name),
                subtitle: Text('R\$ ${p.price.toStringAsFixed(2)}/mês'),
                onTap: () => Navigator.pop(ctx, p.id),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    if (selected != null && mounted) {
      await widget.controller.updateTenantPlanById(tenant.id, selected);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Plano atualizado para $selected')),
        );
      }
    }
  }

  Future<void> _showActions(TenantEntity tenant) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Editar plano'),
              onTap: () => Navigator.pop(ctx, 'plan'),
            ),
            ListTile(
              leading: const Icon(Icons.check_circle),
              title: const Text('Ativar'),
              onTap: () => Navigator.pop(ctx, 'activate'),
            ),
            ListTile(
              leading: const Icon(Icons.block),
              title: const Text('Bloquear'),
              onTap: () => Navigator.pop(ctx, 'block'),
            ),
            ListTile(
              leading: const Icon(Icons.add_alarm),
              title: const Text('Estender trial'),
              onTap: () => Navigator.pop(ctx, 'extend'),
            ),
            ListTile(
              leading: const Icon(Icons.login),
              title: const Text('Entrar no tenant'),
              onTap: () => Navigator.pop(ctx, 'enter'),
            ),
          ],
        ),
      ),
    );

    if (action == null || !mounted) return;

    switch (action) {
      case 'plan':
        await _showEditPlan(tenant);
        break;
      case 'activate':
        await widget.controller.updateStatus(tenant.id, 'active');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Tenant ativado')),
          );
        }
        break;
      case 'block':
        await widget.controller.blockTenant(tenant.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Tenant bloqueado')),
          );
        }
        break;
      case 'extend':
        if (!mounted) return;
        final days = await showDialog<int>(
          context: context,
          builder: (ctx) => _ExtendTrialDialog(),
        );
        if (days != null && mounted) {
          await widget.controller.extendTrial(tenant.id, days);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Trial estendido em $days dias')),
            );
          }
        }
        break;
      case 'enter':
        await _enterTenant(tenant);
        break;
    }
  }

  /// Entra no tenant como admin (painel do salão).
  Future<void> _enterTenant(TenantEntity tenant) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || !mounted) return;
    final session = getIt<TenantSession>();
    final whiteLabel = getIt<WhiteLabelService>();
    session.setSessionWithRoles(
      tenantId: tenant.id,
      roles: ['owner'],
      uid: user.uid,
      email: user.email ?? '',
    );
    session.setActiveMode('admin');
    await whiteLabel.load(tenant.id);
    if (!mounted) return;
    context.go('/admin');
  }

  void _openTenantDetail(TenantEntity tenant) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _TenantDetailSheet(
        tenant: tenant,
        onEditPlan: () async {
          Navigator.pop(ctx);
          await _showEditPlan(tenant);
        },
        onActions: () async {
          Navigator.pop(ctx);
          await _showActions(tenant);
        },
        onEnterTenant: () async {
          Navigator.pop(ctx);
          await _enterTenant(tenant);
        },
        onExtendTrial: () async {
          Navigator.pop(ctx);
          final days = await showDialog<int>(
            context: context,
            builder: (c) => _ExtendTrialDialog(),
          );
          if (days != null && mounted) {
            await widget.controller.extendTrial(tenant.id, days);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Trial estendido em $days dias')),
              );
            }
          }
        },
        onActivate: () async {
          Navigator.pop(ctx);
          await widget.controller.updateStatus(tenant.id, 'active');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Tenant ativado')),
            );
          }
        },
        onBlock: () async {
          Navigator.pop(ctx);
          await widget.controller.blockTenant(tenant.id);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Tenant bloqueado')),
            );
          }
        },
        onSetExpiration: () async {
          Navigator.pop(ctx);
          final date = await _showSetExpirationDialog(tenant);
          if (date != null && mounted) {
            await widget.controller.setTenantExpiration(tenant.id, date);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Assinatura expira em ${DateFormat("dd/MM/yyyy").format(date)}')),
              );
            }
          }
        },
        planLabel: _planLabel(tenant.plan),
        expirationDate: tenant.trialEnd ?? tenant.subscriptionEnd,
      ),
    );
  }

  Future<DateTime?> _showSetExpirationDialog(TenantEntity tenant) async {
    final now = DateTime.now();
    final initial = tenant.trialEnd ?? tenant.subscriptionEnd ?? now.add(const Duration(days: 30));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 3650)),
      helpText: 'Data em que a assinatura expira',
    );
    return picked;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        if (widget.controller.loading && widget.controller.tenants.isEmpty && widget.controller.tenantsLoadError == null) {
          return const Center(child: CircularProgressIndicator());
        }

        final tenants = widget.controller.tenants;
        final error = widget.controller.tenantsLoadError;

        if (error != null && tenants.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Erro ao carregar salões',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    error,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.mutedForeground(context),
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => widget.controller.loadTenants(),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Tentar novamente'),
                  ),
                ],
              ),
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () => widget.controller.loadTenants(),
          child: tenants.isEmpty
              ? SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        'Nenhum salão cadastrado',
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
                  itemCount: tenants.length,
                  itemBuilder: (_, i) {
                    final t = tenants[i];
                    return _TenantCard(
                      tenant: t,
                      planLabel: _planLabel(t.plan),
                      onTap: () => _openTenantDetail(t),
                    );
                  },
                ),
        );
      },
    );
  }

  int _gridCrossAxisCount(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w > 900) return 4;
    if (w > 600) return 3;
    if (w > 400) return 2;
    return 1;
  }

  String _planLabel(String plan) {
    const labels = {
      'basic': 'Basic',
      'pro': 'Pro',
      'premium': 'Premium',
      'trial': 'Trial',
    };
    return labels[plan] ?? plan;
  }
}

class _TenantCard extends StatelessWidget {
  final TenantEntity tenant;
  final String planLabel;
  final VoidCallback onTap;

  const _TenantCard({
    required this.tenant,
    required this.planLabel,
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
                Icons.store,
                size: 28,
                color: AppColors.primary(context),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Text(
                  tenant.name,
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
                '$planLabel • ${tenant.status == 'active' ? 'Ativo' : 'Bloqueado'}',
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

class _TenantDetailSheet extends StatelessWidget {
  final TenantEntity tenant;
  final String planLabel;
  final VoidCallback onEditPlan;
  final VoidCallback onActions;
  final VoidCallback onEnterTenant;
  final VoidCallback onExtendTrial;
  final VoidCallback onSetExpiration;
  final VoidCallback onActivate;
  final VoidCallback onBlock;
  final DateTime? expirationDate;

  const _TenantDetailSheet({
    required this.tenant,
    required this.planLabel,
    required this.onEditPlan,
    required this.onActions,
    required this.onEnterTenant,
    required this.onExtendTrial,
    required this.onSetExpiration,
    required this.onActivate,
    required this.onBlock,
    this.expirationDate,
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
              tenant.name,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Informações do salão',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.mutedForeground(context),
              ),
            ),
            const SizedBox(height: 20),
            _DetailRow(label: 'Plano', value: planLabel),
            _DetailRow(label: 'Status', value: tenant.status == 'active' ? 'Ativo' : 'Bloqueado'),
            _DetailRow(label: 'Profissionais', value: '${tenant.professionalCount}'),
            _DetailRow(
              label: 'Trial restante',
              value: tenant.trialDaysRemaining != null ? '${tenant.trialDaysRemaining} dias' : '-',
            ),
            _DetailRow(
              label: 'Expira em',
              value: expirationDate != null ? DateFormat('dd/MM/yyyy').format(expirationDate!) : '-',
            ),
            _DetailRow(label: 'Criado em', value: DateFormat('dd/MM/yyyy').format(tenant.createdAt)),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onEnterTenant,
              icon: const Icon(Icons.login, size: 20),
              label: const Text('Entrar no salão'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onEditPlan,
              icon: const Icon(Icons.edit, size: 20),
              label: const Text('Alterar plano'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onActions,
              icon: const Icon(Icons.more_vert, size: 20),
              label: const Text('Mais ações'),
            ),
            const SizedBox(height: 8),
            if (tenant.status != 'active')
              OutlinedButton.icon(
                onPressed: onActivate,
                icon: const Icon(Icons.check_circle, size: 20),
                label: const Text('Ativar'),
              ),
            if (tenant.status == 'active') ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onBlock,
                icon: const Icon(Icons.block, size: 20),
                label: const Text('Bloquear'),
              ),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onExtendTrial,
              icon: const Icon(Icons.add_alarm, size: 20),
              label: const Text('Estender trial'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onSetExpiration,
              icon: const Icon(Icons.event, size: 20),
              label: const Text('Definir data de expiração'),
            ),
          ],
        ),
      ),
    );
  }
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

class _ExtendTrialDialog extends StatefulWidget {
  @override
  State<_ExtendTrialDialog> createState() => _ExtendTrialDialogState();
}

class _ExtendTrialDialogState extends State<_ExtendTrialDialog> {
  final _controller = TextEditingController(text: '30');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Estender trial'),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Dias adicionais'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () => Navigator.pop(context, int.tryParse(_controller.text) ?? 30),
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}


