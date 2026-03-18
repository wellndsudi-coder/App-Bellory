import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:bellory/core/config/plan_config.dart';

class TenantRemoteDataSource {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const _chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  Future<String> createTenant({
    required String name,
    required String ownerId,
    String? logoUrl,
    String? address,
    String? city,
  }) async {
    final doc = _firestore.collection('tenants').doc();
    final inviteCode = _generateInviteCode();
    final now = DateTime.now();
    final expireDate = now.add(Duration(days: PlanConfig.trialDays(PlanConfig.trial)));

    await doc.set({
      'name': name,
      'ownerId': ownerId,
      'status': 'active',
      'logoUrl': logoUrl,
      'address': address,
      'city': city,
      'inviteCode': inviteCode,
      'createdAt': now,
      'plan': PlanConfig.trial,
      'planStartDate': now,
      'planExpireDate': expireDate,
      'isTrial': true,
      'expiresAt': expireDate,
    });

    return doc.id;
  }

  String _generateInviteCode() {
    final r = Random();
    return List.generate(6, (_) => _chars[r.nextInt(_chars.length)]).join();
  }

  Future<DocumentSnapshot<Map<String, dynamic>>?> getTenantByInviteCode(
      String code) async {
    final snapshot = await _firestore
        .collection('tenants')
        .where('inviteCode', isEqualTo: code.toUpperCase())
        .where('status', isEqualTo: 'active')
        .limit(1)
        .get(const GetOptions(source: Source.server));

    if (snapshot.docs.isEmpty) return null;
    return snapshot.docs.first;
  }

  /// Upload logo usando bytes (compatível com Web e APK).
  /// Evita dart:io File, que não existe na web.
  /// Em caso de 404: ative o Storage no Firebase Console (Storage > Começar).
  Future<String> uploadLogo({
    required String tenantId,
    required Uint8List bytes,
  }) async {
    try {
      final ref = FirebaseStorage.instance
          .ref()
          .child('tenants/$tenantId/logo.jpg');

      await ref.putData(
        bytes,
        SettableMetadata(contentType: 'image/jpeg'),
      );

      return await ref.getDownloadURL();
    } on FirebaseException catch (e) {
      if (e.code == 'object-not-found' ||
          e.code == 'storage/object-not-found' ||
          e.message?.contains('404') == true) {
        throw Exception(
          'Falha no upload do logo. Ative o Firebase Storage no Console '
          '(Storage > Começar) e verifique as regras do bucket.',
        );
      }
      throw Exception('Upload do logo falhou: ${e.message ?? e.code}');
    }
  }

  /// Busca tenant (usa servidor para garantir dados criados na web apareçam no APK)
  Future<DocumentSnapshot<Map<String, dynamic>>> getTenant(
      String tenantId) {
    return _firestore
        .collection('tenants')
        .doc(tenantId)
        .get(const GetOptions(source: Source.server));
  }

  Future<void> updateTenantConfig({
    required String tenantId,
    String? name,
    String? logoUrl,
    String? primaryColor,
    String? secondaryColor,
    String? accentColor,
    String? themePresetName,
    String? address,
    String? city,
    String? phone,
    String? description,
    Map<String, dynamic>? openingHours,
    bool? appointmentRequiresConfirmation,
  }) async {
    final updates = <String, dynamic>{};
    if (name != null) updates['name'] = name;
    if (logoUrl != null) updates['logoUrl'] = logoUrl;
    if (primaryColor != null) updates['primaryColor'] = primaryColor;
    if (secondaryColor != null) updates['secondaryColor'] = secondaryColor;
    if (accentColor != null) updates['accentColor'] = accentColor;
    if (themePresetName != null) updates['themePresetName'] = themePresetName;
    if (address != null) updates['address'] = address;
    if (city != null) updates['city'] = city;
    if (phone != null) updates['phone'] = phone;
    if (description != null) updates['description'] = description;
    if (openingHours != null) updates['openingHours'] = openingHours;
    if (appointmentRequiresConfirmation != null) updates['appointmentRequiresConfirmation'] = appointmentRequiresConfirmation;
    if (updates.isEmpty) return;
    await _firestore.collection('tenants').doc(tenantId).update(updates);
  }

  Future<void> updatePlan({
    required String tenantId,
    required String plan,
  }) async {
    final isTrial = plan == PlanConfig.trial;
    final trialDaysCount = PlanConfig.trialDays(plan);
    final now = DateTime.now();
    final expireDate = trialDaysCount > 0
        ? now.add(Duration(days: trialDaysCount))
        : null;

    await _firestore.collection('tenants').doc(tenantId).update({
      'plan': plan,
      'planStartDate': now,
      'planExpireDate': expireDate,
      'isTrial': isTrial,
      'expiresAt': expireDate,
    });
  }
}
