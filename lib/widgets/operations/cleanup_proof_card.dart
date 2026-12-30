import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/incident_operations_models.dart';
import '../../models/report_waste_models.dart';
import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';
import '../reports/waste_report_image.dart';

/// Displays cleanup evidence photos, authority verification / rejection banners,
/// collection team proof upload/resubmission controls, and authority review CTAs.
class CleanupProofCard extends StatelessWidget {
  const CleanupProofCard({
    super.key,
    required this.incident,
    required this.canUploadProof,
    required this.canVerifyOrReject,
    required this.isBusy,
    required this.noteController,
    required this.onPickProofPhoto,
    required this.onSubmitProof,
    required this.onApproveProof,
    required this.onRejectProof,
    this.draftProofBytes,
    this.draftProofName,
    this.onClearDraftProof,
  });

  final OperationalIncident incident;
  final bool canUploadProof;
  final bool canVerifyOrReject;
  final bool isBusy;
  final TextEditingController noteController;
  final ValueChanged<PhotoSource> onPickProofPhoto;
  final VoidCallback onSubmitProof;
  final VoidCallback onApproveProof;
  final VoidCallback onRejectProof;
  final Uint8List? draftProofBytes;
  final String? draftProofName;
  final VoidCallback? onClearDraftProof;

  @override
  Widget build(BuildContext context) {
    final res = incident.resolution;

    return EcoLayeredCard(
      key: const ValueKey('cleanup_proof_card'),
      padding: const EdgeInsets.all(AppSpacing.cardPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 19,
                color: AppColors.primaryGreen,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cleanup Proof & Verification',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (res.isVerified)
            _BannerBox(
              key: const ValueKey('proof_verified_banner'),
              icon: Icons.verified_rounded,
              bg: AppColors.mintSurface,
              fg: AppColors.deepForest,
              title: 'Cleanup Verified & Incident Resolved',
              subtitle: res.resolutionNotes ??
                  'Authority verified submitted cleanup evidence.',
            )
          else if (res.isRejected)
            _BannerBox(
              key: const ValueKey('proof_rejected_banner'),
              icon: Icons.error_outline_rounded,
              bg: AppColors.alertCoralBg,
              fg: AppColors.alertCoral,
              title: 'Proof Rejected by Authority',
              subtitle:
                  'Reason: ${res.rejectionReason ?? 'Proof was not accepted.'} Submit updated cleanup photos below.',
            )
          else if (res.isPendingVerification)
            _BannerBox(
              key: const ValueKey('proof_pending_banner'),
              icon: Icons.hourglass_top_rounded,
              bg: AppColors.warningAmberBg,
              fg: AppColors.warningAmber,
              title: 'Proof Submitted — Pending Verification',
              subtitle: res.resolutionNotes ??
                  'Waiting for municipal authority verification before resolving.',
            )
          else
            const _BannerBox(
              icon: Icons.photo_camera_outlined,
              bg: Color(0xFFF1F5F9),
              fg: AppColors.textSecondary,
              title: 'No Cleanup Proof Uploaded Yet',
              subtitle:
                  'Collection teams must upload cleanup photographs before an incident can be verified resolved.',
            ),
          if (res.hasProofImage) ...[
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'Submitted Cleanup Photograph',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            WasteReportImage(
              imagePath: res.proofImagePath ?? '',
              imageBytes: res.proofImageBytes,
              category: incident.category,
              height: 170,
            ),
          ],
          if (canVerifyOrReject && incident.canAuthorityVerifyProof) ...[
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('approve_verify_proof_button'),
                    onPressed: isBusy ? null : onApproveProof,
                    icon: const Icon(Icons.verified_rounded, size: 18),
                    label: const Text('Verify & Resolve'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('reject_proof_button'),
                    onPressed: isBusy ? null : onRejectProof,
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: AppColors.alertCoral,
                    ),
                    label: const Text(
                      'Reject Proof',
                      style: TextStyle(color: AppColors.alertCoral),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (canUploadProof && incident.canSubmitOrResubmitProof) ...[
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1, color: AppColors.subtleDivider),
            const SizedBox(height: AppSpacing.md),
            Text(
              res.isRejected
                  ? 'Resubmit Corrected Cleanup Proof'
                  : 'Upload Cleanup Evidence',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.deepForest,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            if (draftProofBytes != null && draftProofBytes!.isNotEmpty) ...[
              Stack(
                children: [
                  WasteReportImage(
                    imagePath: draftProofName ?? 'proof.jpg',
                    imageBytes: draftProofBytes,
                    category: incident.category,
                    height: 150,
                  ),
                  if (onClearDraftProof != null)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Colors.black54,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          iconSize: 16,
                          color: Colors.white,
                          onPressed: isBusy ? null : onClearDraftProof,
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('capture_proof_camera_button'),
                    onPressed:
                        isBusy ? null : () => onPickProofPhoto(PhotoSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined, size: 17),
                    label: const Text('Capture Proof'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('pick_proof_gallery_button'),
                    onPressed:
                        isBusy ? null : () => onPickProofPhoto(PhotoSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined, size: 17),
                    label: const Text('Upload Photo'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextField(
              key: const ValueKey('cleanup_proof_note_field'),
              controller: noteController,
              enabled: !isBusy,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: 'Cleanup notes (optional)',
                hintText: 'e.g., Area cleared and swept',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const ValueKey('submit_cleanup_proof_button'),
                onPressed: isBusy || draftProofBytes == null ? null : onSubmitProof,
                icon: isBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_outlined, size: 18),
                label: Text(
                  res.isRejected
                      ? 'Resubmit Cleanup Proof'
                      : 'Submit Cleanup Proof',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BannerBox extends StatelessWidget {
  const _BannerBox({
    super.key,
    required this.icon,
    required this.bg,
    required this.fg,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color bg;
  final Color fg;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.sm),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: fg),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.35,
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
