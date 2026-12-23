import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Branded EcoCycle emblem and wordmark.
class EcoCycleLogo extends StatelessWidget {
  const EcoCycleLogo({
    super.key,
    this.markSize = 40,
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
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.vibrantEmerald,
                AppColors.deepForest,
              ],
            ),
            borderRadius: BorderRadius.circular(markSize * 0.32),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryGreen.withValues(alpha: 0.24),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: CustomPaint(
            painter: _EcoCycleMarkPainter(),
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
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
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
                  letterSpacing: 1.1,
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

    final arcPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.92)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.085
      ..strokeCap = StrokeCap.round;

    final rect = Rect.fromCircle(center: center, radius: radius);
    // Two circular cycle arcs forming an eco loop around the center leaf.
    canvas.drawArc(rect, -math.pi * 0.85, math.pi * 0.72, false, arcPaint);
    canvas.drawArc(rect, math.pi * 0.15, math.pi * 0.72, false, arcPaint);

    // Stylized leaf silhouette in the center.
    final leafPath = Path()
      ..moveTo(center.dx, center.dy - size.height * 0.17)
      ..quadraticBezierTo(
        center.dx + size.width * 0.18,
        center.dy - size.height * 0.03,
        center.dx,
        center.dy + size.height * 0.17,
      )
      ..quadraticBezierTo(
        center.dx - size.width * 0.18,
        center.dy - size.height * 0.03,
        center.dx,
        center.dy - size.height * 0.17,
      )
      ..close();

    final leafPaint = Paint()
      ..color = const Color(0xFFD8F3DC)
      ..style = PaintingStyle.fill;

    canvas.drawPath(leafPath, leafPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
