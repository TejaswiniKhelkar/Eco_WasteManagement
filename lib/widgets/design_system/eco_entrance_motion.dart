import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Smooth, lightweight one-shot staggered entrance transition (fade + slight rise).
///
/// Honors [MediaQuery.disableAnimationsOf] and completes cleanly so layout
/// performance and widget test settling remain fast.
class EcoEntranceTransition extends StatefulWidget {
  const EcoEntranceTransition({
    super.key,
    required this.child,
    this.order = 0,
    this.slideOffset = 14,
  });

  final Widget child;
  final int order;
  final double slideOffset;

  @override
  State<EcoEntranceTransition> createState() => _EcoEntranceTransitionState();
}

class _EcoEntranceTransitionState extends State<EcoEntranceTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _opacity;
  late Animation<Offset> _offset;
  bool _hasStarted = false;

  @override
  void initState() {
    super.initState();
    final delayFraction = (widget.order * 0.12).clamp(0.0, 0.45);
    final totalDuration = Duration(
      milliseconds: AppMotion.entrance.inMilliseconds + widget.order * 70,
    );

    _controller = AnimationController(
      vsync: this,
      duration: totalDuration,
    );

    final curved = CurvedAnimation(
      parent: _controller,
      curve: Interval(
        delayFraction,
        1.0,
        curve: AppMotion.standardCurve,
      ),
    );

    _opacity = curved;
    _offset = Tween<Offset>(
      begin: Offset(0, widget.slideOffset / 240),
      end: Offset.zero,
    ).animate(curved);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1.0;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _offset,
        child: widget.child,
      ),
    );
  }
}
