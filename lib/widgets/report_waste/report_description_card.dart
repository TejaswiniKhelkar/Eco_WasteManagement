import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';

/// Layered 3D optional description input card for waste reports.
class ReportDescriptionCard extends StatefulWidget {
  const ReportDescriptionCard({
    super.key,
    required this.controller,
  });

  final TextEditingController controller;

  @override
  State<ReportDescriptionCard> createState() => _ReportDescriptionCardState();
}

class _ReportDescriptionCardState extends State<ReportDescriptionCard> {
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (!mounted) return;
    setState(() => _isFocused = _focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final duration = disableAnimations ? Duration.zero : AppMotion.fast;

    return EcoLayeredCard(
      borderRadius: AppRadii.xl,
      shadows: AppShadows.layeredCard,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Colors.white, AppColors.mintSurface],
                  ),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(color: AppColors.softMintBorder),
                ),
                child: const Icon(
                  Icons.notes_rounded,
                  size: 20,
                  color: AppColors.primaryGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Description', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Add landmarks, bin number, or spill details',
                      style: textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              EcoGlassSurface(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                tintColor: AppColors.scaffoldBackground,
                borderColor: AppColors.subtleDivider,
                child: const Text(
                  'Optional',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AnimatedContainer(
            duration: duration,
            curve: AppMotion.standardCurve,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.md),
              boxShadow: _isFocused
                  ? [
                      BoxShadow(
                        color: AppColors.primaryGreen.withValues(alpha: 0.14),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : const [],
            ),
            child: TextField(
              focusNode: _focusNode,
              controller: widget.controller,
              minLines: 3,
              maxLines: 5,
              maxLength: 240,
              textInputAction: TextInputAction.done,
              style: const TextStyle(
                fontSize: 14.5,
                color: AppColors.textPrimary,
                height: 1.45,
              ),
              decoration: InputDecoration(
                hintText:
                    'e.g. Overflowing bin near Oakwood Park North entrance...',
                hintStyle: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textMuted,
                ),
                filled: true,
                fillColor:
                    _isFocused ? AppColors.mintGlow : AppColors.scaffoldBackground,
                contentPadding: const EdgeInsets.all(14),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  borderSide: const BorderSide(color: AppColors.subtleDivider),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadii.md),
                  borderSide: const BorderSide(
                    color: AppColors.primaryGreen,
                    width: 1.6,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
