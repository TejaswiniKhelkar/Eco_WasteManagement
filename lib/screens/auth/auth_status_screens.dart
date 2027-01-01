import 'package:flutter/material.dart';

import '../../services/auth_controller.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/design_system/design_system.dart';
import '../../widgets/ecocycle_logo.dart';
import '../../widgets/notifications/notification_bell_button.dart';

/// Shown while restoring a persisted session or verifying profile & roles.
class AuthLoadingScreen extends StatelessWidget {
  const AuthLoadingScreen({
    super.key,
    required this.statusLabel,
  });

  final String statusLabel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppGradients.screenBackdrop),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const EcoCycleLogo(markSize: 52),
                const SizedBox(height: 24),
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: AppColors.primaryGreen,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  statusLabel,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Access-denied or profile-unavailable screen blocking unauthorized access.
class AuthFailureScreen extends StatelessWidget {
  const AuthFailureScreen({
    super.key,
    required this.title,
    required this.message,
    required this.onRetry,
    required this.onSignOut,
    this.isAccessDenied = false,
  });

  final String title;
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;
  final bool isAccessDenied;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppGradients.screenBackdrop),
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: EcoLayeredCard(
                  borderRadius: AppRadii.xl,
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: isAccessDenied
                              ? AppColors.alertCoralBg
                              : AppColors.warningAmberBg,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Icon(
                          isAccessDenied
                              ? Icons.gpp_bad_rounded
                              : Icons.cloud_off_rounded,
                          size: 30,
                          color: isAccessDenied
                              ? AppColors.alertCoral
                              : AppColors.warningAmber,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: onSignOut,
                              child: const Text('Sign Out'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: onRetry,
                              child: const Text('Retry'),
                            ),
                          ),
                        ],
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

/// Authorized role workspace hub for Municipal Authority, Collection Team, and
/// Founder / Super Admin accounts.
class PrivilegedWorkspaceScreen extends StatelessWidget {
  const PrivilegedWorkspaceScreen({
    super.key,
    required this.session,
    required this.controller,
    this.notificationService,
    this.onOpenNotifications,
    this.onOpenCitizenMode,
    this.onOpenCleanlinessDashboard,
    this.onOpenAuthorityDashboard,
    this.onOpenCollectionWorkspace,
    this.onOpenBoundaryManagement,
  });

  final AuthUserSession session;
  final AuthController controller;
  final NotificationService? notificationService;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenCitizenMode;
  final VoidCallback? onOpenCleanlinessDashboard;
  final VoidCallback? onOpenAuthorityDashboard;
  final VoidCallback? onOpenCollectionWorkspace;
  final VoidCallback? onOpenBoundaryManagement;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final primaryRole = session.primaryRole ?? AppUserRole.citizen;

    final roleDescription = switch (primaryRole) {
      AppUserRole.municipalAuthority =>
        'Your Municipal Authority authorization is verified. Jurisdiction report dispatch and resolution approval UI will open here once the Authority Operations module is enabled.',
      AppUserRole.collectionTeam =>
        'Your Collection Team membership is verified. Assigned route pickup tasks and completion proof upload UI will open here once the Collection Team module is enabled.',
      AppUserRole.admin =>
        'Your Founder / Super Admin role is verified via backend RLS. Administrative governance tools will appear here when implemented.',
      AppUserRole.citizen => 'Citizen Dashboard active.',
    };

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 16,
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: EcoCycleLogo(markSize: 32, showTagline: false),
        ),
        actions: [
          if (notificationService != null && onOpenNotifications != null)
            NotificationBellButton(
              notificationService: notificationService!,
              onPressed: onOpenNotifications!,
            ),
          TextButton.icon(
            onPressed: controller.isBusy ? null : controller.signOut,
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sign Out'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppGradients.screenBackdrop),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: EcoLayeredCard(
                  borderRadius: AppRadii.xl,
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              gradient: AppGradients.forestBadge3d,
                              borderRadius: BorderRadius.circular(AppRadii.md),
                            ),
                            child: const Icon(
                              Icons.admin_panel_settings_rounded,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                EcoGlassSurface(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  tintColor: AppColors.mintSurface,
                                  borderColor: AppColors.softMintBorder,
                                  child: Text(
                                    primaryRole.label,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.deepForest,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  session.profile.displayName,
                                  style: textTheme.titleLarge,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        roleDescription,
                        style: textTheme.bodyMedium,
                      ),
                      if (session.activeAuthorities.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'Assigned Authorities',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.deepForest,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final item in session.activeAuthorities)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• ${item.authorityName ?? item.authorityId}',
                              style: textTheme.bodyMedium,
                            ),
                          ),
                      ],
                      if (session.activeTeams.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'Assigned Collection Teams',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.deepForest,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final team in session.activeTeams)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• ${team.teamName ?? team.teamId}${team.isLead ? ' (Lead)' : ''}',
                              style: textTheme.bodyMedium,
                            ),
                          ),
                      ],
                      const SizedBox(height: 20),
                      if (onOpenAuthorityDashboard != null) ...[
                        FilledButton.icon(
                          key: const ValueKey(
                            'open_authority_operations_button',
                          ),
                          onPressed: onOpenAuthorityDashboard,
                          icon: const Icon(
                            Icons.admin_panel_settings_outlined,
                            size: 19,
                          ),
                          label: const Text(
                            'Open Municipal Authority Operations',
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (onOpenCollectionWorkspace != null) ...[
                        FilledButton.icon(
                          key: const ValueKey(
                            'open_collection_workspace_button',
                          ),
                          onPressed: onOpenCollectionWorkspace,
                          icon: const Icon(
                            Icons.local_shipping_outlined,
                            size: 19,
                          ),
                          label: const Text(
                            'Open Collection Team Workspace',
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (onOpenCleanlinessDashboard != null) ...[
                        OutlinedButton.icon(
                          key: const ValueKey(
                            'open_cleanliness_dashboard_button',
                          ),
                          onPressed: onOpenCleanlinessDashboard,
                          icon: const Icon(Icons.insights_rounded, size: 19),
                          label: const Text(
                            'Open Cleanliness Intelligence Dashboard',
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (onOpenBoundaryManagement != null) ...[
                        OutlinedButton.icon(
                          key: const ValueKey(
                            'open_admin_boundary_manager_button',
                          ),
                          onPressed: onOpenBoundaryManagement,
                          icon: const Icon(Icons.pentagon_outlined, size: 19),
                          label: const Text(
                            'Manage Municipal Ward Boundaries',
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (session.isCitizen && onOpenCitizenMode != null) ...[
                        FilledButton(
                          onPressed: onOpenCitizenMode,
                          child: const Text('Open Citizen Dashboard'),
                        ),
                        const SizedBox(height: 10),
                      ],
                      OutlinedButton(
                        onPressed:
                            controller.isBusy ? null : controller.signOut,
                        child: const Text('Sign Out'),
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
