import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:bellory/modules/tenant/domain/entities/white_label_config.dart';

/// Branding da plataforma (login, registro, criar salão) configurável pelo Master.
class PlatformBrandingService extends ChangeNotifier {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const _docPath = 'config';

  /// Cor padrão da tela de login (rose/bellory), não laranja.
  static const String _defaultPrimaryHex = 'B76E79';
  static const Color _defaultPrimaryColor = Color(0xFFB76E79);

  String _platformName = 'Bellory';
  String _primaryColorHex = _defaultPrimaryHex;
  String _logoUrl = '';
  bool _loaded = false;

  String get platformName => _platformName;
  String get primaryColorHex => _primaryColorHex;
  String get logoUrl => _logoUrl;
  bool get loaded => _loaded;

  Color get primaryColor =>
      WhiteLabelConfig.parseColor(_primaryColorHex) ?? _defaultPrimaryColor;

  /// Carrega configurações do Firestore (platform_config/config).
  Future<void> load() async {
    try {
      final doc = await _firestore
          .collection('platform_config')
          .doc(_docPath)
          .get(const GetOptions(source: Source.server));
      final d = doc.data();
      if (d != null) {
        _platformName = d['platformName'] as String? ?? 'Bellory';
        _primaryColorHex =
            (d['primaryColorHex'] as String?)?.replaceFirst('#', '') ?? _defaultPrimaryHex;
        _logoUrl = d['logoUrl'] as String? ?? '';
      }
    } catch (_) {
      // mantém defaults
    }
    _loaded = true;
    notifyListeners();
  }

  /// Atualiza em memória (após Master salvar).
  void updateFromSettings({
    String? platformName,
    String? primaryColorHex,
    String? logoUrl,
  }) {
    if (platformName != null) _platformName = platformName;
    if (primaryColorHex != null) _primaryColorHex = primaryColorHex.replaceFirst('#', '');
    if (logoUrl != null) _logoUrl = logoUrl;
    notifyListeners();
  }
}

