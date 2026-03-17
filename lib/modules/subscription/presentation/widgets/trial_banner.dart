import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/core/config/plan_config.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/injection/injection.dart';
import 'package:bellory/modules/tenant/infra/datasources/tenant_remote_datasource.dart';
import 'package:bellory/modules/subscription/presentation/pages/plans_page.dart';

class TrialBanner extends StatelessWidget {
  /// Se definido (ex.: no admin), ao tocar no banner vai direto para a aba Planos em vez de abrir diálogo.
  final VoidCallback? onNavigateToPlans;

  const TrialBanner({super.key, this.onNavigateToPlans});

  @override
  Widget build(BuildContext context) {
    final tenantId = getIt<TenantSession>().tenantId;
    if (tenantId == null) return const SizedBox.shrink();

    return FutureBuilder<Map<String, dynamic>?>(
      future: getIt<TenantRemoteDataSource>()
          .getTenant(tenantId)
          .then((s) => s.data()),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();

        final data = snapshot.data!;
        final plan = data['plan'] as String? ?? PlanConfig.trial;
        if (plan != PlanConfig.trial) return const SizedBox.shrink();

        final expire = data['planExpireDate'] ?? data['expiresAt'];
        if (expire == null) return const SizedBox.shrink();

        final DateTime expiryDate;
        if (expire is Timestamp) {
          expiryDate = expire.toDate();
        } else if (expire is DateTime) {
          expiryDate = expire;
        } else {
          return const SizedBox.shrink();
        }

        final daysLeft = expiryDate.difference(DateTime.now()).inDays;
        if (daysLeft > 7) return const SizedBox.shrink();

    return Material(
      color: AppColors.warning(context).withValues(alpha: 0.2),
      child: InkWell(
        onTap: () {
          if (onNavigateToPlans != null) {
            onNavigateToPlans!();
            return;
          }
          showDialog<void>(
            context: context,
            barrierColor: Colors.black54,
            barrierDismissible: true,
            builder: (ctx) {
              final size = MediaQuery.sizeOf(ctx);
              return Dialog(
                insetPadding: EdgeInsets.symmetric(
                  horizontal: size.width > 500 ? 40 : 16,
                  vertical: size.height > 700 ? 40 : 24,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 500,
                    maxHeight: size.height * 0.9,
                  ),
                  child: PlansPage(
                    showCloseButton: false,
                    onAlterarPlano: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(ctx).push(
                        MaterialPageRoute(
                          builder: (_) => const PlansPage(showCloseButton: false),
                        ),
                      );
                    },
                    onRenovar: () {
                      Navigator.of(ctx).pop();
                      Navigator.of(ctx).push(
                        MaterialPageRoute(
                          builder: (_) => const PlansPage(showCloseButton: false),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AppColors.warning(context)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  daysLeft <= 0
                      ? 'Seu período de teste expirou. Escolha um plano.'
                      : 'Seu período de teste termina em $daysLeft dias.',
                  style: TextStyle(
                    color: AppColors.warning(context),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Icon(Icons.arrow_forward_ios, size: 14, color: AppColors.warning(context)),
            ],
          ),
        ),
      ),
    );
      },
    );
  }
}

