import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:bellory/core/widgets/auth_welcome_layout.dart';
import 'package:bellory/core/session/tenant_session.dart';
import 'package:bellory/core/auth/auth_state.dart';
import 'package:bellory/core/auth/token_manager.dart';
import 'package:bellory/injection/injection.dart';
import 'package:bellory/modules/auth/domain/entities/onboarding_data.dart';
import 'package:bellory/modules/tenant/infra/datasources/tenant_remote_datasource.dart';
import 'package:bellory/modules/users/infra/datasources/user_remote_datasource.dart';

class JoinSalonPage extends StatefulWidget {
  final OnboardingData data;

  const JoinSalonPage({
    super.key,
    required this.data,
  });

  @override
  State<JoinSalonPage> createState() => _JoinSalonPageState();
}

class _JoinSalonPageState extends State<JoinSalonPage> {
  final _searchController = TextEditingController();
  final _codeController = TextEditingController();

  final _tenantRemote = getIt<TenantRemoteDataSource>();
  final _userRemote = getIt<UserRemoteDataSource>();
  final _session = getIt<TenantSession>();
  final _tokenManager = getIt<TokenManager>();
  final _authState = getIt<AuthState>();

  String searchQuery = '';
  bool isLoadingCode = false;

  @override
  void dispose() {
    _searchController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _joinByTenantId(String tenantId) async {
    try {
      // Valida que o tenant existe antes de vincular o usuário (evita tenantId incorreto)
      final tenantDoc = await _tenantRemote.getTenant(tenantId);
      if (!tenantDoc.exists || tenantDoc.data() == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Salão não encontrado. Tente novamente.')),
          );
        }
        return;
      }

      await _userRemote.createUser(
        uid: widget.data.uid,
        email: widget.data.email,
        role: 'client',
        tenantId: tenantId,
        name: widget.data.name,
        phone: widget.data.phone,
      );

      _session.setSession(
        tenantId: tenantId,
        role: 'client',
        uid: widget.data.uid,
        email: widget.data.email,
      );
      await _tokenManager.saveSessionData(
        tenantId: tenantId,
        uid: widget.data.uid,
        email: widget.data.email,
        roles: ['client'],
      );
      _authState.setAuthenticated();

      if (!mounted) return;

      context.go('/client');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  Future<void> _joinByCode() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe o código do salão.')),
      );
      return;
    }

    setState(() => isLoadingCode = true);

    try {
      final tenantDoc = await _tenantRemote.getTenantByInviteCode(code);

      if (tenantDoc == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Código inválido ou salão não encontrado.')),
          );
        }
        return;
      }

      await _joinByTenantId(tenantDoc.id);
    } finally {
      if (mounted) {
        setState(() => isLoadingCode = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AuthWelcomeColors.authTheme(context),
      child: Scaffold(
        backgroundColor: AuthWelcomeColors.background,
        appBar: AppBar(
          title: const Text('Entrar em um salão'),
          backgroundColor: AuthWelcomeColors.cardFill,
          foregroundColor: AuthWelcomeColors.textPrimary,
        ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Buscar salão',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: 'Nome do salão',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: AuthWelcomeColors.cardFill,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (value) {
                setState(() {
                  searchQuery = value.toLowerCase();
                });
              },
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 200,
              child: FutureBuilder<QuerySnapshot>(
                future: FirebaseFirestore.instance
                    .collection('tenants')
                    .where('status', isEqualTo: 'active')
                    .get(const GetOptions(source: Source.server)),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.error_outline, size: 40, color: AuthWelcomeColors.textMuted),
                            const SizedBox(height: 8),
                            Text(
                              'Não foi possível carregar os salões.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AuthWelcomeColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  if (snapshot.connectionState == ConnectionState.waiting || !snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final docs = snapshot.data!.docs.where((doc) {
                    final name = (doc['name'] ?? '').toString().toLowerCase();
                    return name.contains(searchQuery);
                  }).toList();

                  if (docs.isEmpty) {
                    return Center(
                      child: Text(
                        searchQuery.isEmpty
                            ? 'Carregando salões...'
                            : 'Nenhum salão encontrado.',
                        style: TextStyle(color: AuthWelcomeColors.textMuted),
                      ),
                    );
                  }

                  return ListView.builder(
                    itemCount: docs.length,
                    itemBuilder: (_, index) {
                      final tenant = docs[index];
                      final name = tenant['name'] ?? 'Salão';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AuthWelcomeColors.primary,
                            child: Text(
                              name.toString().substring(0, 1).toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          title: Text(name.toString()),
                          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                          onTap: () => _joinByTenantId(tenant.id),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 32),
            const Divider(),
            const SizedBox(height: 24),
            const Text(
              'Ou inserir código do salão',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _codeController,
                    decoration: InputDecoration(
                      labelText: 'Código',
                      hintText: 'Código do convite',
                      filled: true,
                      fillColor: AuthWelcomeColors.cardFill,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    textCapitalization: TextCapitalization.characters,
                  ),
                ),
                const SizedBox(width: 16),
                ElevatedButton(
                  onPressed: isLoadingCode ? null : _joinByCode,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AuthWelcomeColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                  ),
                  child: isLoadingCode
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(color: Colors.white),
                        )
                      : const Text('Entrar'),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }
}

