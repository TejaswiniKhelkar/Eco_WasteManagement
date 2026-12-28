import 'package:flutter/material.dart';

/// Semantic color tokens for EcoCycle's premium environmental-tech Material 3 UI.
abstract final class AppColors {
  static const Color primaryGreen = Color(0xFF1B8A5A);
  static const Color deepForest = Color(0xFF0F5132);
  static const Color forestDark = Color(0xFF093A22);
  static const Color vibrantEmerald = Color(0xFF22A06B);
  static const Color emeraldGlow = Color(0xFF34D399);
  static const Color softMint = Color(0xFFD8F3DC);
  static const Color mintSurface = Color(0xFFE9F7EF);
  static const Color mintGlow = Color(0xFFF1FBF5);
  static const Color softMintBorder = Color(0xFFCDEBD8);

  static const Color scaffoldBackground = Color(0xFFF5FAF7);
  static const Color cardSurface = Colors.white;
  static const Color subtleDivider = Color(0xFFE2ECE6);

  static const Color glassWhite = Color(0xD9FFFFFF);
  static const Color glassMint = Color(0xCCEAF8F0);
  static const Color glassBorder = Color(0xE6FFFFFF);
  static const Color depthBevelGreen = Color(0xFF0A3E26);

  static const Color textPrimary = Color(0xFF10241A);
  static const Color textSecondary = Color(0xFF4B6155);
  static const Color textMuted = Color(0xFF74897E);

  static const Color warningAmber = Color(0xFFD97706);
  static const Color warningAmberBg = Color(0xFFFEF3C7);
  static const Color alertCoral = Color(0xFFDC2626);
  static const Color alertCoralBg = Color(0xFFFEE2E2);
  static const Color infoTeal = Color(0xFF0D9488);
  static const Color infoTealBg = Color(0xFFCCFBF1);

  static List<BoxShadow> get cardShadow => AppShadows.layeredCard;

  static List<BoxShadow> get primaryButtonShadow => AppShadows.emeraldCta;
}

/// Consistent spacing scale used across EcoCycle screens and components.
abstract final class AppSpacing {
  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;

  static const double cardPaddingCompact = 14;
  static const double cardPadding = 18;
  static const double sectionGap = 24;
}

/// Consistent corner radii for layered cards, pills, and 3D badges.
abstract final class AppRadii {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 28;
  static const double pill = 999;
}

/// Motion durations, curves, and micro-interaction scales for EcoCycle.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 360);
  static const Duration entrance = Duration(milliseconds: 540);
  static const Duration progressSweep = Duration(milliseconds: 900);
  static const Duration ambientFloat = Duration(milliseconds: 3600);

  static const Curve standardCurve = Curves.easeOutCubic;
  static const Curve emphasisCurve = Curves.easeOutQuart;
  static const Curve ambientCurve = Curves.easeInOutSine;

  static const double pressScale = 0.975;
}

/// Multi-layer shadows creating subtle 3D depth without heavy rendering cost.
abstract final class AppShadows {
  static List<BoxShadow> get layeredCard => [
        BoxShadow(
          color: AppColors.deepForest.withValues(alpha: 0.08),
          blurRadius: 24,
          spreadRadius: -2,
          offset: const Offset(0, 12),
        ),
        BoxShadow(
          color: AppColors.primaryGreen.withValues(alpha: 0.05),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.025),
          blurRadius: 3,
          offset: const Offset(0, 1),
        ),
      ];

  static List<BoxShadow> get elevatedHero => [
        BoxShadow(
          color: AppColors.deepForest.withValues(alpha: 0.12),
          blurRadius: 30,
          spreadRadius: -4,
          offset: const Offset(0, 16),
        ),
        BoxShadow(
          color: AppColors.vibrantEmerald.withValues(alpha: 0.08),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ];

  static List<BoxShadow> get emeraldCta => [
        BoxShadow(
          color: AppColors.deepForest.withValues(alpha: 0.32),
          blurRadius: 22,
          spreadRadius: -2,
          offset: const Offset(0, 12),
        ),
        BoxShadow(
          color: AppColors.vibrantEmerald.withValues(alpha: 0.22),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ];

  static List<BoxShadow> get emeraldCtaPressed => [
        BoxShadow(
          color: AppColors.deepForest.withValues(alpha: 0.22),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ];

  static List<BoxShadow> get glassDock => [
        BoxShadow(
          color: AppColors.deepForest.withValues(alpha: 0.10),
          blurRadius: 28,
          spreadRadius: -4,
          offset: const Offset(0, 10),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.04),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ];
}

/// Signature emerald, forest, and soft-mint gradients for 3D surfaces.
abstract final class AppGradients {
  static const LinearGradient screenBackdrop = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFFE3F5EB),
      Color(0xFFF0F9F4),
      AppColors.scaffoldBackground,
    ],
    stops: [0.0, 0.26, 0.65],
  );

  static const LinearGradient layeredSurface = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFFFFFF),
      Color(0xFFF5FCF8),
    ],
  );

  static const LinearGradient mintHeroSurface = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFFFFFFF),
      Color(0xFFEDF9F2),
      Color(0xFFE0F4E9),
    ],
    stops: [0.0, 0.55, 1.0],
  );

  static const LinearGradient emeraldCta = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      AppColors.vibrantEmerald,
      AppColors.primaryGreen,
      AppColors.deepForest,
    ],
    stops: [0.0, 0.45, 1.0],
  );

  static const LinearGradient forestBadge3d = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      AppColors.emeraldGlow,
      AppColors.vibrantEmerald,
      AppColors.deepForest,
    ],
    stops: [0.0, 0.38, 1.0],
  );
}
