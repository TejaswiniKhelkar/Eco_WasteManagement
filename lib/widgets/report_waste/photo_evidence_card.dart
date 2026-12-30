import 'package:flutter/material.dart';

import '../../models/report_waste_models.dart';
import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';

/// Layered 3D card for capturing a camera photo, uploading from gallery,
/// previewing compressed evidence, and handling permission errors.
class PhotoEvidenceCard extends StatelessWidget {
  const PhotoEvidenceCard({
    super.key,
    required this.photo,
    required this.onCaptureCamera,
    required this.onUploadGallery,
    required this.onClearPhoto,
    this.isProcessing = false,
    this.errorMessage,
    this.onOpenSettings,
  });

  final ReportPhotoAttachment? photo;
  final VoidCallback onCaptureCamera;
  final VoidCallback onUploadGallery;
  final VoidCallback onClearPhoto;
  final bool isProcessing;
  final String? errorMessage;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isAttachedOrBusy = photo != null || isProcessing;

    return EcoLayeredCard(
      borderRadius: AppRadii.xl,
      shadows: AppShadows.layeredCard,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: isAttachedOrBusy
                      ? AppGradients.forestBadge3d
                      : const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Colors.white, AppColors.mintSurface],
                        ),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(
                    color: isAttachedOrBusy
                        ? AppColors.emeraldGlow.withValues(alpha: 0.45)
                        : AppColors.softMintBorder,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryGreen.withValues(alpha: 0.14),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(
                  Icons.camera_enhance_rounded,
                  size: 20,
                  color: isAttachedOrBusy ? Colors.white : AppColors.primaryGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Photo Evidence', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      isProcessing
                          ? 'Compressing & preparing image...'
                          : 'Attach a clear view of the waste spot',
                      style: textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              EcoGlassSurface(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                tintColor: isAttachedOrBusy
                    ? AppColors.mintSurface
                    : AppColors.scaffoldBackground,
                borderColor: isAttachedOrBusy
                    ? AppColors.softMintBorder
                    : AppColors.subtleDivider,
                child: Text(
                  isProcessing
                      ? 'Processing...'
                      : photo != null
                          ? 'Attached'
                          : 'Required',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isAttachedOrBusy
                        ? AppColors.deepForest
                        : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: disableAnimations ? Duration.zero : AppMotion.medium,
            switchInCurve: AppMotion.standardCurve,
            switchOutCurve: AppMotion.standardCurve,
            child: isProcessing
                ? const _ProcessingPhotoBox(key: ValueKey<String>('processing'))
                : photo == null
                    ? _EmptyPhotoDropzone(
                        key: const ValueKey<String>('empty'),
                        onTap: onCaptureCamera,
                      )
                    : _AttachedPhotoPreview(
                        key: ValueKey<String>('attached_${photo!.fileName}'),
                        photo: photo!,
                        onRetake: photo!.source == PhotoSource.camera
                            ? onCaptureCamera
                            : onUploadGallery,
                        onClear: onClearPhoto,
                      ),
          ),
          if (errorMessage != null && !isProcessing) ...[
            const SizedBox(height: 12),
            _PhotoErrorBanner(
              message: errorMessage!,
              onOpenSettings: onOpenSettings,
              onFallbackGallery: onUploadGallery,
            ),
          ],
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final stackButtons = constraints.maxWidth < 300;

              final cameraCard = _SourceActionCard(
                icon: Icons.photo_camera_rounded,
                label: 'Capture Photo',
                subtitle: 'Use device camera',
                isPrimaryTint: true,
                isDisabled: isProcessing,
                onTap: onCaptureCamera,
              );
              final galleryCard = _SourceActionCard(
                icon: Icons.photo_library_outlined,
                label: 'Upload Gallery',
                subtitle: 'Choose saved photo',
                isPrimaryTint: false,
                isDisabled: isProcessing,
                onTap: onUploadGallery,
              );

              if (stackButtons) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    cameraCard,
                    const SizedBox(height: 10),
                    galleryCard,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: cameraCard),
                  const SizedBox(width: 12),
                  Expanded(child: galleryCard),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ProcessingPhotoBox extends StatelessWidget {
  const _ProcessingPhotoBox({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
      decoration: BoxDecoration(
        gradient: AppGradients.mintHeroSurface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(color: AppColors.softMintBorder),
      ),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 30,
            height: 30,
            child: CircularProgressIndicator(
              strokeWidth: 2.8,
              color: AppColors.primaryGreen,
            ),
          ),
          SizedBox(height: 12),
          Text(
            'Optimizing photo size...',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: AppColors.deepForest,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPhotoDropzone extends StatelessWidget {
  const _EmptyPhotoDropzone({
    super.key,
    required this.onTap,
  });

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return EcoPressScale(
      listenOnly: true,
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.mintGlow,
              Color(0xFFE7F6EE),
            ],
          ),
          borderRadius: BorderRadius.circular(AppRadii.lg),
          border: Border.all(
            color: AppColors.softMintBorder,
            width: 1.4,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadii.lg),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadii.lg),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: AppGradients.forestBadge3d,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.deepForest.withValues(alpha: 0.22),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.add_a_photo_outlined,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'No photo selected yet',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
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
                      height: 1.38,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AttachedPhotoPreview extends StatelessWidget {
  const _AttachedPhotoPreview({
    super.key,
    required this.photo,
    required this.onRetake,
    required this.onClear,
  });

  final ReportPhotoAttachment photo;
  final VoidCallback onRetake;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: AppGradients.mintHeroSurface,
        borderRadius: BorderRadius.circular(AppRadii.lg),
        border: Border.all(
          color: AppColors.primaryGreen.withValues(alpha: 0.45),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryGreen.withValues(alpha: 0.10),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppGradients.emeraldCta,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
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
              const SizedBox(width: 6),
              TextButton(
                onPressed: onRetake,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.deepForest,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  photo.source == PhotoSource.camera ? 'Retake' : 'Replace',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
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
          const SizedBox(height: 12),
          if (photo.hasPreviewBytes) ...[
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.9),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.deepForest.withValues(alpha: 0.14),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(
                  photo.previewBytes!,
                  width: double.infinity,
                  height: 180,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _MetadataPreviewTile(photo: photo),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          _MetadataPreviewTile(photo: photo),
        ],
      ),
    );
  }
}

class _MetadataPreviewTile extends StatelessWidget {
  const _MetadataPreviewTile({required this.photo});

  final ReportPhotoAttachment photo;

  @override
  Widget build(BuildContext context) {
    final subtitle = [
      photo.sizeLabel,
      if (photo.compressionNote != null) photo.compressionNote!,
    ].join(' • ');

    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.softMintBorder),
          ),
          child: const Icon(
            Icons.image_rounded,
            size: 22,
            color: AppColors.primaryGreen,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                photo.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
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
    );
  }
}

class _PhotoErrorBanner extends StatelessWidget {
  const _PhotoErrorBanner({
    required this.message,
    this.onOpenSettings,
    this.onFallbackGallery,
  });

  final String message;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onFallbackGallery;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.warningAmberBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: AppColors.warningAmber,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.warningAmber,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 4,
            children: [
              if (onFallbackGallery != null)
                TextButton.icon(
                  onPressed: onFallbackGallery,
                  icon: const Icon(Icons.photo_library_outlined, size: 15),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.deepForest,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  label: const Text(
                    'Use Gallery Instead',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (onOpenSettings != null)
                TextButton(
                  onPressed: onOpenSettings,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.warningAmber,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'App Settings',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SourceActionCard extends StatelessWidget {
  const _SourceActionCard({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.isPrimaryTint,
    required this.isDisabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final bool isPrimaryTint;
  final bool isDisabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.md);

    return EcoPressScale(
      listenOnly: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: isPrimaryTint
              ? AppGradients.mintHeroSurface
              : AppGradients.layeredSurface,
          border: Border.all(
            color: isPrimaryTint
                ? AppColors.softMintBorder
                : AppColors.subtleDivider,
            width: 1.15,
          ),
          boxShadow: isDisabled
              ? const []
              : [
                  BoxShadow(
                    color: AppColors.deepForest.withValues(alpha: 0.07),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadii.md - 1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: isPrimaryTint
                      ? const Color(0xFFC0E5CE)
                      : AppColors.subtleDivider,
                  width: 2.5,
                ),
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: isDisabled ? null : onTap,
                borderRadius: radius,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          gradient: isPrimaryTint && !isDisabled
                              ? AppGradients.forestBadge3d
                              : null,
                          color: isDisabled
                              ? AppColors.scaffoldBackground
                              : isPrimaryTint
                                  ? null
                                  : AppColors.mintSurface,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: isPrimaryTint
                                ? Colors.white.withValues(alpha: 0.45)
                                : AppColors.softMintBorder,
                          ),
                        ),
                        child: Icon(
                          icon,
                          size: 18,
                          color: isDisabled
                              ? AppColors.textMuted
                              : isPrimaryTint
                                  ? Colors.white
                                  : AppColors.primaryGreen,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: isDisabled
                                    ? AppColors.textMuted
                                    : AppColors.deepForest,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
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
    );
  }
}
