import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Green primary CTA button to submit the waste report.
class SubmitReportButton extends StatelessWidget {
  const SubmitReportButton({
    super.key,
    required this.onPressed,
    this.isReady = true,
    this.isSubmitting = false,
  });

  final VoidCallback onPressed;
  final bool isReady;
  final bool isSubmitting;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: isReady && !isSubmitting
              ? const [
                  AppColors.vibrantEmerald,
                  AppColors.primaryGreen,
                  AppColors.deepForest,
                ]
              : const [
                  Color(0xFF4CA87F),
                  Color(0xFF2D855F),
                ],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppColors.primaryButtonShadow,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isSubmitting ? null : onPressed,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isSubmitting)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.3,
                      color: Colors.white,
                    ),
                  )
                else
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    color: Colors.white,
                    size: 21,
                  ),
                const SizedBox(width: 10),
                Text(
                  isSubmitting ? 'Submitting Report...' : 'Submit Report',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
