import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:truelap/core/models/notification_models.dart';
import 'package:truelap/core/services/notification_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// In-app Notification Centre showing read/unread join request and organization
/// notifications with mark-all-read and deep-link navigation.
class NotificationCenterScreen extends StatelessWidget {
  final NotificationService notificationService;
  final String userId;
  final ValueChanged<AppNotification>? onNotificationTap;

  const NotificationCenterScreen({
    super.key,
    required this.notificationService,
    required this.userId,
    this.onNotificationTap,
  });

  IconData _iconFor(NotificationType type) {
    return switch (type) {
      NotificationType.joinRequestReceived => Icons.person_add_alt_1_rounded,
      NotificationType.joinRequestSubmitted => Icons.hourglass_top_rounded,
      NotificationType.joinRequestApproved => Icons.check_circle_rounded,
      NotificationType.joinRequestRejected => Icons.cancel_rounded,
      NotificationType.general => Icons.notifications_rounded,
    };
  }

  Color _colorFor(NotificationType type) {
    return switch (type) {
      NotificationType.joinRequestReceived => TrueLapColors.electricBlue,
      NotificationType.joinRequestSubmitted => TrueLapColors.amberWarning,
      NotificationType.joinRequestApproved => TrueLapColors.emeraldVerified,
      NotificationType.joinRequestRejected => TrueLapColors.falseStartRed,
      NotificationType.general => TrueLapColors.indigo,
    };
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM, HH:mm');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.done_all_rounded, size: 18),
            label: const Text('Mark all read'),
            onPressed: () => notificationService.markAllAsRead(userId),
          ),
        ],
      ),
      body: StreamBuilder<List<AppNotification>>(
        stream: notificationService.streamUserNotifications(userId),
        builder: (context, snapshot) {
          final items = snapshot.data ??
              notificationService.getLocalNotificationsForUser(userId);
          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.notifications_none_rounded,
                        size: 56, color: TrueLapColors.textMuted),
                    SizedBox(height: 12),
                    Text(
                      'No notifications yet.',
                      style: TextStyle(color: TrueLapColors.textMuted),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final n = items[idx];
              final color = _colorFor(n.type);
              return Card(
                margin: EdgeInsets.zero,
                color: n.isRead
                    ? null
                    : color.withValues(alpha: 0.06),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: color.withValues(alpha: 0.14),
                    child: Icon(_iconFor(n.type), color: color, size: 20),
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          n.title,
                          style: TextStyle(
                            fontWeight: n.isRead ? FontWeight.w500 : FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      if (!n.isRead)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 2),
                      Text(n.body, style: const TextStyle(fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(
                        '${n.organizationName.isNotEmpty ? "${n.organizationName} • " : ""}${fmt.format(n.createdAt)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: TrueLapColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  onTap: () async {
                    await notificationService.markAsRead(n.id);
                    onNotificationTap?.call(n);
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
