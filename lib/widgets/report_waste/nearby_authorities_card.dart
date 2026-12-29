import 'package:flutter/material.dart';

import '../../models/authority_models.dart';
import '../../services/authority_discovery_service.dart';
import '../../theme/app_theme.dart';
import '../design_system/design_system.dart';

/// Displays registered municipal authorities and waste collection services
/// within a 20 km radius of the confirmed GPS location.
class NearbyAuthoritiesCard extends StatelessWidget {
  const NearbyAuthoritiesCard({
    super.key,
    required this.hasValidCoordinates,
    required this.isLocationConfirmed,
    required this.isLoading,
    required this.result,
    required this.onRetry,
  });

  final bool hasValidCoordinates;
  final bool isLocationConfirmed;
  final bool isLoading;
  final AuthorityDiscoveryResult? result;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final authorities = result?.authorities ?? const <MunicipalAuthority>[];

    final chipLabel = !hasValidCoordinates
        ? 'Waiting GPS'
        : !isLocationConfirmed
            ? 'Confirm Location'
            : isLoading
                ? 'Searching...'
                : result == null
                    ? '20 km'
                    : switch (result!.status) {
                        AuthorityDiscoveryStatus.success =>
                          '${authorities.length} found',
                        AuthorityDiscoveryStatus.notConfigured =>
                          'Not Connected',
                        AuthorityDiscoveryStatus.authRequired =>
                          'Sign In Needed',
                        AuthorityDiscoveryStatus.invalidCoordinates =>
                          'Invalid GPS',
                        AuthorityDiscoveryStatus.networkError => 'Offline',
                        AuthorityDiscoveryStatus.serviceError => 'Unavailable',
                      };

    final chipActive = hasValidCoordinates &&
        isLocationConfirmed &&
        (isLoading || (result?.isSuccess == true && authorities.isNotEmpty));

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
                  gradient: chipActive
                      ? AppGradients.forestBadge3d
                      : const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Colors.white, AppColors.mintSurface],
                        ),
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  border: Border.all(
                    color: chipActive
                        ? AppColors.emeraldGlow.withValues(alpha: 0.45)
                        : AppColors.softMintBorder,
                  ),
                ),
                child: Icon(
                  Icons.account_balance_rounded,
                  size: 20,
                  color: chipActive ? Colors.white : AppColors.primaryGreen,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nearby Authorities (20 km)',
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Registered municipal & collection services near this spot',
                      style: textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              EcoGlassSurface(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                tintColor: chipActive
                    ? AppColors.mintSurface
                    : AppColors.scaffoldBackground,
                borderColor: chipActive
                    ? AppColors.softMintBorder
                    : AppColors.subtleDivider,
                child: Text(
                  chipLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color:
                        chipActive ? AppColors.deepForest : AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (!hasValidCoordinates)
            const _InfoBanner(
              icon: Icons.gps_not_fixed_rounded,
              title: 'GPS coordinates required',
              message:
                  'Capture your location above to search registered municipal authorities within 20 km.',
            )
          else if (!isLocationConfirmed)
            _ActionBanner(
              icon: Icons.where_to_vote_outlined,
              title: 'Confirm location to discover authorities',
              message:
                  'Confirm your captured GPS coordinates to check registered services within 20 km.',
              buttonLabel: 'Search 20 km Radius',
              onAction: onRetry,
            )
          else if (isLoading)
            const _LoadingAuthoritiesBox()
          else if (result == null || !result!.isSuccess)
            _StatusFeedbackCard(
              status: result?.status ?? AuthorityDiscoveryStatus.serviceError,
              message: result?.message ??
                  'Unable to discover nearby authorities right now.',
              onRetry:
                  result?.status == AuthorityDiscoveryStatus.networkError ||
                          result?.status ==
                              AuthorityDiscoveryStatus.serviceError
                      ? onRetry
                      : null,
            )
          else if (authorities.isEmpty)
            _ActionBanner(
              icon: Icons.search_off_rounded,
              title: 'No registered authorities within 20 km',
              message:
                  'No active municipal office or collection service was found within 20 km of these coordinates. You can still submit your report.',
              buttonLabel: 'Retry Search',
              onAction: onRetry,
            )
          else ...[
            for (var i = 0; i < authorities.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _AuthorityTile(
                authority: authorities[i],
                isNearest: i == 0,
              ),
            ],
            const SizedBox(height: 10),
            const Text(
              'Official incident routing is handled securely by the backend workflow.',
              style: TextStyle(
                fontSize: 11.5,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AuthorityTile extends StatelessWidget {
  const _AuthorityTile({
    required this.authority,
    required this.isNearest,
  });

  final MunicipalAuthority authority;
  final bool isNearest;

  @override
  Widget build(BuildContext context) {
    final locality = authority.formattedLocality;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: isNearest
            ? AppGradients.mintHeroSurface
            : AppGradients.layeredSurface,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(
          color:
              isNearest ? AppColors.softMintBorder : AppColors.subtleDivider,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.deepForest.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    EcoGlassSurface(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      tintColor: AppColors.mintSurface,
                      borderColor: AppColors.softMintBorder,
                      child: Text(
                        authority.authorityType.label,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.deepForest,
                        ),
                      ),
                    ),
                    if (isNearest)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryGreen,
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                        ),
                        child: const Text(
                          'Nearest',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(color: AppColors.softMintBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.near_me_rounded,
                      size: 12,
                      color: AppColors.primaryGreen,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      authority.formattedDistanceKm,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.deepForest,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            authority.name,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          if (locality != null) ...[
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 14,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    locality,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (authority.hasPublicContact) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                if (authority.publicPhone != null)
                  _ContactChip(
                    icon: Icons.phone_outlined,
                    value: authority.publicPhone!,
                  ),
                if (authority.publicEmail != null)
                  _ContactChip(
                    icon: Icons.email_outlined,
                    value: authority.publicEmail!,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ContactChip extends StatelessWidget {
  const _ContactChip({
    required this.icon,
    required this.value,
  });

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: AppColors.primaryGreen),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.deepForest,
            ),
          ),
        ),
      ],
    );
  }
}

class _LoadingAuthoritiesBox extends StatelessWidget {
  const _LoadingAuthoritiesBox();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      decoration: BoxDecoration(
        color: AppColors.mintGlow,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.softMintBorder),
      ),
      child: const Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: AppColors.primaryGreen,
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Searching registered authorities within 20 km...',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.deepForest,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusFeedbackCard extends StatelessWidget {
  const _StatusFeedbackCard({
    required this.status,
    required this.message,
    this.onRetry,
  });

  final AuthorityDiscoveryStatus status;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final isWarning = status == AuthorityDiscoveryStatus.networkError ||
        status == AuthorityDiscoveryStatus.serviceError ||
        status == AuthorityDiscoveryStatus.invalidCoordinates;

    final bg = isWarning ? AppColors.warningAmberBg : AppColors.mintGlow;
    final fg = isWarning ? AppColors.warningAmber : AppColors.textSecondary;
    final border =
        isWarning ? AppColors.warningAmber.withValues(alpha: 0.25) : AppColors.subtleDivider;
    final icon = switch (status) {
      AuthorityDiscoveryStatus.networkError => Icons.wifi_off_rounded,
      AuthorityDiscoveryStatus.serviceError => Icons.cloud_off_rounded,
      AuthorityDiscoveryStatus.authRequired => Icons.lock_outline_rounded,
      AuthorityDiscoveryStatus.notConfigured => Icons.dns_outlined,
      _ => Icons.info_outline_rounded,
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.deepForest,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text(
                  'Retry Search',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.scaffoldBackground,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.subtleDivider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: AppColors.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 12.5,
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

class _ActionBanner extends StatelessWidget {
  const _ActionBanner({
    required this.icon,
    required this.title,
    required this.message,
    required this.buttonLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String buttonLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.mintGlow,
        borderRadius: BorderRadius.circular(AppRadii.md),
        border: Border.all(color: AppColors.softMintBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 19, color: AppColors.primaryGreen),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      message,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.deepForest,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(
                buttonLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
