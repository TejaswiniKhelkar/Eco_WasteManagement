import 'package:flutter/material.dart';

import '../../models/report_waste_models.dart';
import '../../theme/app_theme.dart';

/// Reusable card for capturing a camera photo or uploading from gallery.
class PhotoEvidenceCard extends StatelessWidget {
  const PhotoEvidenceCard({
    super.key,
    required this.photo,
    required this.onCaptureCamera,
    required this.onUploadGallery,
    required this.onClearPhoto,
  });

  final ReportPhotoAttachment? photo;
  final VoidCallback onCaptureCamera;
  final VoidCallback onUploadGallery;
  final VoidCallback onClearPhoto;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.subtleDivider),
        boxShadow: AppColors.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Photo Evidence', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Attach a clear view of the waste spot',
                      style: textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: photo != null
                      ? AppColors.mintSurface
                      : AppColors.scaffoldBackground,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: photo != null
                        ? AppColors.softMintBorder
                        : AppColors.subtleDivider,
                  ),
                ),
                child: Text(
                  photo != null ? 'Attached' : 'Required',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: photo != null
                        ? AppColors.deepForest
                        : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (photo == null)
            _EmptyPhotoDropzone(onTap: onCaptureCamera)
          else
            _AttachedPhotoPreview(
              photo: photo!,
              onClear: onClearPhoto,
            ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final stackButtons = constraints.maxWidth < 290;

              final cameraButton = _SourceActionButton(
                icon: Icons.photo_camera_rounded,
                label: 'Capture Photo',
                isPrimaryTint: true,
                onTap: onCaptureCamera,
              );
              final galleryButton = _SourceActionButton(
                icon: Icons.photo_library_outlined,
                label: 'Upload Gallery',
                isPrimaryTint: false,
                onTap: onUploadGallery,
              );

              if (stackButtons) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cameraButton,
                    const SizedBox(height: 10),
                    galleryButton,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: cameraButton),
                  const SizedBox(width: 12),
                  Expanded(child: galleryButton),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _EmptyPhotoDropzone extends StatelessWidget {
  const _EmptyPhotoDropzone({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.scaffoldBackground,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppColors.softMintBorder,
              width: 1.4,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppColors.mintSurface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.add_a_photo_outlined,
                  color: AppColors.primaryGreen,
                  size: 26,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'No photo selected yet',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Take a photo with your camera or choose an existing image from gallery.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AttachedPhotoPreview extends StatelessWidget {
  const _AttachedPhotoPreview({
    required this.photo,
    required this.onClear,
  });

  final ReportPhotoAttachment photo;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFE9F7EF),
            Color(0xFFF6FCF8),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primaryGreen.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryGreen,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        photo.source == PhotoSource.camera
                            ? Icons.photo_camera_rounded
                            : Icons.photo_library_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          photo.source.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: onClear,
                tooltip: 'Remove photo',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppColors.deepForest,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.softMintBorder),
                ),
                child: const Icon(
                  Icons.image_rounded,
                  size: 26,
                  color: AppColors.primaryGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      photo.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Ready for upload • ${photo.capturedAtLabel}',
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
        ],
      ),
    );
  }
}

class _SourceActionButton extends StatelessWidget {
  const _SourceActionButton({
    required this.icon,
    required this.label,
    required this.isPrimaryTint,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool isPrimaryTint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isPrimaryTint ? AppColors.mintSurface : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isPrimaryTint
                  ? AppColors.softMintBorder
                  : AppColors.subtleDivider,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: isPrimaryTint
                    ? AppColors.deepForest
                    : AppColors.primaryGreen,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isPrimaryTint
                        ? AppColors.deepForest
                        : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
