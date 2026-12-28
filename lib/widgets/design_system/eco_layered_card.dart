import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'eco_press_button.dart';

/// 3D-inspired layered surface card with subtle specular rim, bottom depth bevel,
/// soft shadow, and optional tactile press interaction.
class EcoLayeredCard extends StatelessWidget {
  const EcoLayeredCard({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius = AppRadii.xl,
    this.gradient = AppGradients.layeredSurface,
    this.borderColor = AppColors.softMintBorder,
    this.shadows,
    this.showBottomBevel = true,
    this.bevelColor = const Color(0xFFD6EFE1),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final Gradient gradient;
  final Color borderColor;
  final List<BoxShadow>? shadows;
  final bool showBottomBevel;
  final Color bevelColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);

    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: shadows ?? AppShadows.layeredCard,
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: gradient,
          border: Border.all(color: borderColor, width: 1.1),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius - 1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              // Subtle top-left specular sheen & optional 3D underside lip.
              border: Border(
                top: BorderSide(
                  color: Colors.white.withValues(alpha: 0.9),
                  width: 1.4,
                ),
                bottom: showBottomBevel
                    ? BorderSide(color: bevelColor, width: 3.0)
                    : BorderSide.none,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: onTap != null
                  ? InkWell(
                      onTap: onTap,
                      borderRadius: radius,
                      splashColor:
                          AppColors.vibrantEmerald.withValues(alpha: 0.08),
                      highlightColor:
                          AppColors.mintSurface.withValues(alpha: 0.45),
                      child: Padding(
                        padding: padding ?? EdgeInsets.zero,
                        child: child,
                      ),
                    )
                  : Padding(
                      padding: padding ?? EdgeInsets.zero,
                      child: child,
                    ),
            ),
          ),
        ),
      ),
    );

    if (onTap != null) {
      surface = EcoPressScale(
        onTap: null,
        listenOnly: true,
        child: surface,
      );
    }

    return surface;
  }
}
