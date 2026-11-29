import 'package:convertly_mobile/core/constants/app_radius.dart';
import 'package:convertly_mobile/core/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Accessible, static skeleton placeholder (respects reduced motion, no flashy shimmer).
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    required this.width,
    required this.height,
    super.key,
    this.borderRadius = AppRadius.smAll,
  });

  final double width;
  final double height;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ExcludeSemantics(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: colors.border.withValues(alpha: 0.45),
          borderRadius: borderRadius,
        ),
      ),
    );
  }
}
