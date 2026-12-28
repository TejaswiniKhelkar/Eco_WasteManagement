import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Animated 3D-inspired circular progress gauge for cleanliness metrics.
///
/// When [score] is `null` (verified data not yet available), smoothly animates
/// a segmented calibration arc while clearly presenting `'N/A'` / `'Pending'`
/// without fabricating any percentage.
class EcoAnimatedProgressRing extends StatelessWidget {
  const EcoAnimatedProgressRing({
    super.key,
    required this.score,
    this.size = 104,
  });

  final int? score;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hasScore = score != null;
    final targetProgress =
        hasScore ? (score!.clamp(0, 100)) / 100.0 : 0.24;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: targetProgress),
        duration:
            disableAnimations ? Duration.zero : AppMotion.progressSweep,
        curve: AppMotion.emphasisCurve,
        builder: (context, animatedValue, _) {
          final displayScore = hasScore
              ? ((animatedValue / (targetProgress == 0 ? 1 : targetProgress)) *
                      score!)
                  .round()
                  .clamp(0, 100)
              : null;

          return DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: AppColors.deepForest.withValues(alpha: 0.10),
                  blurRadius: 16,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.9),
                  blurRadius: 4,
                  offset: const Offset(-2, -2),
                ),
              ],
            ),
            child: CustomPaint(
              painter: _EcoRingPainter(
                progress: animatedValue,
                isPending: !hasScore,
              ),
              child: Center(
                child: Container(
                  width: size * 0.66,
                  height: size * 0.66,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Colors.white,
                        AppColors.mintGlow,
                      ],
                    ),
                    border: Border.all(
                      color: AppColors.subtleDivider,
                      width: 1,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        hasScore ? '$displayScore%' : 'N/A',
                        style: TextStyle(
                          fontSize: hasScore ? size * 0.22 : size * 0.19,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                          letterSpacing: -0.6,
                          color: hasScore
                              ? AppColors.deepForest
                              : AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasScore ? 'Clean' : 'Pending',
                        style: TextStyle(
                          fontSize: size * 0.105,
                          fontWeight: FontWeight.w600,
                          color: hasScore
                              ? AppColors.primaryGreen
                              : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EcoRingPainter extends CustomPainter {
  const _EcoRingPainter({
    required this.progress,
    required this.isPending,
  });

  final double progress;
  final bool isPending;

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.11;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2 - 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Recessed track with subtle depth tint.
    final trackPaint = Paint()
      ..color = isPending ? const Color(0xFFEBF3EE) : AppColors.mintSurface
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;

    if (isPending) {
      // Soft segmented emerald calibration arc indicating awaiting verified data.
      final pendingPaint = Paint()
        ..color = AppColors.softMintBorder
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = strokeWidth * 0.72;
      final sweep = math.pi * 1.45 * (progress / 0.24).clamp(0.0, 1.0);
      const segments = 6;
      final step = sweep / segments;
      for (var i = 0; i < segments; i++) {
        canvas.drawArc(
          rect,
          -math.pi * 0.85 + i * step,
          step * 0.52,
          false,
          pendingPaint,
        );
      }
      return;
    }

    final progressPaint = Paint()
      ..shader = const SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: 1.5 * math.pi,
        colors: [
          AppColors.emeraldGlow,
          AppColors.vibrantEmerald,
          AppColors.primaryGreen,
          AppColors.deepForest,
        ],
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    canvas.drawArc(
      rect,
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      progressPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _EcoRingPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.isPending != isPending;
}
