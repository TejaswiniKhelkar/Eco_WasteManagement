import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// 3D-inspired emerald gradient CTA button with tactile press animation to
/// submit a waste report.
class SubmitReportButton extends StatefulWidget {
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
  State<SubmitReportButton> createState() => _SubmitReportButtonState();
}

class _SubmitReportButtonState extends State<SubmitReportButton> {
  bool _isPressed = false;

  void _setPressed(bool value) {
    if (_isPressed == value) return;
    setState(() => _isPressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : AppMotion.fast;
    final active = widget.isReady && !widget.isSubmitting;
    final radius = BorderRadius.circular(AppRadii.xl);

    return Listener(
      onPointerDown: (_) {
        if (!widget.isSubmitting) _setPressed(true);
      },
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _isPressed ? AppMotion.pressScale : 1.0,
        duration: duration,
        curve: AppMotion.standardCurve,
        child: AnimatedContainer(
          duration: duration,
          curve: AppMotion.standardCurve,
          decoration: BoxDecoration(
            gradient: active
                ? AppGradients.emeraldCta
                : const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF53AD85),
                      Color(0xFF31845F),
                    ],
                  ),
            borderRadius: radius,
            border: Border.all(
              color: active
                  ? AppColors.vibrantEmerald.withValues(alpha: 0.45)
                  : AppColors.softMintBorder.withValues(alpha: 0.35),
            ),
            boxShadow: _isPressed
                ? AppShadows.emeraldCtaPressed
                : AppShadows.emeraldCta,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.xl - 1),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: Colors.white.withValues(alpha: 0.36),
                    width: 1.4,
                  ),
                  bottom: BorderSide(
                    color: AppColors.depthBevelGreen,
                    width: _isPressed ? 1.5 : 4.0,
                  ),
                ),
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.isSubmitting ? null : widget.onPressed,
                  borderRadius: radius,
                  splashColor: Colors.white.withValues(alpha: 0.14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedSwitcher(
                          duration: duration,
                          child: widget.isSubmitting
                              ? const SizedBox(
                                  key: ValueKey<String>('submitting'),
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.3,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.check_circle_outline_rounded,
                                  key: ValueKey<String>('idle'),
                                  color: Colors.white,
                                  size: 22,
                                ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          widget.isSubmitting
                              ? 'Submitting Report...'
                              : 'Submit Report',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.15,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
