import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Green primary CTA button to submit the waste report draft.
class SubmitReportButton extends StatelessWidget {
  const SubmitReportButton({
    super.key,
    required this.onPressed,
    this.isReady = true,
  });

  final VoidCallback onPressed;
  final bool isReady;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: isReady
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
          onTap: onPressed,
          borderRadius: BorderRadius.circular(18),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: Colors.white,
                  size: 21,
                ),
                SizedBox(width: 10),
                Text(
                  'Submit Report',
                  style: TextStyle(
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
