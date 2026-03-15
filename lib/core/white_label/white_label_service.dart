import 'package:flutter/material.dart';
import 'package:bellory/core/theme/app_theme.dart';
import 'package:bellory/core/theme/theme_presets.dart';
import 'package:bellory/core/platform_branding/platform_branding_service.dart';
import 'package:bellory/injection/injection.dart';
import 'package:bellory/modules/tenant/domain/entities/white_label_config.dart';
import 'package:bellory/modules/tenant/domain/usecases/get_white_label_config_usecase.dart';
import 'package:bellory/shared/theme/white_label_theme.dart';

/// Serviço que aplica configurações de white label (tema, logo, cores) ao app.
/// Quando nenhum tenant está carregado, usa o branding da plataforma (Master).
class WhiteLabelService extends ChangeNotifier {
  final GetWhiteLabelConfigUseCase _getConfig;

  WhiteLabelConfig _config = const WhiteLabelConfig(name: 'Bellory');
  bool _tenantLoaded = false;

  WhiteLabelService(this._getConfig);

  WhiteLabelConfig get config => _config;

  ThemeData get theme {
    if (_config.themePresetName != null &&
        _config.themePresetName!.isNotEmpty) {
      return AppTheme.buildThemeFromPreset(
        ThemePresets.getPresetByName(_config.themePresetName!),
      );
    }
    Color primary = _config.primaryColor ?? AppTheme.primaryColor;
    if (!_tenantLoaded) {
      primary = getIt<PlatformBrandingService>().primaryColor;
    }
    final secondary = _config.secondaryColor ?? primary;
    final accent = _config.accentColor ?? AppTheme.accentColor;
    return WhiteLabelTheme.buildTenantTheme(
      primary: primary,
      secondary: secondary,
      accent: accent,
      fontFamily: _config.fontFamily,
    );
  }

  Future<void> load(String tenantId) async {
    _config = await _getConfig(tenantId);
    _tenantLoaded = true;
    notifyListeners();
  }

  void clear() {
    _config = const WhiteLabelConfig(name: 'Bellory');
    _tenantLoaded = false;
    notifyListeners();
  }
}

