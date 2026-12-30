import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../models/auth_models.dart';
import '../../models/notification_models.dart';
import '../../services/incident_operations_service.dart';
import '../../services/location_service.dart';
import '../../services/notification_service.dart';
import '../../services/waste_report_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/design_system/design_system.dart';
import '../operations/incident_operations_detail_screen.dart';
import '../waste_report_details_screen.dart';

/// Role-scoped Notification Center displaying real-time and persisted in-app
/// updates with read/unread management and direct incident navigation.
class NotificationCenterScreen extends StatefulWidget {
  const NotificationCenterScreen({
    super.key,
    required this.session,
    required this.notificationService,
    this.operationsService,
    this.reportService,
    this.locationService = const GeolocatorLocationService(),
    this.mapTileProvider,
  });

  final AuthUserSession? session;
  final NotificationService notificationService;
  final IncidentOperationsService? operationsService;
  final WasteReportService? reportService;
  final LocationService locationService;
  final TileProvider? mapTileProvider;

  @override
  State<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  bool _isLoading = true;
  bool _isBusyAction = false;
  String? _errorMessage;
  bool _isUnauthorized = false;

  AppNotificationCategory? _selectedCategory;
  bool _unreadOnly = false;

  bool get _hasAccess {
    final s = widget.session;
    return s != null && s.resolveAuthorizationError() == null;
  }

  @override
  void initState() {
    super.initState();
    if (_hasAccess) {
      _loadNotifications();
    } else {
      _isLoading = false;
      _isUnauthorized = true;
      _errorMessage =
          'Sign in with an active account to view your notifications.';
    }
  }

  Future<void> _loadNotifications() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isUnauthorized = false;
    });

    try {
      await widget.notificationService.fetchNotifications();
      if (!mounted) return;
      setState(() => _isLoading = false);
    } on NotificationServiceException catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.message;
        _isUnauthorized = err.isUnauthorized;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to load notifications right now.';
        _isLoading = false;
      });
    }
  }

  Future<void> _markAllAsRead() async {
    if (_isBusyAction) return;
    setState(() => _isBusyAction = true);
    try {
      await widget.notificationService.markAllAsRead();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All notifications marked as read.')),
      );
    } on NotificationServiceException catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err.message),
          backgroundColor: AppColors.alertCoral,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusyAction = false);
    }
  }

  Future<void> _onTapNotification(AppNotification item) async {
    if (!item.isRead) {
      try {
        await widget.notificationService.markAsRead(item.id);
      } catch (_) {
        // Navigation should proceed even if transient read RPC fails.
      }
    }
    if (!mounted) return;

    final session = widget.session;
    if (session == null) return;

    final opsService = widget.operationsService;
    final canOpenOpsDetail = opsService != null &&
        item.incidentId != null &&
        item.incidentId!.trim().isNotEmpty &&
        item.recipientRole != AppUserRole.citizen &&
        (session.isSuperAdmin ||
            session.isMunicipalAuthority ||
            session.isCollectionTeam);

    if (canOpenOpsDetail) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => IncidentOperationsDetailScreen(
            incidentId: item.incidentId!,
            session: session,
            operationsService: opsService,
            locationService: widget.locationService,
            reportService: widget.reportService,
            mapTileProvider: widget.mapTileProvider,
          ),
        ),
      );
      return;
    }

    final reportTarget = item.reportId ?? item.incidentId;
    if (reportTarget != null &&
        reportTarget.trim().isNotEmpty &&
        widget.reportService != null) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => WasteReportDetailsScreen(
            reportId: reportTarget,
            reportService: widget.reportService,
            locationService: widget.locationService,
            mapTileProvider: widget.mapTileProvider,
          ),
        ),
      );
    }
  }

  List<AppNotification> _filterItems(List<AppNotification> all) {
    return all.where((item) {
      if (_unreadOnly && item.isRead) return false;
      if (_selectedCategory != null && item.category != _selectedCategory) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Notifications'),
        actions: _hasAccess
            ? [
                ValueListenableBuilder<int>(
                  valueListenable: widget.notificationService.unreadCount,
                  builder: (context, unread, _) {
                    if (unread <= 0) return const SizedBox.shrink();
                    return TextButton(
                      key: const ValueKey('mark_all_read_button'),
                      onPressed: _isBusyAction ? null : _markAllAsRead,
                      child: const Text('Mark all read'),
                    );
                  },
                ),
                IconButton(
                  key: const ValueKey('notifications_refresh_button'),
                  tooltip: 'Refresh Notifications',
                  onPressed: _isLoading ? null : _loadNotifications,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ]
            : null,
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppGradients.screenBackdrop),
        child: SafeArea(
          child: _buildBody(context),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return const Center(
        key: ValueKey('notifications_loading_state'),
        child: CircularProgressIndicator(),
      );
    }

    if (_isUnauthorized || _errorMessage != null) {
      return Center(
        key: ValueKey(
          _isUnauthorized
              ? 'notifications_unauthorized_state'
              : 'notifications_error_state',
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: EcoLayeredCard(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _isUnauthorized
                        ? Icons.lock_outline_rounded
                        : Icons.error_outline_rounded,
                    size: 36,
                    color: AppColors.alertCoral,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    _isUnauthorized
                        ? 'Access Denied'
                        : 'Unable to Load Notifications',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _errorMessage ?? 'Access restricted.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (!_isUnauthorized)
                    FilledButton.icon(
                      onPressed: _loadNotifications,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                    )
                  else
                    OutlinedButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: const Text('Go Back'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ValueListenableBuilder<List<AppNotification>>(
      valueListenable: widget.notificationService.notifications,
      builder: (context, items, _) {
        final visible = _filterItems(items);

        return RefreshIndicator(
          onRefresh: _loadNotifications,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _RealtimeHeaderStrip(
                      notificationService: widget.notificationService,
                      unreadCount: items.where((i) => !i.isRead).length,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _NotificationFilterStrip(
                      selectedCategory: _selectedCategory,
                      unreadOnly: _unreadOnly,
                      onCategorySelected: (c) => setState(
                        () => _selectedCategory =
                            _selectedCategory == c ? null : c,
                      ),
                      onToggleUnreadOnly: (val) =>
                          setState(() => _unreadOnly = val),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (visible.isEmpty)
                      EcoLayeredCard(
                        key: const ValueKey('notifications_empty_state'),
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.notifications_paused_outlined,
                              size: 38,
                              color: AppColors.primaryGreen,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              items.isEmpty
                                  ? 'No Notifications Yet'
                                  : 'No Matching Notifications',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              items.isEmpty
                                  ? 'Updates about your reports, assigned cleanups, and verifications will appear here.'
                                  : 'Clear filters to view all recent notifications.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            if (_selectedCategory != null || _unreadOnly) ...[
                              const SizedBox(height: AppSpacing.sm),
                              OutlinedButton(
                                onPressed: () => setState(() {
                                  _selectedCategory = null;
                                  _unreadOnly = false;
                                }),
                                child: const Text('Clear Filters'),
                              ),
                            ],
                          ],
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: visible.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final item = visible[index];
                          return _NotificationTileCard(
                            item: item,
                            onTap: () => _onTapNotification(item),
                            onMarkRead: item.isRead
                                ? null
                                : () => widget.notificationService
                                    .markAsRead(item.id),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RealtimeHeaderStrip extends StatelessWidget {
  const _RealtimeHeaderStrip({
    required this.notificationService,
    required this.unreadCount,
  });

  final NotificationService notificationService;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    return EcoLayeredCard(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      borderRadius: AppRadii.lg,
      showBottomBevel: false,
      child: ValueListenableBuilder<RealtimeConnectionState>(
        valueListenable: notificationService.realtimeState,
        builder: (context, state, _) {
          final (Color dotColor, Color chipBg) = switch (state) {
            RealtimeConnectionState.subscribed => (
                AppColors.primaryGreen,
                AppColors.softMint,
              ),
            RealtimeConnectionState.localOnly => (
                AppColors.infoTeal,
                AppColors.infoTealBg,
              ),
            RealtimeConnectionState.connecting => (
                AppColors.warningAmber,
                AppColors.warningAmberBg,
              ),
            RealtimeConnectionState.error => (
                AppColors.alertCoral,
                AppColors.alertCoralBg,
              ),
            RealtimeConnectionState.disconnected => (
                AppColors.textMuted,
                const Color(0xFFF1F5F9),
              ),
          };

          return SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  unreadCount > 0
                      ? '$unreadCount unread ${unreadCount == 1 ? 'notification' : 'notifications'}'
                      : 'All notifications read',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                Container(
                  key: const ValueKey('realtime_status_pill'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: chipBg,
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        state.label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: dotColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _NotificationFilterStrip extends StatelessWidget {
  const _NotificationFilterStrip({
    required this.selectedCategory,
    required this.unreadOnly,
    required this.onCategorySelected,
    required this.onToggleUnreadOnly,
  });

  final AppNotificationCategory? selectedCategory;
  final bool unreadOnly;
  final ValueChanged<AppNotificationCategory> onCategorySelected;
  final ValueChanged<bool> onToggleUnreadOnly;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.xs,
      runSpacing: 6,
      children: [
        FilterChip(
          key: const ValueKey('notif_filter_unread'),
          label: const Text('Unread Only'),
          selected: unreadOnly,
          onSelected: onToggleUnreadOnly,
        ),
        for (final cat in const [
          AppNotificationCategory.reportUpdate,
          AppNotificationCategory.dispatch,
          AppNotificationCategory.proofVerification,
          AppNotificationCategory.resolution,
        ])
          FilterChip(
            key: ValueKey('notif_filter_${cat.apiKey}'),
            label: Text(cat.label),
            selected: selectedCategory == cat,
            onSelected: (_) => onCategorySelected(cat),
          ),
      ],
    );
  }
}

class _NotificationTileCard extends StatelessWidget {
  const _NotificationTileCard({
    required this.item,
    required this.onTap,
    this.onMarkRead,
  });

  final AppNotification item;
  final VoidCallback onTap;
  final VoidCallback? onMarkRead;

  String _formatTimestamp(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1 && !diff.isNegative) return 'Just now';
    if (diff.inMinutes < 60 && !diff.isNegative) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24 && !diff.isNegative) return '${diff.inHours}h ago';
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day}/${dt.month}/${dt.year} $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color accent, Color bg) = switch (item.category) {
      AppNotificationCategory.dispatch => (
          Icons.local_shipping_outlined,
          const Color(0xFF0284C7),
          const Color(0xFFE0F2FE),
        ),
      AppNotificationCategory.proofVerification => (
          Icons.fact_check_outlined,
          item.eventKey == 'proof_rejected'
              ? AppColors.alertCoral
              : AppColors.warningAmber,
          item.eventKey == 'proof_rejected'
              ? AppColors.alertCoralBg
              : AppColors.warningAmberBg,
        ),
      AppNotificationCategory.resolution => (
          Icons.verified_rounded,
          AppColors.primaryGreen,
          AppColors.softMint,
        ),
      AppNotificationCategory.reportUpdate ||
      AppNotificationCategory.system =>
        (
          Icons.eco_outlined,
          AppColors.deepForest,
          AppColors.mintSurface,
        ),
    };

    return EcoLayeredCard(
      key: ValueKey('notification_card_${item.id}'),
      padding: const EdgeInsets.all(AppSpacing.cardPaddingCompact),
      borderRadius: AppRadii.lg,
      gradient: item.isRead
          ? AppGradients.layeredSurface
          : AppGradients.mintHeroSurface,
      borderColor: item.isRead
          ? AppColors.subtleDivider
          : AppColors.primaryGreen.withValues(alpha: 0.45),
      showBottomBevel: false,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AppRadii.md),
            ),
            child: Icon(icon, size: 19, color: accent),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (!item.isRead) ...[
                      Container(
                        key: ValueKey('unread_dot_${item.id}'),
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppColors.primaryGreen,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        item.title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              item.isRead ? FontWeight.w600 : FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _formatTimestamp(item.createdAt),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  item.body,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textSecondary,
                    height: 1.38,
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(AppRadii.pill),
                        ),
                        child: Text(
                          item.category.label,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                      if (onMarkRead != null)
                        TextButton(
                          key: ValueKey('mark_read_btn_${item.id}'),
                          onPressed: onMarkRead,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                          ),
                          child: const Text('Mark read'),
                        ),
                    ],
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
