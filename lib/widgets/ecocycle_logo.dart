import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Branded 3D-inspired EcoCycle emblem and wordmark.
class EcoCycleLogo extends StatelessWidget {
  const EcoCycleLogo({
    super.key,
    this.markSize = 42,
    this.showTagline = true,
  });

  final double markSize;
  final bool showTagline;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: markSize,
          height: markSize,
          decoration: BoxDecoration(
            gradient: AppGradients.forestBadge3d,
            borderRadius: BorderRadius.circular(markSize * 0.33),
            border: Border.all(
              color: AppColors.emeraldGlow.withValues(alpha: 0.45),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.deepForest.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: AppColors.emeraldGlow.withValues(alpha: 0.22),
                blurRadius: 8,
                offset: const Offset(0, -1),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(markSize * 0.33 - 1),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Colors.white.withValues(alpha: 0.52),
                    width: 1.2,
                  ),
                  bottom: const BorderSide(
                    color: AppColors.depthBevelGreen,
                    width: 2.5,
                  ),
                ),
              ),
              child: CustomPaint(
                painter: _EcoCycleMarkPainter(),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            RichText(
              text: const TextSpan(
                style: TextStyle(
                  fontSize: 21.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.65,
                  height: 1.05,
                ),
                children: [
                  TextSpan(
                    text: 'Eco',
                    style: TextStyle(color: AppColors.deepForest),
                  ),
                  TextSpan(
                    text: 'Cycle',
                    style: TextStyle(color: AppColors.primaryGreen),
                  ),
                ],
              ),
            ),
            if (showTagline) ...[
              const SizedBox(height: 2),
              const Text(
                'SMART WASTE CARE',
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.15,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _EcoCycleMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.29;

    // Subtle top-left gloss spot for 3D depth.
    final sheenPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.55, -0.55),
        radius: 0.85,
        colors: [
          Colors.white.withValues(alpha: 0.28),
          Colors.transparent,
        ],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, sheenPaint);

    final arcPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.94)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.082
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(rect, -math.pi * 0.85, math.pi * 0.72, false, arcPaint);
    canvas.drawArc(rect, math.pi * 0.15, math.pi * 0.72, false, arcPaint);

    // Stylized sculpted leaf silhouette in the center.
    final leafPath = Path()
      ..moveTo(center.dx, center.dy - size.height * 0.18)
      ..quadraticBezierTo(
        center.dx + size.width * 0.19,
        center.dy - size.height * 0.03,
        center.dx,
        center.dy + size.height * 0.18,
      )
      ..quadraticBezierTo(
        center.dx - size.width * 0.19,
        center.dy - size.height * 0.03,
        center.dx,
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
      ).createShader(rect);

    canvas.drawPath(leafPath, leafPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
