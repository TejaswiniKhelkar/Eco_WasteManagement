import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/report_waste_models.dart';
import '../../theme/app_theme.dart';
import '../../utils/waste_report_styles.dart';

/// Displays a report's attached image from in-memory bytes, URL, asset, or
/// sample/local path with graceful offline and fallback handling.
class WasteReportImage extends StatelessWidget {
  const WasteReportImage({
    super.key,
    required this.imagePath,
    required this.category,
    this.imageBytes,
    this.height = 144,
  });

  final String imagePath;
  final WasteCategory category;
  final Uint8List? imageBytes;
  final double height;

  bool get _isNetworkUrl {
    final lower = imagePath.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  bool get _isAssetPath => imagePath.startsWith('assets/');

  String get _displayFileName {
    final cleaned = imagePath.replaceFirst('sample://', '');
    final segments = cleaned.split(RegExp(r'[\\/]'));
    return segments.isNotEmpty ? segments.last : cleaned;
  }

  @override
  Widget build(BuildContext context) {
    final hasBytes = imageBytes != null && imageBytes!.isNotEmpty;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: hasBytes
            ? Image.memory(
                imageBytes!,
                fit: BoxFit.cover,
                errorBuilder: (context, _, _) => _ImagePlaceholder(
                  category: category,
                  title: 'Attached Evidence Photo',
                  subtitle: _displayFileName,
                ),
              )
            : _isNetworkUrl
                ? Image.network(
                    imagePath,
                    fit: BoxFit.cover,
                    loadingBuilder: (context, child, loadingProgress) {
                      if (loadingProgress == null) return child;
                      return _ImagePlaceholder(
                        category: category,
                        title: 'Loading photo...',
                        subtitle: _displayFileName,
                        showSpinner: true,
                      );
                    },
                    errorBuilder: (context, _, _) => _ImagePlaceholder(
                      category: category,
                      title: 'Attached Evidence Photo',
                      subtitle: _displayFileName,
                    ),
                  )
                : _isAssetPath
                ? Image.asset(
                    imagePath,
                    fit: BoxFit.cover,
                    errorBuilder: (context, _, _) => _ImagePlaceholder(
                      category: category,
                      title: 'Attached Evidence Photo',
                      subtitle: _displayFileName,
                    ),
                  )
                : _ImagePlaceholder(
                    category: category,
                    title: 'Attached Evidence Photo',
                    subtitle: _displayFileName,
                  ),
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder({
    required this.category,
    required this.title,
    required this.subtitle,
    this.showSpinner = false,
  });

  final WasteCategory category;
  final String title;
  final String subtitle;
  final bool showSpinner;

  @override
  Widget build(BuildContext context) {
    final accent = WasteReportStyles.categoryColor(category);
    final tint = WasteReportStyles.categoryTint(category);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            tint,
            AppColors.scaffoldBackground,
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.subtleDivider),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.subtleDivider),
            ),
            child: Center(
              child: showSpinner
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: accent,
                      ),
                    )
                  : Icon(
                      Icons.photo_camera_back_rounded,
                      size: 26,
                      color: accent,
                    ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
