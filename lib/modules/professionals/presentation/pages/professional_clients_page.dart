import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/core/theme/app_theme.dart';
import 'package:bellory/modules/scheduling/domain/usecases/get_clients_by_professional_usecase.dart';
import 'package:bellory/modules/users/domain/usecases/get_clients_by_tenant_usecase.dart';
import 'package:bellory/modules/scheduling/presentation/widgets/agenda_create_appointment_sheet.dart';
import 'package:bellory/modules/users/domain/repositories/user_repository.dart';
import 'package:bellory/shared/widgets/app_button.dart';

class ProfessionalClientsPage extends StatefulWidget {
  const ProfessionalClientsPage({super.key, this.isActive = true});

  final bool isActive;

  @override
  State<ProfessionalClientsPage> createState() => _ProfessionalClientsPageState();
}

class _ProfessionalClientsPageState extends State<ProfessionalClientsPage> {
  final _session = GetIt.I<TenantSession>();
  final _getClientsByTenant = GetIt.I<GetClientsByTenantUseCase>();
  final _getClientsByProfessional = GetIt.I<GetClientsByProfessionalUseCase>();
  final _userRepo = GetIt.I<UserRepository>();
  final _searchController = TextEditingController();

  late Future<List<ClientDisplay>> _future;
  List<ClientDisplay> _allClients = [];
  String _searchQuery = '';
  /// True se na última carga tínhamos tenantId (consultamos o salão); false se era null.
  bool _hadTenantId = true;

  @override
  void initState() {
    super.initState();
    _load();
    _searchController.addListener(() {
      setState(() => _searchQuery = _searchController.text.trim());
    });
  }

  @override
  void didUpdateWidget(ProfessionalClientsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive && mounted) {
      _load();
      setState(() {});
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _load() {
    final tenantId = _session.tenantId;
    final professionalId = _session.professionalId;
    if (tenantId != null && tenantId.isNotEmpty) {
      _hadTenantId = true;
      _future = _loadMergedClients(tenantId, professionalId);
    } else {
      _hadTenantId = false;
      _future = professionalId != null
          ? _getClientsByProfessional(professionalId)
          : Future.value(<ClientDisplay>[]);
    }
  }

  /// Lista = clientes do salão + clientes dos agendamentos (quem já agendou), sem duplicar por id.
  /// Se a query por tenant falhar (ex.: permissão ou índice), usa só a lista de agendamentos.
  Future<List<ClientDisplay>> _loadMergedClients(
    String tenantId,
    String? professionalId,
  ) async {
    List<ClientDisplay> fromTenant = [];
    try {
      fromTenant = await _getClientsByTenant(tenantId);
    } catch (e, st) {
      assert(() {
        // ignore: avoid_print
        print('GetClientsByTenant falhou (verifique regras Firestore e índice users tenantId+role): $e\n$st');
        return true;
      }());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Clientes do salão não carregaram. Verifique se o índice Firestore (users: tenantId, role) está ativo.',
            ),
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
    final fromAppointments = professionalId != null
        ? await _getClientsByProfessional(professionalId)
        : <ClientDisplay>[];
    final byId = <String, ClientDisplay>{};
    for (final c in fromTenant) {
      byId[c.id] = c;
    }
    for (final c in fromAppointments) {
      byId.putIfAbsent(c.id, () => c);
    }
    final merged = byId.values.toList();
    merged.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return merged;
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    if (parts.isNotEmpty && parts.first.length >= 2) {
      return parts.first.substring(0, 2).toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  void _showClientDetail(ClientDisplay client) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _ClientDetailSheet(
        client: client,
        userRepo: _userRepo,
        onAgendar: () {
          Navigator.pop(ctx);
          _openCreateForClient(client);
        },
      ),
    ).then((_) {
      if (mounted) {
        _load();
        setState(() {});
      }
    });
  }

  void _openCreateForClient(ClientDisplay client) {
    final profId = _session.professionalId;
    if (profId == null) return;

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
    ).then((_) {
      if (mounted) {
        _load();
        setState(() {});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        _load();
        setState(() {});
      },
      child: FutureBuilder<List<ClientDisplay>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 64,
                      color: AppColors.mutedForeground(context),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Erro ao carregar clientes',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Puxe para atualizar. Se persistir, confira no Firebase: índice da coleção users (tenantId, role) e se seu usuário tem tenantId igual ao do salão.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.mutedForeground(context),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final clients = snapshot.data ?? [];
          if (_allClients.isEmpty && clients.isNotEmpty) {
            _allClients = clients;
          }
          final filtered = _searchQuery.isEmpty
              ? clients
              : clients.where((c) =>
                  c.name.toLowerCase().contains(_searchQuery.toLowerCase())).toList();

          if (clients.isEmpty) {
            final message = _hadTenantId
                ? 'Nenhum cliente cadastrado no salão. Clientes que entrarem no seu salão aparecerão aqui.'
                : 'Não foi possível identificar o salão. Saia e entre novamente ou puxe para atualizar.';
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      _hadTenantId ? Icons.people_outline : Icons.info_outline,
                      size: 64,
                      color: AppColors.mutedForeground(context),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Meus clientes',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary(context),
                          ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.mutedForeground(context),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Buscar cliente pelo nome...',
                    prefixIcon: Icon(Icons.search, size: 20, color: AppColors.mutedForeground(context)),
                    filled: true,
                    fillColor: AppColors.fillColor(context),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  physics: const AlwaysScrollableScrollPhysics(),
                  itemCount: filtered.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(
                          '${filtered.length} cliente${filtered.length == 1 ? '' : 's'}',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: AppColors.mutedForeground(context),
                              ),
                        ),
                      );
                    }

                    final client = filtered[index - 1];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: AppColors.card(context),
                        borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                        child: InkWell(
                          onTap: () => _showClientDetail(client),
                    borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: AppColors.accent(context),
                            child: Text(
                              _initials(client.name),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.accentForeground(context),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  client.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary(context),
                                      ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Toque para ver detalhes',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: AppColors.mutedForeground(context),
                                      ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: AppColors.mutedForeground(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
        },
      ),
    );
  }
}

class _ClientDetailSheet extends StatefulWidget {
  final ClientDisplay client;
  final UserRepository userRepo;
  final VoidCallback onAgendar;

  const _ClientDetailSheet({
    required this.client,
    required this.userRepo,
    required this.onAgendar,
  });

  @override
  State<_ClientDetailSheet> createState() => _ClientDetailSheetState();
}

class _ClientDetailSheetState extends State<_ClientDetailSheet> {
  Map<String, dynamic>? _userData;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    try {
      final user = await widget.userRepo.getUser(widget.client.id);
      if (mounted) {
        setState(() {
          _userData = user;
          _loading = false;
        });
      }
    } catch (_) {
      // Permissão ou rede: exibe o que temos (nome da lista) sem e-mail/telefone.
      if (mounted) {
        setState(() {
          _userData = {};
          _loading = false;
        });
      }
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    if (parts.isNotEmpty && parts.first.length >= 2) {
      return parts.first.substring(0, 2).toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = _userData?['name'] ?? _userData?['displayName'] ?? _userData?['email'] ?? widget.client.name;
    final email = _userData?['email'] as String?;
    final phone = _userData?['phone'] as String?;

    return DraggableScrollableSheet(
      initialChildSize: 0.5,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, scrollController) {
        return SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: CircleAvatar(
                  radius: 48,
                  backgroundColor: AppColors.accent(context),
                  child: Text(
                    _initials(name),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.accentForeground(context),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                name,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary(context),
                ),
              ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                if (email != null && email.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _InfoRow(icon: Icons.email_outlined, label: 'E-mail', value: email),
                ],
                if (phone != null && phone.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _InfoRow(icon: Icons.phone_outlined, label: 'Telefone', value: phone),
                ],
                if ((email == null || email.isEmpty) && (phone == null || phone.isEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      'Sem informações adicionais',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.mutedForeground(context),
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 32),
              AppButton(
                text: 'Agendar horário',
                onPressed: widget.onAgendar,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: AppColors.mutedForeground(context)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.mutedForeground(context),
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: AppColors.textPrimary(context),
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

