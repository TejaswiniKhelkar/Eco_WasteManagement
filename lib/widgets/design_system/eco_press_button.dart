import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Lightweight tactile press micro-interaction wrapper that gently scales
/// down on pointer press without fighting parent [InkWell] taps.
class EcoPressScale extends StatefulWidget {
  const EcoPressScale({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = AppMotion.pressScale,
    this.listenOnly = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;

  /// When true, only tracks pointer down/up/cancel for visual press compression
  /// while allowing inner [InkWell] or button widgets to handle taps.
  final bool listenOnly;

  @override
  State<EcoPressScale> createState() => _EcoPressScaleState();
}

class _EcoPressScaleState extends State<EcoPressScale> {
  bool _isPressed = false;

  void _setPressed(bool value) {
    if (_isPressed == value) return;
    setState(() => _isPressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : AppMotion.fast;

    final scaled = AnimatedScale(
      scale: _isPressed ? widget.pressedScale : 1.0,
      duration: duration,
      curve: AppMotion.standardCurve,
      child: widget.child,
    );

    if (widget.listenOnly) {
      return Listener(
        onPointerDown: (_) => _setPressed(true),
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: scaled,
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: widget.onTap,
      child: scaled,
    );
  }
}
