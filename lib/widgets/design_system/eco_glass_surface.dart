import 'dart:ui';

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Translucent glassmorphic surface with crisp specular highlight border.
///
/// Set [enableBlur] to true only on focal/floating containers (such as docks or
/// hero overlays) so scrolling lists remain fast on budget Android hardware.
class EcoGlassSurface extends StatelessWidget {
  const EcoGlassSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    this.borderRadius = AppRadii.pill,
    this.tintColor = AppColors.glassMint,
    this.borderColor = AppColors.glassBorder,
    this.enableBlur = false,
    this.blurSigma = 8,
    this.shadows,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color tintColor;
  final Color borderColor;
  final bool enableBlur;
  final double blurSigma;
  final List<BoxShadow>? shadows;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);

    final inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: tintColor,
        borderRadius: radius,
        border: Border.all(color: borderColor, width: 1.1),
      ),
      child: child,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadows,
      ),
      child: enableBlur
          ? ClipRRect(
              borderRadius: radius,
              child: BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: blurSigma,
                  sigmaY: blurSigma,
                ),
                child: inner,
              ),
            )
          : inner,
    );
  }
}
