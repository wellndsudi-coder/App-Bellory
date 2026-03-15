import 'package:equatable/equatable.dart';

/// Configurações da plataforma para o painel Master.
class PlatformSettingsEntity extends Equatable {
  final String platformName;
  final String supportEmail;
  final int defaultTrialDays;
  final String defaultPlan;
  final String platformDomain;
  /// Cor primária do tema (hex, ex: #FF6A00) para login, registro e criar salão.
  final String primaryColorHex;
  /// URL do logo/ícone exibido na página inicial, login, registro e criar salão.
  final String logoUrl;

  const PlatformSettingsEntity({
    this.platformName = 'Bellory',
    this.supportEmail = '',
    this.defaultTrialDays = 30,
    this.defaultPlan = 'basic',
    this.platformDomain = '',
    this.primaryColorHex = 'FF6A00',
    this.logoUrl = '',
  });

  @override
  List<Object?> get props => [
        platformName,
        supportEmail,
        defaultTrialDays,
        defaultPlan,
        platformDomain,
        primaryColorHex,
        logoUrl,
      ];
}
