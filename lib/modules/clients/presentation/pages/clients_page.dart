import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:intl/intl.dart';
import 'package:bellory/core/auth/session_manager.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/theme/app_theme.dart';
import 'package:bellory/core/theme/app_colors.dart';
import 'package:bellory/modules/scheduling/domain/usecases/get_clients_by_professional_usecase.dart' show ClientDisplay;
import 'package:bellory/modules/users/domain/repositories/user_repository.dart';
import 'package:bellory/modules/users/domain/usecases/get_clients_by_tenant_usecase.dart';

class ClientsPage extends StatefulWidget {
  const ClientsPage({super.key, this.onClientSelected});

  /// Quando preenchido (ex.: uso pelo profissional), ao tocar no cliente chama este callback.
  final void Function(ClientDisplay client)? onClientSelected;

  @override
  State<ClientsPage> createState() => _ClientsPageState();
}

class _ClientsPageState extends State<ClientsPage> {
  final _searchController = TextEditingController();
  final _session = GetIt.I<TenantSession>();
  final _sessionManager = GetIt.I<SessionManager>();
  final _getClientsByTenant = GetIt.I<GetClientsByTenantUseCase>();
  final _userRepo = GetIt.I<UserRepository>();

  List<ClientDisplay> _allClients = [];
  String _searchQuery = '';
  bool _loading = true;
  bool _tenantUnavailable = false;

  @override
  void initState() {
    super.initState();
    _load();
    _searchController.addListener(() {
      setState(() => _searchQuery = _searchController.text.trim().toLowerCase());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    var tenantId = _session.tenantId;
    debugPrint('[ClientsPage] _load início tenantId=$tenantId');
    if (tenantId == null || tenantId.isEmpty) {
      await _sessionManager.validateSessionForWeb();
      tenantId = _session.tenantId;
      debugPrint('[ClientsPage] após validateSession tenantId=$tenantId');
    }
    if (tenantId == null || tenantId.isEmpty) {
      debugPrint('[ClientsPage] sem tenantId, mostrando _tenantUnavailable');
      if (mounted) setState(() {
        _loading = false;
        _tenantUnavailable = true;
      });
      return;
    }
    _tenantUnavailable = false;
    setState(() => _loading = true);
    try {
      final clients = await _getClientsByTenant(tenantId);
      debugPrint('[ClientsPage] carregou ${clients.length} clientes para tenantId=$tenantId');
      if (mounted) {
        setState(() {
          _allClients = clients;
          _loading = false;
        });
      }
    } catch (e, st) {
      debugPrint('[ClientsPage] ERRO ao carregar clientes: $e');
      debugPrint('$st');
      if (mounted) setState(() => _loading = false);
    }
  }

  List<ClientDisplay> get _filteredClients {
    if (_searchQuery.isEmpty) return _allClients;
    return _allClients
        .where((c) => c.name.toLowerCase().contains(_searchQuery))
        .toList();
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    if (parts.isNotEmpty && parts.first.length >= 2) {
      return parts.first.substring(0, 2).toUpperCase();
    }
    return name.isNotEmpty ? name[0].toUpperCase() : '?';
  }

  void _openClientDetail(ClientDisplay client) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ClientDetailSheet(
        clientId: client.id,
        clientName: client.name,
        userRepository: _userRepo,
        initials: _initials(client.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clients = _filteredClients;
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Buscar cliente...',
                    prefixIcon: Icon(
                      Icons.search,
                      size: 18,
                      color: AppColors.mutedForeground(context),
                    ),
                    filled: true,
                    fillColor: AppColors.fillColor(context),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.borderRadius),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                RichText(
                  text: TextSpan(
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.mutedForeground(context),
                    ),
                    children: [
                      TextSpan(
                        text: '${clients.length}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary(context),
                        ),
                      ),
                      const TextSpan(text: ' clientes'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (clients.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        _tenantUnavailable
                            ? 'Não foi possível identificar o salão. Puxe para atualizar.'
                            : _allClients.isEmpty
                                ? 'Nenhum cliente cadastrado no salão'
                                : 'Nenhum cliente encontrado',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.mutedForeground(context),
                        ),
                      ),
                    ),
                  )
                else
                  ...clients.map((c) => _ClientTile(
                        name: c.name,
                        initials: _initials(c.name),
                        onTap: widget.onClientSelected != null
                            ? () => widget.onClientSelected!(c)
                            : () => _openClientDetail(c),
                      )),
                const SizedBox(height: 72),
              ],
            ),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton(
            heroTag: 'clients_page_fab',
            onPressed: () {
              // TODO: abrir tela de novo cliente
            },
            backgroundColor: AppColors.primary(context),
            child: Icon(Icons.add, color: Theme.of(context).colorScheme.onPrimary),
          ),
        ),
      ],
    );
  }
}

class _ClientTile extends StatelessWidget {
  final String name;
  final String initials;
  final VoidCallback? onTap;

  const _ClientTile({
    required this.name,
    required this.initials,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = Row(
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: AppColors.accent(context),
          child: Text(
            initials,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.accentForeground(context),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textPrimary(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Cliente do salão',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.mutedForeground(context),
                ),
              ),
            ],
          ),
        ),
        Icon(Icons.chevron_right,
            size: 18, color: AppColors.mutedForeground(context)),
      ],
    );
    final container = Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(AppTheme.borderRadius),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: content,
    );
    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTheme.borderRadius),
          child: container,
        ),
      );
    }
    return container;
  }
}

class _ClientDetailSheet extends StatelessWidget {
  final String clientId;
  final String clientName;
  final UserRepository userRepository;
  final String initials;

  const _ClientDetailSheet({
    required this.clientId,
    required this.clientName,
    required this.userRepository,
    required this.initials,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.5,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) {
          return FutureBuilder<Map<String, dynamic>>(
            future: userRepository.getUser(clientId),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError || !snapshot.hasData) {
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Center(
                        child: Text(
                          'Não foi possível carregar os dados do cliente.',
                          style: TextStyle(
                            fontSize: 14,
                            color: AppColors.mutedForeground(context),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Fechar'),
                      ),
                    ],
                  ),
                );
              }
              final data = snapshot.data!;
              final name = data['name'] as String? ?? clientName;
              final email = data['email'] as String? ?? '';
              final phone = data['phone'] as String? ?? '';
              final address = data['address'] as String? ?? '';
              final createdAt = data['createdAt'];
              String createdAtStr = '';
              if (createdAt != null) {
                final dt = createdAt is Timestamp
                    ? createdAt.toDate()
                    : (createdAt is DateTime ? createdAt : null);
                if (dt != null) {
                  createdAtStr = DateFormat('dd/MM/yyyy').format(dt);
                }
              }

              return ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: AppColors.mutedForeground(context).withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 32,
                        backgroundColor: AppColors.accent(context),
                        child: Text(
                          initials,
                          style: TextStyle(
                            fontSize: 18,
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
                              name,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Cliente do salão',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.mutedForeground(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _DetailRow(
                    icon: Icons.email_outlined,
                    label: 'E-mail',
                    value: email.isEmpty ? '—' : email,
                  ),
                  const SizedBox(height: 12),
                  _DetailRow(
                    icon: Icons.phone_outlined,
                    label: 'Telefone',
                    value: phone.isEmpty ? '—' : phone,
                  ),
                  if (address.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _DetailRow(
                      icon: Icons.location_on_outlined,
                      label: 'Endereço',
                      value: address,
                    ),
                  ],
                  if (createdAtStr.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _DetailRow(
                      icon: Icons.calendar_today_outlined,
                      label: 'Cadastro',
                      value: createdAtStr,
                    ),
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _DetailRow({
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
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.mutedForeground(context),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14,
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

