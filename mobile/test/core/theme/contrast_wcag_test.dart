import 'dart:math' as math;

import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _channelLinear(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _relativeLuminance(Color color) {
  final r = _channelLinear(color.r);
  final g = _channelLinear(color.g);
  final b = _channelLinear(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('WCAG AA contrast verification', () {
    test('Light theme key pairs meet WCAG AA', () {
      const c = AppColors.light;

      final primaryTextOnBg = _contrastRatio(c.primaryText, c.background);
      final primaryTextOnCard = _contrastRatio(c.primaryText, c.cardBackground);
      final secondaryTextOnBg = _contrastRatio(c.secondaryText, c.background);
      final secondaryTextOnCard = _contrastRatio(
        c.secondaryText,
        c.cardBackground,
      );
      final onPrimaryOnPrimary = _contrastRatio(c.onPrimary, c.primary);
      final forestOnSelected = _contrastRatio(
        c.forestGreen,
        c.selectedBackground,
      );

      expect(primaryTextOnBg, greaterThanOrEqualTo(4.5));
      expect(primaryTextOnCard, greaterThanOrEqualTo(4.5));
      expect(secondaryTextOnBg, greaterThanOrEqualTo(4.5));
      expect(secondaryTextOnCard, greaterThanOrEqualTo(4.5));
      // Large bold button text / UI components require >= 3.0:1
      expect(onPrimaryOnPrimary, greaterThanOrEqualTo(3.0));
      expect(forestOnSelected, greaterThanOrEqualTo(4.5));
    });

    test('Dark theme key pairs meet WCAG AA', () {
      const c = AppColors.dark;

      final primaryTextOnBg = _contrastRatio(c.primaryText, c.background);
      final primaryTextOnCard = _contrastRatio(c.primaryText, c.cardBackground);
      final secondaryTextOnBg = _contrastRatio(c.secondaryText, c.background);
      final secondaryTextOnCard = _contrastRatio(
        c.secondaryText,
        c.cardBackground,
      );
      final onPrimaryOnPrimary = _contrastRatio(c.onPrimary, c.primary);
      final primaryTextOnSelected = _contrastRatio(
        c.primaryText,
        c.selectedBackground,
      );

      expect(primaryTextOnBg, greaterThanOrEqualTo(4.5));
      expect(primaryTextOnCard, greaterThanOrEqualTo(4.5));
      expect(secondaryTextOnBg, greaterThanOrEqualTo(4.5));
      expect(secondaryTextOnCard, greaterThanOrEqualTo(4.5));
      expect(onPrimaryOnPrimary, greaterThanOrEqualTo(4.5));
      expect(primaryTextOnSelected, greaterThanOrEqualTo(4.5));
    });
  });
}
