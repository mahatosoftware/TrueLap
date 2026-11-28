import 'package:flutter/foundation.dart';

enum QueueItemStatus {
  pending,
  claimed,
  ready,
  displaying,
  completed,
  onHold,
  cancelled,
  failed,
}

enum QueuePriority {
  critical,
  high,
  normal,
  low,
}

enum ResultDisplayTemplate {
  heatResult,
  raceFinal,
  qualificationSummary,
  medalPresentation,
  teamStandings,
  categoryLeaderboard,
  eventLeaderboard,
  nextRaceLineup,
  liveClock,
  officialAnnouncement,
}

enum DeviceDeliveryStatus {
  pending,
  acknowledged,
  rendered,
  failed,
  offline,
}

/// Delivery status per targeted display screen
@immutable
class DeviceDeliveryRecord {
  final String deviceId;
  final String deviceName;
  final DeviceDeliveryStatus status;
  final DateTime? sentAt;
  final DateTime? acknowledgedAt;
  final DateTime? renderedAt;
  final String? errorMessage;

  const DeviceDeliveryRecord({
    required this.deviceId,
    required this.deviceName,
    this.status = DeviceDeliveryStatus.pending,
    this.sentAt,
    this.acknowledgedAt,
    this.renderedAt,
    this.errorMessage,
  });

  bool get isRenderConfirmed => status == DeviceDeliveryStatus.rendered;
  bool get hasException => status == DeviceDeliveryStatus.failed || status == DeviceDeliveryStatus.offline;

  DeviceDeliveryRecord copyWith({
    DeviceDeliveryStatus? status,
    DateTime? sentAt,
    DateTime? acknowledgedAt,
    DateTime? renderedAt,
    String? errorMessage,
  }) =>
      DeviceDeliveryRecord(
        deviceId: deviceId,
        deviceName: deviceName,
        status: status ?? this.status,
        sentAt: sentAt ?? this.sentAt,
        acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
        renderedAt: renderedAt ?? this.renderedAt,
        errorMessage: errorMessage ?? this.errorMessage,
      );

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'deviceName': deviceName,
    'status': status.name,
    if (sentAt != null) 'sentAt': sentAt!.toIso8601String(),
    if (acknowledgedAt != null) 'acknowledgedAt': acknowledgedAt!.toIso8601String(),
    if (renderedAt != null) 'renderedAt': renderedAt!.toIso8601String(),
    if (errorMessage != null) 'errorMessage': errorMessage,
  };

  factory DeviceDeliveryRecord.fromJson(Map<String, dynamic> json) => DeviceDeliveryRecord(
    deviceId: json['deviceId'] as String,
    deviceName: json['deviceName'] as String? ?? 'Screen',
    status: DeviceDeliveryStatus.values.byName(json['status'] as String? ?? 'pending'),
    sentAt: json['sentAt'] != null ? DateTime.parse(json['sentAt'] as String) : null,
    acknowledgedAt: json['acknowledgedAt'] != null ? DateTime.parse(json['acknowledgedAt'] as String) : null,
    renderedAt: json['renderedAt'] != null ? DateTime.parse(json['renderedAt'] as String) : null,
    errorMessage: json['errorMessage'] as String?,
  );
}

/// Audit history entry tracking every queue status transition.
@immutable
class QueueTransitionHistory {
  final String historyId;
  final String queueItemId;
  final QueueItemStatus fromStatus;
  final QueueItemStatus toStatus;
  final String actorUserId;
  final String actorName;
  final DateTime timestamp;
  final String? notes;

  const QueueTransitionHistory({
    required this.historyId,
    required this.queueItemId,
    required this.fromStatus,
    required this.toStatus,
    required this.actorUserId,
    required this.actorName,
    required this.timestamp,
    this.notes,
  });

  Map<String, dynamic> toJson() => {
    'historyId': historyId,
    'queueItemId': queueItemId,
    'fromStatus': fromStatus.name,
    'toStatus': toStatus.name,
    'actorUserId': actorUserId,
    'actorName': actorName,
    'timestamp': timestamp.toIso8601String(),
    if (notes != null) 'notes': notes,
  };

  factory QueueTransitionHistory.fromJson(Map<String, dynamic> json) => QueueTransitionHistory(
    historyId: json['historyId'] as String,
    queueItemId: json['queueItemId'] as String,
    fromStatus: QueueItemStatus.values.byName(json['fromStatus'] as String),
    toStatus: QueueItemStatus.values.byName(json['toStatus'] as String),
    actorUserId: json['actorUserId'] as String,
    actorName: json['actorName'] as String? ?? 'Operator',
    timestamp: DateTime.parse(json['timestamp'] as String),
    notes: json['notes'] as String?,
  );
}

/// Core centralized queue item representing an approved result awaiting presentation.
@immutable
class ResultDisplayQueueItem {
  final String queueItemId;
  final String organizationId;
  final String eventId;
  final String categoryId;
  final String categoryName;
  final String raceId;
  final String raceName;
  final String? roundId;
  final String? roundName;
  final String heatId;
  final int heatNumber;
  final String resultId;
  final int resultVersion;
  final String resultType; // 'heat_result' | 'race_final' | 'qualification'
  final QueueItemStatus status;
  final QueuePriority priority;
  final int participantCount;
  final String? winnerName;
  final String? winnerBib;
  final String? winnerTimeFormatted;
  final bool isApproved;
  final String? refereeUserId;
  final DateTime submittedAt;
  final String submittedBy;
  final String? claimedBy;
  final String? claimedByName;
  final DateTime? claimedAt;
  final ResultDisplayTemplate selectedTemplate;
  final List<String> targetDisplayIds;
  final DateTime? activeDisplayStartedAt;
  final DateTime? completedAt;
  final String? completedBy;
  final String? holdReason;
  final String? failureReason;
  final int sortOrder;
  final DateTime updatedAt;

  const ResultDisplayQueueItem({
    required this.queueItemId,
    required this.organizationId,
    required this.eventId,
    required this.categoryId,
    required this.categoryName,
    required this.raceId,
    required this.raceName,
    this.roundId,
    this.roundName,
    required this.heatId,
    required this.heatNumber,
    required this.resultId,
    this.resultVersion = 1,
    this.resultType = 'heat_result',
    this.status = QueueItemStatus.pending,
    this.priority = QueuePriority.normal,
    this.participantCount = 0,
    this.winnerName,
    this.winnerBib,
    this.winnerTimeFormatted,
    this.isApproved = true,
    this.refereeUserId,
    required this.submittedAt,
    this.submittedBy = 'system',
    this.claimedBy,
    this.claimedByName,
    this.claimedAt,
    this.selectedTemplate = ResultDisplayTemplate.heatResult,
    this.targetDisplayIds = const [],
    this.activeDisplayStartedAt,
    this.completedAt,
    this.completedBy,
    this.holdReason,
    this.failureReason,
    this.sortOrder = 100,
    required this.updatedAt,
  });

  bool canTransitionTo(QueueItemStatus newStatus) {
    if (status == newStatus) return true;
    switch (status) {
      case QueueItemStatus.pending:
        return newStatus == QueueItemStatus.claimed ||
            newStatus == QueueItemStatus.onHold ||
            newStatus == QueueItemStatus.cancelled;
      case QueueItemStatus.claimed:
        return newStatus == QueueItemStatus.pending || // released
            newStatus == QueueItemStatus.ready ||
            newStatus == QueueItemStatus.displaying ||
            newStatus == QueueItemStatus.onHold ||
            newStatus == QueueItemStatus.cancelled;
      case QueueItemStatus.ready:
        return newStatus == QueueItemStatus.displaying ||
            newStatus == QueueItemStatus.claimed ||
            newStatus == QueueItemStatus.onHold ||
            newStatus == QueueItemStatus.cancelled;
      case QueueItemStatus.displaying:
        return newStatus == QueueItemStatus.completed ||
            newStatus == QueueItemStatus.onHold ||
            newStatus == QueueItemStatus.cancelled ||
            newStatus == QueueItemStatus.failed;
      case QueueItemStatus.onHold:
        return newStatus == QueueItemStatus.pending ||
            newStatus == QueueItemStatus.ready ||
            newStatus == QueueItemStatus.cancelled;
      case QueueItemStatus.failed:
        return newStatus == QueueItemStatus.ready ||
            newStatus == QueueItemStatus.cancelled;
      case QueueItemStatus.completed:
      case QueueItemStatus.cancelled:
        return false; // Terminal states
    }
  }

  ResultDisplayQueueItem copyWith({
    QueueItemStatus? status,
    QueuePriority? priority,
    String? claimedBy,
    String? claimedByName,
    DateTime? claimedAt,
    ResultDisplayTemplate? selectedTemplate,
    List<String>? targetDisplayIds,
    DateTime? activeDisplayStartedAt,
    DateTime? completedAt,
    String? completedBy,
    String? holdReason,
    String? failureReason,
    int? sortOrder,
    DateTime? updatedAt,
  }) =>
      ResultDisplayQueueItem(
        queueItemId: queueItemId,
        organizationId: organizationId,
        eventId: eventId,
        categoryId: categoryId,
        categoryName: categoryName,
        raceId: raceId,
        raceName: raceName,
        roundId: roundId,
        roundName: roundName,
        heatId: heatId,
        heatNumber: heatNumber,
        resultId: resultId,
        resultVersion: resultVersion,
        resultType: resultType,
        status: status ?? this.status,
        priority: priority ?? this.priority,
        participantCount: participantCount,
        winnerName: winnerName,
        winnerBib: winnerBib,
        winnerTimeFormatted: winnerTimeFormatted,
        isApproved: isApproved,
        refereeUserId: refereeUserId,
        submittedAt: submittedAt,
        submittedBy: submittedBy,
        claimedBy: claimedBy ?? this.claimedBy,
        claimedByName: claimedByName ?? this.claimedByName,
        claimedAt: claimedAt ?? this.claimedAt,
        selectedTemplate: selectedTemplate ?? this.selectedTemplate,
        targetDisplayIds: targetDisplayIds ?? this.targetDisplayIds,
        activeDisplayStartedAt: activeDisplayStartedAt ?? this.activeDisplayStartedAt,
        completedAt: completedAt ?? this.completedAt,
        completedBy: completedBy ?? this.completedBy,
        holdReason: holdReason ?? this.holdReason,
        failureReason: failureReason ?? this.failureReason,
        sortOrder: sortOrder ?? this.sortOrder,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
    'queueItemId': queueItemId,
    'organizationId': organizationId,
    'eventId': eventId,
    'categoryId': categoryId,
    'categoryName': categoryName,
    'raceId': raceId,
    'raceName': raceName,
    if (roundId != null) 'roundId': roundId,
    if (roundName != null) 'roundName': roundName,
    'heatId': heatId,
    'heatNumber': heatNumber,
    'resultId': resultId,
    'resultVersion': resultVersion,
    'resultType': resultType,
    'status': status.name,
    'priority': priority.name,
    'participantCount': participantCount,
    if (winnerName != null) 'winnerName': winnerName,
    if (winnerBib != null) 'winnerBib': winnerBib,
    if (winnerTimeFormatted != null) 'winnerTimeFormatted': winnerTimeFormatted,
    'isApproved': isApproved,
    if (refereeUserId != null) 'refereeUserId': refereeUserId,
    'submittedAt': submittedAt.toIso8601String(),
    'submittedBy': submittedBy,
    if (claimedBy != null) 'claimedBy': claimedBy,
    if (claimedByName != null) 'claimedByName': claimedByName,
    if (claimedAt != null) 'claimedAt': claimedAt!.toIso8601String(),
    'selectedTemplate': selectedTemplate.name,
    'targetDisplayIds': targetDisplayIds,
    if (activeDisplayStartedAt != null) 'activeDisplayStartedAt': activeDisplayStartedAt!.toIso8601String(),
    if (completedAt != null) 'completedAt': completedAt!.toIso8601String(),
    if (completedBy != null) 'completedBy': completedBy,
    if (holdReason != null) 'holdReason': holdReason,
    if (failureReason != null) 'failureReason': failureReason,
    'sortOrder': sortOrder,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory ResultDisplayQueueItem.fromJson(Map<String, dynamic> json) => ResultDisplayQueueItem(
    queueItemId: json['queueItemId'] as String,
    organizationId: json['organizationId'] as String,
    eventId: json['eventId'] as String,
    categoryId: json['categoryId'] as String? ?? 'cat_default',
    categoryName: json['categoryName'] as String? ?? 'Open',
    raceId: json['raceId'] as String,
    raceName: json['raceName'] as String? ?? 'Sprint',
    roundId: json['roundId'] as String?,
    roundName: json['roundName'] as String?,
    heatId: json['heatId'] as String,
    heatNumber: (json['heatNumber'] as num?)?.toInt() ?? 1,
    resultId: json['resultId'] as String,
    resultVersion: (json['resultVersion'] as num?)?.toInt() ?? 1,
    resultType: json['resultType'] as String? ?? 'heat_result',
    status: QueueItemStatus.values.byName(json['status'] as String? ?? 'pending'),
    priority: QueuePriority.values.byName(json['priority'] as String? ?? 'normal'),
    participantCount: (json['participantCount'] as num?)?.toInt() ?? 0,
    winnerName: json['winnerName'] as String?,
    winnerBib: json['winnerBib'] as String?,
    winnerTimeFormatted: json['winnerTimeFormatted'] as String?,
    isApproved: json['isApproved'] as bool? ?? true,
    refereeUserId: json['refereeUserId'] as String?,
    submittedAt: DateTime.parse(json['submittedAt'] as String),
    submittedBy: json['submittedBy'] as String? ?? 'system',
    claimedBy: json['claimedBy'] as String?,
    claimedByName: json['claimedByName'] as String?,
    claimedAt: json['claimedAt'] != null ? DateTime.parse(json['claimedAt'] as String) : null,
    selectedTemplate: ResultDisplayTemplate.values.byName(json['selectedTemplate'] as String? ?? 'heatResult'),
    targetDisplayIds: List<String>.from(json['targetDisplayIds'] as List<dynamic>? ?? []),
    activeDisplayStartedAt: json['activeDisplayStartedAt'] != null ? DateTime.parse(json['activeDisplayStartedAt'] as String) : null,
    completedAt: json['completedAt'] != null ? DateTime.parse(json['completedAt'] as String) : null,
    completedBy: json['completedBy'] as String?,
    holdReason: json['holdReason'] as String?,
    failureReason: json['failureReason'] as String?,
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 100,
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );
}
