import 'package:flutter/material.dart';

/// Semantic color tokens for Convertly, derived strictly from the UI spec.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.primary,
    required this.forestGreen,
    required this.secondaryGreen,
    required this.background,
    required this.cardBackground,
    required this.elevatedCard,
    required this.primaryText,
    required this.secondaryText,
    required this.border,
    required this.onPrimary,
    required this.selectedBackground,
    required this.error,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.warning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.info,
    required this.infoContainer,
    required this.onInfoContainer,
    required this.success,
    required this.cameraScrim,
  });

  final Color primary;
  final Color forestGreen;
  final Color secondaryGreen;
  final Color background;
  final Color cardBackground;
  final Color elevatedCard;
  final Color primaryText;
  final Color secondaryText;
  final Color border;
  final Color onPrimary;
  final Color selectedBackground;
  final Color error;
  final Color errorContainer;
  final Color onErrorContainer;
  final Color warning;
  final Color warningContainer;
  final Color onWarningContainer;
  final Color info;
  final Color infoContainer;
  final Color onInfoContainer;
  final Color success;
  final Color cameraScrim;

  static const AppColors light = AppColors(
    primary: Color(0xFF059669),
    forestGreen: Color(0xFF064E3B),
    secondaryGreen: Color(0xFF10B981),
    background: Color(0xFFF8FAFC),
    cardBackground: Color(0xFFFFFFFF),
    elevatedCard: Color(0xFFFFFFFF),
    primaryText: Color(0xFF14231D),
    secondaryText: Color(0xFF64748B),
    border: Color(0xFFD1FAE5),
    onPrimary: Color(0xFFFFFFFF),
    selectedBackground: Color(0xFFECFDF5),
    error: Color(0xFFBA1A1A),
    errorContainer: Color(0xFFFFDAD6),
    onErrorContainer: Color(0xFF410002),
    warning: Color(0xFFB45309),
    warningContainer: Color(0xFFFEF3C7),
    onWarningContainer: Color(0xFF451A03),
    info: Color(0xFF0369A1),
    infoContainer: Color(0xFFE0F2FE),
    onInfoContainer: Color(0xFF0C4A6E),
    success: Color(0xFF16A34A),
    cameraScrim: Color(0x99000000),
  );

  static const AppColors dark = AppColors(
    primary: Color(0xFF10B981),
    forestGreen: Color(0xFF064E3B),
    secondaryGreen: Color(0xFF34D399),
    background: Color(0xFF0B1511),
    cardBackground: Color(0xFF11231B),
    elevatedCard: Color(0xFF183126),
    primaryText: Color(0xFFE7F5ED),
    secondaryText: Color(0xFFA3B8AC),
    border: Color(0xFF254536),
    onPrimary: Color(0xFF052E24),
    selectedBackground: Color(0xFF123D2D),
    error: Color(0xFFF87171),
    errorContainer: Color(0xFF5C1717),
    onErrorContainer: Color(0xFFFEE2E2),
    warning: Color(0xFFFBBF24),
    warningContainer: Color(0xFF452A06),
    onWarningContainer: Color(0xFFFEF3C7),
    info: Color(0xFF38BDF8),
    infoContainer: Color(0xFF0D3349),
    onInfoContainer: Color(0xFFE0F2FE),
    success: Color(0xFF22C55E),
    cameraScrim: Color(0x99000000),
  );

  @override
  AppColors copyWith({
    Color? primary,
    Color? forestGreen,
    Color? secondaryGreen,
    Color? background,
    Color? cardBackground,
    Color? elevatedCard,
    Color? primaryText,
    Color? secondaryText,
    Color? border,
    Color? onPrimary,
    Color? selectedBackground,
    Color? error,
    Color? errorContainer,
    Color? onErrorContainer,
    Color? warning,
    Color? warningContainer,
    Color? onWarningContainer,
    Color? info,
    Color? infoContainer,
    Color? onInfoContainer,
    Color? success,
    Color? cameraScrim,
  }) {
    return AppColors(
      primary: primary ?? this.primary,
      forestGreen: forestGreen ?? this.forestGreen,
      secondaryGreen: secondaryGreen ?? this.secondaryGreen,
      background: background ?? this.background,
      cardBackground: cardBackground ?? this.cardBackground,
      elevatedCard: elevatedCard ?? this.elevatedCard,
      primaryText: primaryText ?? this.primaryText,
      secondaryText: secondaryText ?? this.secondaryText,
      border: border ?? this.border,
      onPrimary: onPrimary ?? this.onPrimary,
      selectedBackground: selectedBackground ?? this.selectedBackground,
      error: error ?? this.error,
      errorContainer: errorContainer ?? this.errorContainer,
      onErrorContainer: onErrorContainer ?? this.onErrorContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      info: info ?? this.info,
      infoContainer: infoContainer ?? this.infoContainer,
      onInfoContainer: onInfoContainer ?? this.onInfoContainer,
      success: success ?? this.success,
      cameraScrim: cameraScrim ?? this.cameraScrim,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) {
      return this;
    }
    return AppColors(
      primary: Color.lerp(primary, other.primary, t) ?? primary,
      forestGreen: Color.lerp(forestGreen, other.forestGreen, t) ?? forestGreen,
      secondaryGreen:
          Color.lerp(secondaryGreen, other.secondaryGreen, t) ?? secondaryGreen,
      background: Color.lerp(background, other.background, t) ?? background,
      cardBackground:
          Color.lerp(cardBackground, other.cardBackground, t) ?? cardBackground,
      elevatedCard:
          Color.lerp(elevatedCard, other.elevatedCard, t) ?? elevatedCard,
      primaryText: Color.lerp(primaryText, other.primaryText, t) ?? primaryText,
      secondaryText:
          Color.lerp(secondaryText, other.secondaryText, t) ?? secondaryText,
      border: Color.lerp(border, other.border, t) ?? border,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t) ?? onPrimary,
      selectedBackground:
          Color.lerp(selectedBackground, other.selectedBackground, t) ??
          selectedBackground,
      error: Color.lerp(error, other.error, t) ?? error,
      errorContainer:
          Color.lerp(errorContainer, other.errorContainer, t) ?? errorContainer,
      onErrorContainer:
          Color.lerp(onErrorContainer, other.onErrorContainer, t) ??
          onErrorContainer,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t) ??
          warningContainer,
      onWarningContainer:
          Color.lerp(onWarningContainer, other.onWarningContainer, t) ??
          onWarningContainer,
      info: Color.lerp(info, other.info, t) ?? info,
      infoContainer:
          Color.lerp(infoContainer, other.infoContainer, t) ?? infoContainer,
      onInfoContainer:
          Color.lerp(onInfoContainer, other.onInfoContainer, t) ??
          onInfoContainer,
      success: Color.lerp(success, other.success, t) ?? success,
      cameraScrim: Color.lerp(cameraScrim, other.cameraScrim, t) ?? cameraScrim,
    );
  }
}

extension AppColorsX on BuildContext {
  AppColors get appColors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
}
