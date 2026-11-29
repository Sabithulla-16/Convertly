import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Convertly brand mark rendered from the Stitch SVG asset.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/images/brand_mark.svg',
      width: size,
      height: size,
      semanticsLabel: 'Convertly logo',
    );
  }
}
