import 'package:bellory/modules/tenant/domain/entities/white_label_config.dart';
import 'package:bellory/modules/tenant/infra/datasources/tenant_remote_datasource.dart';

class GetWhiteLabelConfigUseCase {
  final TenantRemoteDataSource _tenantRemote;

  GetWhiteLabelConfigUseCase(this._tenantRemote);

  Future<WhiteLabelConfig> call(String tenantId) async {
    final snapshot = await _tenantRemote.getTenant(tenantId);
    final data = snapshot.data();
    if (data == null) {
      return const WhiteLabelConfig(name: 'Bellory');
    }

    final name = data['name'] as String? ?? 'Bellory';
    final logoUrl = data['logoUrl'] as String?;
    final primaryColor = WhiteLabelConfig.parseColor(data['primaryColor'] as String?);
    final secondaryColor = WhiteLabelConfig.parseColor(data['secondaryColor'] as String?);
    final accentColor = WhiteLabelConfig.parseColor(data['accentColor'] as String?);
    final fontFamily = data['fontFamily'] as String?;
    final themePresetName = data['themePresetName'] as String?;

    return WhiteLabelConfig(
      name: name,
      logoUrl: logoUrl,
      primaryColor: primaryColor,
      secondaryColor: secondaryColor,
      accentColor: accentColor,
      fontFamily: fontFamily,
      themePresetName: themePresetName,
    );
  }
}

