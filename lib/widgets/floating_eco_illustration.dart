import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Lightweight, 3D-inspired floating eco sphere and leaf emblem.
///
/// Uses a single low-cost [AnimationController] with sine-wave transforms and
/// respects [MediaQuery.disableAnimationsOf] and [TickerMode].
class FloatingEcoIllustration extends StatefulWidget {
  const FloatingEcoIllustration({
    super.key,
    this.size = 86,
  });

  final double size;

  @override
  State<FloatingEcoIllustration> createState() =>
      _FloatingEcoIllustrationState();
}

class _FloatingEcoIllustrationState extends State<FloatingEcoIllustration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppMotion.ambientFloat,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isCurrentRoute = ModalRoute.isCurrentOf(context) ?? true;
    final tickerEnabled = TickerMode.valuesOf(context).enabled;

    if (disableAnimations || !isCurrentRoute || !tickerEnabled) {
      _controller.stop();
      if (disableAnimations) {
        _controller.value = 0.25;
      }
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;

    return SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final phase = _controller.value * 2 * math.pi;
          final bobOffset = math.sin(phase) * (size * 0.045);
          final leafTilt = math.cos(phase) * 0.06;
          final shadowScale = 1.0 - (math.sin(phase) * 0.06);

          return Stack(
            alignment: Alignment.center,
            children: [
              // Soft ground shadow that responds inversely to float height.
              Positioned(
                bottom: size * 0.04,
                child: Transform.scale(
                  scaleX: shadowScale,
                  child: Container(
                    width: size * 0.56,
                    height: size * 0.11,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.deepForest.withValues(alpha: 0.18),
                          blurRadius: 10,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // Outer translucent eco aura ring.
              Container(
                width: size * 0.86,
                height: size * 0.86,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.emeraldGlow.withValues(alpha: 0.24),
                      AppColors.mintSurface.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
              // Floating 3D eco badge + sculpted leaf.
              Transform.translate(
                offset: Offset(0, bobOffset),
                child: Transform.rotate(
                  angle: leafTilt,
                  child: Container(
                    width: size * 0.68,
                    height: size * 0.68,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.emeraldGlow,
                          AppColors.vibrantEmerald,
                          AppColors.deepForest,
                        ],
                        stops: [0.0, 0.42, 1.0],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.72),
                        width: 1.6,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.deepForest.withValues(alpha: 0.26),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: CustomPaint(
                      painter: _FloatingLeafOrbPainter(),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FloatingLeafOrbPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Specular 3D highlight dome on upper-left quadrant.
    final highlightPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.48, -0.52),
        radius: 0.72,
        colors: [
          Colors.white.withValues(alpha: 0.42),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawCircle(center, size.width / 2, highlightPaint);

    // Orbital recycle accent arc.
    final orbitPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * 0.055;
    final orbitRect = Rect.fromCircle(center: center, radius: size.width * 0.34);
    canvas.drawArc(orbitRect, -math.pi * 0.75, math.pi * 0.65, false, orbitPaint);
    canvas.drawArc(orbitRect, math.pi * 0.25, math.pi * 0.55, false, orbitPaint);

    // Center raised leaf glyph.
    final leafPath = Path()
      ..moveTo(center.dx + size.width * 0.14, center.dy - size.height * 0.18)
      ..quadraticBezierTo(
        center.dx + size.width * 0.22,
        center.dy + size.height * 0.12,
        center.dx - size.width * 0.12,
        center.dy + size.height * 0.18,
      )
      ..quadraticBezierTo(
        center.dx - size.width * 0.20,
        center.dy - size.height * 0.12,
        center.dx + size.width * 0.14,
        center.dy - size.height * 0.18,
      )
      ..close();

    final leafPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white,
          AppColors.softMint,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawPath(leafPath, leafPaint);

    // Delicate leaf vein.
    final veinPaint = Paint()
      ..color = AppColors.primaryGreen.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * 0.038;
    canvas.drawLine(
      Offset(center.dx - size.width * 0.08, center.dy + size.height * 0.11),
      Offset(center.dx + size.width * 0.07, center.dy - size.height * 0.08),
      veinPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
