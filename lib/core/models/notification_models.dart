enum NotificationType {
  joinRequestSubmitted('Join Request Sent'),
  joinRequestReceived('New Join Request'),
  joinRequestApproved('Request Approved'),
  joinRequestRejected('Request Rejected'),
  general('Notification');

  final String label;
  const NotificationType(this.label);

  static NotificationType fromString(String? raw) {
    if (raw == null || raw.isEmpty) return NotificationType.general;
    return NotificationType.values.where((t) => t.name == raw).firstOrNull ??
        NotificationType.general;
  }
}

/// Persistent in-app (and FCM push-ready) notification entity with deterministic IDs
/// to guarantee deduplicated delivery per recipient and event.
class AppNotification {
  final String id;
  final String recipientUserId;
  final NotificationType type;
  final String title;
  final String body;
  final String organizationId;
  final String organizationName;
  final String? requestId;
  final String deepLink;
  final bool isRead;
  final DateTime createdAt;
  final DateTime? readAt;

  const AppNotification({
    required this.id,
    required this.recipientUserId,
    required this.type,
    required this.title,
    required this.body,
    required this.organizationId,
    this.organizationName = '',
    this.requestId,
    this.deepLink = '',
    this.isRead = false,
    required this.createdAt,
    this.readAt,
  });

  /// Deterministic ID ensures each authorized recipient receives at most one
  /// notification per join request event.
  static String deterministicId({
    required NotificationType type,
    required String requestId,
    required String recipientUserId,
  }) =>
      'notif_${type.name}_${requestId}_$recipientUserId';

  AppNotification copyWith({
    bool? isRead,
    DateTime? readAt,
  }) =>
      AppNotification(
        id: id,
        recipientUserId: recipientUserId,
        type: type,
        title: title,
        body: body,
        organizationId: organizationId,
        organizationName: organizationName,
        requestId: requestId,
        deepLink: deepLink,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
        readAt: readAt ?? this.readAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'recipientUserId': recipientUserId,
        'type': type.name,
        'title': title,
        'body': body,
        'organizationId': organizationId,
        'organizationName': organizationName,
        if (requestId != null) 'requestId': requestId,
        'deepLink': deepLink,
        'isRead': isRead,
        'createdAt': createdAt.toIso8601String(),
        if (readAt != null) 'readAt': readAt!.toIso8601String(),
      };

  static DateTime _parseDate(dynamic raw) {
    if (raw is DateTime) return raw;
    if (raw is String) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed;
    }
    try {
      final dynamic dt = (raw as dynamic).toDate();
      if (dt is DateTime) return dt;
    } catch (_) {}
    return DateTime.now();
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) => AppNotification(
        id: json['id'] as String? ?? '',
        recipientUserId: json['recipientUserId'] as String? ?? '',
        type: NotificationType.fromString(json['type'] as String?),
        title: json['title'] as String? ?? '',
        body: json['body'] as String? ?? '',
        organizationId: json['organizationId'] as String? ?? '',
        organizationName: json['organizationName'] as String? ?? '',
        requestId: json['requestId'] as String?,
        deepLink: json['deepLink'] as String? ?? '',
        isRead: json['isRead'] as bool? ?? false,
        createdAt: _parseDate(json['createdAt']),
        readAt: json['readAt'] != null ? _parseDate(json['readAt']) : null,
      );
}
