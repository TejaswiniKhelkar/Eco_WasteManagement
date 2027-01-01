import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/design_system/design_system.dart';
import '../widgets/ecocycle_logo.dart';
import '../widgets/floating_eco_illustration.dart';

/// Animated one-time startup welcome/splash screen for EcoCycle.
///
/// Automatically advances to the authentication gate or main workspace once
/// after [displayDuration] and respects reduced-motion preferences.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.onContinue,
    this.displayDuration = const Duration(milliseconds: 1600),
  });

  final VoidCallback onContinue;
  final Duration displayDuration;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;
  Timer? _autoNavigateTimer;
  bool _hasContinued = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: AppMotion.entrance,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _entranceController,
      curve: AppMotion.standardCurve,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(_fadeAnimation);

    _entranceController.forward();
    _autoNavigateTimer = Timer(widget.displayDuration, _completeOnce);
  }

  void _completeOnce() {
    if (_hasContinued || !mounted) return;
    _hasContinued = true;
    _autoNavigateTimer?.cancel();
    widget.onContinue();
  }

  @override
  void dispose() {
    _autoNavigateTimer?.cancel();
    _entranceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final fade = disableAnimations
        ? const AlwaysStoppedAnimation<double>(1.0)
        : _fadeAnimation;
    final slide = disableAnimations
        ? const AlwaysStoppedAnimation<Offset>(Offset.zero)
        : _slideAnimation;

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: AppGradients.screenBackdrop,
        ),
        child: Stack(
          children: [
            Positioned(
              top: -90,
              right: -70,
              child: IgnorePointer(
                child: Container(
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.emeraldGlow.withValues(alpha: 0.22),
                        AppColors.emeraldGlow.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -100,
              left: -60,
              child: IgnorePointer(
                child: Container(
                  width: 260,
                  height: 260,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        AppColors.vibrantEmerald.withValues(alpha: 0.14),
                        AppColors.vibrantEmerald.withValues(alpha: 0.0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 32,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: FadeTransition(
                      opacity: fade,
                      child: SlideTransition(
                        position: slide,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const FloatingEcoIllustration(size: 112),
                            const SizedBox(height: 24),
                            const EcoCycleLogo(
                              markSize: 50,
                              showTagline: false,
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'Together for a Cleaner India.',
                              textAlign: TextAlign.center,
                              style: textTheme.headlineMedium?.copyWith(
                                color: AppColors.deepForest,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 10),
                            EcoGlassSurface(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 7,
                              ),
                              tintColor: AppColors.mintSurface,
                              borderColor: AppColors.softMintBorder,
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.eco_rounded,
                                    size: 15,
                                    color: AppColors.primaryGreen,
                                  ),
                                  SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Smart Waste Care & Monitoring',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.deepForest,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 30),
                            SizedBox(
                              width: 140,
                              child: ClipRRect(
                                borderRadius:
                                    BorderRadius.circular(AppRadii.pill),
                                child: const LinearProgressIndicator(
                                  minHeight: 4,
                                  backgroundColor: AppColors.softMint,
                                  color: AppColors.primaryGreen,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextButton(
                              key: const ValueKey<String>(
                                'welcome_continue_button',
                              ),
                              onPressed: _completeOnce,
                              child: const Text('Get Started'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
