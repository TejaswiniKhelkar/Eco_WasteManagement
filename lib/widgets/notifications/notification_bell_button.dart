import 'package:flutter/material.dart';

import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';

/// AppBar action bell icon displaying live unread notification count and
/// navigating to the Notification Center when tapped.
class NotificationBellButton extends StatelessWidget {
  const NotificationBellButton({
    super.key,
    required this.notificationService,
    required this.onPressed,
  });

  final NotificationService notificationService;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: notificationService.unreadCount,
      builder: (context, count, _) {
        return IconButton(
          key: const ValueKey('notification_bell_button'),
          tooltip: count > 0
              ? 'Notifications ($count unread)'
              : 'Notifications',
          onPressed: onPressed,
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(Icons.notifications_none_rounded),
              if (count > 0)
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    key: const ValueKey('notification_unread_badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    constraints: const BoxConstraints(minWidth: 17),
                    decoration: BoxDecoration(
                      color: AppColors.alertCoral,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      border: Border.all(color: Colors.white, width: 1.3),
                    ),
                    child: Text(
                      count > 99 ? '99+' : '$count',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
