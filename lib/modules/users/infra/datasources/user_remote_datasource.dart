import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

class UserRemoteDataSource {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// 🔹 Cria um cliente diretamente em `users` (sem Firebase Auth).
  /// Retorna o `uid` do documento criado.
  Future<String> createClient({
    required String tenantId,
    required String name,
    required String phone,
    required String createdByType,
    required String createdByName,
  }) async {
    final uid = const Uuid().v4();
    final email = '$uid@client.local';

    final data = <String, dynamic>{
      'uid': uid,
      'email': email,
      'role': 'client',
      'roles': ['client'],
      'tenantId': tenantId,
      'name': name,
      'phone': phone,
      'createdAt': FieldValue.serverTimestamp(),
      'createdByType': createdByType,
      'createdByName': createdByName,
    };

    await _firestore.collection('users').doc(uid).set(
      data,
      SetOptions(merge: false),
    );

    return uid;
  }

  /// Salva dados do usuário em onboarding (sem tenantId/role).
  Future<void> saveOnboardingProfile({
    required String uid,
    required String email,
    required String name,
    required String phone,
  }) async {
    await _firestore.collection('users').doc(uid).set(
      {
        'uid': uid,
        'email': email,
        'name': name,
        'phone': phone,
        'createdAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  /// Cria ou atualiza usuário completo (com role/roles e tenantId).
  /// roles: array de papéis (ex: ['owner','professional']). Se fornecido, também grava role para compatibilidade.
  Future<void> createUser({
    required String uid,
    required String email,
    required String role,
    required String tenantId,
    String? name,
    String? phone,
    List<String>? roles,
  }) async {
    final rolesList = roles ?? [role];
    final data = <String, dynamic>{
      'uid': uid,
      'email': email,
      'role': role,
      'roles': rolesList,
      'tenantId': tenantId,
      'name': name ?? email.split('@').first,
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (phone != null) data['phone'] = phone;
    await _firestore.collection('users').doc(uid).set(
      data,
      SetOptions(merge: true),
    );
  }

  /// 🔹 Busca dados do usuário (usa servidor para garantir dados atuais APK↔Web)
  Future<Map<String, dynamic>> getUser(String uid) async {
    final doc = await _firestore.collection('users').doc(uid).get(
      const GetOptions(source: Source.server),
    );

    if (!doc.exists) {
      throw Exception('Usuário não encontrado no Firestore');
    }

    return doc.data()!;
  }

  /// 🔹 Atualiza apenas alguns campos
  Future<void> updateUser({
    required String uid,
    required Map<String, dynamic> data,
  }) async {
    await _firestore.collection('users').doc(uid).update(data);
  }

  /// 🔹 Atualiza nome do usuário (helper)
  Future<void> updateUserName({
    required String uid,
    required String name,
  }) async {
    await _firestore.collection('users').doc(uid).update({
      'name': name,
    });
  }

  /// 🔹 Deleta usuário (caso precise no futuro)
  Future<void> deleteUser(String uid) async {
    await _firestore.collection('users').doc(uid).delete();
  }

  /// 🔹 Lista todos os usuários do tenant (para filtrar por role/roles em memória).
  /// Suporta documentos com "role" ou apenas "roles" (ex.: clientes com roles: ['client']).
  Future<List<Map<String, dynamic>>> getUsersByTenant(String tenantId) async {
    if (tenantId.isEmpty) {
      debugPrint('[getUsersByTenant] tenantId vazio, retornando []');
      return [];
    }
    try {
      final snapshot = await _firestore
          .collection('users')
          .where('tenantId', isEqualTo: tenantId)
          .limit(100)
          .get(const GetOptions(source: Source.server));
      final list = snapshot.docs.map((doc) {
        final data = doc.data();
        data['uid'] = doc.id;
        return data;
      }).toList();
      debugPrint('[getUsersByTenant] tenantId=$tenantId docs=${snapshot.docs.length}');
      for (final e in list) {
        debugPrint('  -> uid=${e['uid']} role=${e['role']} roles=${e['roles']}');
      }
      return list;
    } catch (e, st) {
      debugPrint('[getUsersByTenant] ERRO tenantId=$tenantId: $e');
      debugPrint('$st');
      rethrow;
    }
  }

  /// 🔹 Lista usuários do tenant por role (ex.: clientes do salão).
  Future<List<Map<String, dynamic>>> getUsersByTenantAndRole({
    required String tenantId,
    required String role,
  }) async {
    if (tenantId.isEmpty || role.isEmpty) return [];
    final snapshot = await _firestore
        .collection('users')
        .where('tenantId', isEqualTo: tenantId)
        .where('role', isEqualTo: role)
        .limit(50)
        .get(const GetOptions(source: Source.server));
    return snapshot.docs.map((doc) {
      final data = doc.data();
      data['uid'] = doc.id;
      return data;
    }).toList();
  }
}