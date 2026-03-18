import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_update_reload_stub.dart'
    if (dart.library.html) 'app_update_reload_web.dart' as reload;

/// Compara versões no formato "1.0.0" (semântico). Retorna < 0 se a < b, 0 se iguais, > 0 se a > b.
int _compareVersions(String a, String b) {
  final partsA = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final partsB = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final len = partsA.length > partsB.length ? partsA.length : partsB.length;
  for (var i = 0; i < len; i++) {
    final va = i < partsA.length ? partsA[i] : 0;
    final vb = i < partsB.length ? partsB[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}

/// Verifica no Firestore se há atualização e, se houver, mostra diálogo.
/// Firestore: collection platform_config, doc app_version com campos opcionais:
/// - minVersion: versão mínima obrigatória (ex: "1.0.1")
/// - latestVersion: última versão disponível (ex: "1.0.1")
/// - androidStoreUrl: link da Play Store (opcional)
/// - iosStoreUrl: link da App Store (opcional)
Future<void> checkForUpdate(BuildContext context) async {
  if (!context.mounted) return;
  try {
    final info = await PackageInfo.fromPlatform();
    final current = info.version;

    final doc = await FirebaseFirestore.instance
        .collection('platform_config')
        .doc('app_version')
        .get(const GetOptions(source: Source.server));

    final d = doc.data();
    if (d == null) return;

    final minVersion = d['minVersion'] as String?;
    final latestVersion = d['latestVersion'] as String?;
    final androidStoreUrl = d['androidStoreUrl'] as String?;
    final iosStoreUrl = d['iosStoreUrl'] as String?;

    if (minVersion != null && minVersion.isNotEmpty && _compareVersions(current, minVersion) < 0) {
      if (!context.mounted) return;
      await _showDialog(
        context,
        title: 'Atualização obrigatória',
        message: 'Uma nova versão do app está disponível. Atualize para continuar.',
        forceUpdate: true,
        isWeb: kIsWeb,
        androidStoreUrl: androidStoreUrl,
        iosStoreUrl: iosStoreUrl,
      );
      return;
    }

    if (latestVersion != null &&
        latestVersion.isNotEmpty &&
        _compareVersions(current, latestVersion) < 0) {
      if (!context.mounted) return;
      await _showDialog(
        context,
        title: 'Nova versão disponível',
        message: 'Há uma atualização disponível. Recomendamos atualizar.',
        forceUpdate: false,
        isWeb: kIsWeb,
        androidStoreUrl: androidStoreUrl,
        iosStoreUrl: iosStoreUrl,
      );
    }
  } catch (_) {
    // Falha silenciosa (rede, doc não existe, etc.)
  }
}

Future<void> _showDialog(
  BuildContext context, {
  required String title,
  required String message,
  required bool forceUpdate,
  required bool isWeb,
  String? androidStoreUrl,
  String? iosStoreUrl,
}) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: !forceUpdate,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        if (!forceUpdate)
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Depois'),
          ),
        FilledButton(
          onPressed: () async {
            Navigator.of(ctx).pop();
            if (isWeb) {
              reload.reloadPage();
              return;
            }
            final url = defaultTargetPlatform == TargetPlatform.android
                ? androidStoreUrl
                : iosStoreUrl;
            final uri = url != null && url.isNotEmpty ? Uri.tryParse(url) : null;
            if (uri != null && await canLaunchUrl(uri)) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            }
          },
          child: Text(isWeb ? 'Recarregar página' : 'Atualizar'),
        ),
      ],
    ),
  );
}

