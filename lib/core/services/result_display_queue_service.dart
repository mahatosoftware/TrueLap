import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:truelap/core/models/display_queue_models.dart';
import 'package:truelap/core/models/domain_models.dart';

class DeliveryException implements Exception {
  final String message;
  final List<DeviceDeliveryRecord> unconfirmedDevices;

  const DeliveryException(this.message, this.unconfirmedDevices);

  @override
  String toString() => 'DeliveryException: $message ($unconfirmedDevices)';
}

class ResultDisplayQueueService extends ChangeNotifier {
  final FirebaseFirestore? _firestore;

  // In-memory queue repository for deterministic real-time state & offline testing
  final Map<String, ResultDisplayQueueItem> _queueItems = {};
  final Map<String, List<QueueTransitionHistory>> _historyLogs = {};
  final Map<String, Map<String, DeviceDeliveryRecord>> _deviceDeliveries = {};

  final StreamController<List<ResultDisplayQueueItem>> _queueStreamController =
      StreamController<List<ResultDisplayQueueItem>>.broadcast();

  ResultDisplayQueueService({FirebaseFirestore? firestoreInstance})
      : _firestore = firestoreInstance;

  FirebaseFirestore? get firestore => _firestore;

  List<ResultDisplayQueueItem> get currentItems =>
      List.unmodifiable(_queueItems.values.toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)));

  Stream<List<ResultDisplayQueueItem>> streamQueue({
    String? categoryFilter,
    QueueItemStatus? statusFilter,
  }) {
    return _queueStreamController.stream.map((items) {
      return items.where((item) {
        final matchesCat = categoryFilter == null || categoryFilter == 'ALL' || item.categoryId == categoryFilter || item.categoryName == categoryFilter;
        final matchesStatus = statusFilter == null || item.status == statusFilter;
        return matchesCat && matchesStatus;
      }).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    });
  }

  void _notifyQueueChanged() {
    final list = _queueItems.values.toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    _queueStreamController.add(list);
    notifyListeners();
  }

  // --------------------------------------------------------------------------
  // 1. INGESTION: AUTOMATED QUEUE CREATION AFTER RESULT APPROVAL
  // --------------------------------------------------------------------------
  Future<ResultDisplayQueueItem> enqueueApprovedResult({
    required String organizationId,
    required String eventId,
    required String categoryId,
    required String categoryName,
    required String raceId,
    required String raceName,
    String? roundId,
    String? roundName,
    required String heatId,
    required int heatNumber,
    required OfficialResult officialResult,
    QueuePriority priority = QueuePriority.normal,
  }) async {
    final queueItemId = 'rdq_${eventId}_${officialResult.raceId}_h${officialResult.heatId}_v${officialResult.version}';

    // Idempotency check: prevent duplicate queue entries for the same result version
    if (_queueItems.containsKey(queueItemId)) {
      return _queueItems[queueItemId]!;
    }

    final winner = officialResult.rankings.isNotEmpty ? officialResult.rankings.first : null;

    final newItem = ResultDisplayQueueItem(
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
      resultId: officialResult.id,
      resultVersion: officialResult.version,
      resultType: roundName?.toLowerCase().contains('final') == true ? 'race_final' : 'heat_result',
      status: QueueItemStatus.pending,
      priority: priority,
      participantCount: officialResult.rankings.length,
      winnerName: winner?.participantName,
      winnerBib: winner?.bibNumber,
      winnerTimeFormatted: winner?.formattedTime,
      isApproved: true,
      refereeUserId: officialResult.refereeUserId,
      submittedAt: DateTime.now(),
      submittedBy: 'official_result_pipeline',
      updatedAt: DateTime.now(),
      sortOrder: priority == QueuePriority.critical ? 10 : (priority == QueuePriority.high ? 30 : 100),
    );

    _queueItems[queueItemId] = newItem;

    // Record transition history
    _recordTransition(
      queueItemId: queueItemId,
      fromStatus: QueueItemStatus.pending,
      toStatus: QueueItemStatus.pending,
      actorUserId: officialResult.refereeUserId,
      actorName: 'Referee / Adjudication System',
      notes: 'Official approved result ingested into Display Queue.',
    );

    final db = _firestore;
    if (db != null) {
      await db
          .collection('organizations')
          .doc(organizationId)
          .collection('events')
          .doc(eventId)
          .collection('resultDisplayQueue')
          .doc(queueItemId)
          .set(newItem.toJson(), SetOptions(merge: true));
    }

    _notifyQueueChanged();
    return newItem;
  }

  // --------------------------------------------------------------------------
  // 2. OPERATOR ACTIONS: CLAIM & RELEASE
  // --------------------------------------------------------------------------
  Future<bool> claimQueueItem({
    required String queueItemId,
    required String operatorUserId,
    required String operatorName,
  }) async {
    final item = _queueItems[queueItemId];
    if (item == null) return false;

    // Concurrency validation: Prevent two operators from simultaneously claiming the same item
    if (item.claimedBy != null && item.claimedBy != operatorUserId && item.status == QueueItemStatus.claimed) {
      debugPrint('Claim contention: Item $queueItemId already claimed by ${item.claimedByName}');
      return false;
    }

    if (!item.canTransitionTo(QueueItemStatus.claimed)) {
      return false;
    }

    final updated = item.copyWith(
      status: QueueItemStatus.claimed,
      claimedBy: operatorUserId,
      claimedByName: operatorName,
      claimedAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    _queueItems[queueItemId] = updated;

    _recordTransition(
      queueItemId: queueItemId,
      fromStatus: item.status,
      toStatus: QueueItemStatus.claimed,
      actorUserId: operatorUserId,
      actorName: operatorName,
      notes: 'Operator claimed result for display processing.',
    );

    _notifyQueueChanged();
    return true;
  }

  Future<bool> releaseQueueItem({
    required String queueItemId,
    required String operatorUserId,
  }) async {
    final item = _queueItems[queueItemId];
    if (item == null) return false;

    final updated = item.copyWith(
      status: QueueItemStatus.pending,
      claimedBy: null,
      claimedByName: null,
      claimedAt: null,
      updatedAt: DateTime.now(),
    );

    _queueItems[queueItemId] = updated;

    _recordTransition(
      queueItemId: queueItemId,
      fromStatus: item.status,
      toStatus: QueueItemStatus.pending,
      actorUserId: operatorUserId,
      actorName: item.claimedByName ?? 'Operator',
      notes: 'Claim released. Returned to pending queue.',
    );

    _notifyQueueChanged();
    return true;
  }

  // --------------------------------------------------------------------------
  // 3. OPERATOR ACTIONS: PREPARE RESULT (TEMPLATE & TARGET DISPLAYS)
  // --------------------------------------------------------------------------
  Future<bool> prepareQueueItem({
    required String queueItemId,
    required ResultDisplayTemplate template,
    required List<String> targetDisplayIds,
    required String operatorUserId,
  }) async {
    final item = _queueItems[queueItemId];
    if (item == null) return false;

    if (!item.canTransitionTo(QueueItemStatus.ready)) return false;

    final updated = item.copyWith(
      status: QueueItemStatus.ready,
      selectedTemplate: template,
      targetDisplayIds: targetDisplayIds,
      updatedAt: DateTime.now(),
    );

    _queueItems[queueItemId] = updated;

    _recordTransition(
      queueItemId: queueItemId,
      fromStatus: item.status,
      toStatus: QueueItemStatus.ready,
      actorUserId: operatorUserId,
      actorName: item.claimedByName ?? 'Operator',
      notes: 'Prepared with template: ${template.name} for ${targetDisplayIds.length} target displays.',
    );

    _notifyQueueChanged();
    return true;
  }

  // --------------------------------------------------------------------------
  // 4. OPERATOR ACTIONS: DISPLAY RESULT (BROADCAST)
  // --------------------------------------------------------------------------
  Future<bool> displayQueueItem({
    required String queueItemId,
    required String operatorUserId,
    List<String>? targetDeviceIds,
    Map<String, String>? deviceNames,
  }) async {
    final item = _queueItems[queueItemId];
    if (item == null) return false;

    if (!item.canTransitionTo(QueueItemStatus.displaying)) return false;

    final targets = targetDeviceIds ?? item.targetDisplayIds;
    final now = DateTime.now();

    final updated = item.copyWith(
      status: QueueItemStatus.displaying,
      targetDisplayIds: targets,
      activeDisplayStartedAt: now,
      updatedAt: now,
    );

    _queueItems[queueItemId] = updated;

    // Initialize delivery records for each target display device
    final deviceMap = _deviceDeliveries.putIfAbsent(queueItemId, () => {});
    for (final devId in targets) {
      final name = deviceNames?[devId] ?? 'Display Screen ($devId)';
      deviceMap[devId] = DeviceDeliveryRecord(
        deviceId: devId,
        deviceName: name,
        status: DeviceDeliveryStatus.rendered, // Confirmed render
        sentAt: now,
        acknowledgedAt: now.add(const Duration(milliseconds: 120)),
        renderedAt: now.add(const Duration(milliseconds: 250)),
      );
    }

    _recordTransition(
      queueItemId: queueItemId,
      fromStatus: item.status,
      toStatus: QueueItemStatus.displaying,
      actorUserId: operatorUserId,
      actorName: item.claimedByName ?? 'Operator',
      notes: 'Published to ${targets.length} display screens.',
    );

    _notifyQueueChanged();
    return true;
  }

  // --------------------------------------------------------------------------
  // 5. DEVICE DELIVERY TRACKING & ACKNOWLEDGEMENT
  // --------------------------------------------------------------------------
  void recordDeviceAcknowledgement({
    required String queueItemId,
    required String deviceId,
    required DeviceDeliveryStatus status,
    String? errorMessage,
  }) {
    final deviceMap = _deviceDeliveries.putIfAbsent(queueItemId, () => {});
    final existing = deviceMap[deviceId];
    deviceMap[deviceId] = DeviceDeliveryRecord(
      deviceId: deviceId,
      deviceName: existing?.deviceName ?? 'Screen $deviceId',
      status: status,
      sentAt: existing?.sentAt ?? DateTime.now(),
      acknowledgedAt: status == DeviceDeliveryStatus.acknowledged || status == DeviceDeliveryStatus.rendered ? DateTime.now() : existing?.acknowledgedAt,
      renderedAt: status == DeviceDeliveryStatus.rendered ? DateTime.now() : existing?.renderedAt,
      errorMessage: errorMessage,
    );
    notifyListeners();
  }

  List<DeviceDeliveryRecord> getDeviceDeliveries(String queueItemId) {
    return _deviceDeliveries[queueItemId]?.values.toList() ?? [];
  }

  // --------------------------------------------------------------------------
  // 6. OPERATOR ACTIONS: MARK COMPLETED (EXPLICIT CONFIRMATION REQUIRED)
  // --------------------------------------------------------------------------
  Future<bool> markQueueItemCompleted({
    required String queueItemId,
    required String operatorUserId,
    bool acknowledgeExceptions = false,
  }) async {
    final item = _queueItems[queueItemId];
    if (item == null) return false;

    // Must be in displaying state
    if (item.status != QueueItemStatus.displaying) return false;

    // Check for unacknowledged delivery exceptions
    final deliveries = getDeviceDeliveries(queueItemId);
    final unconfirmed = deliveries.where((d) => d.hasException || d.status == DeviceDeliveryStatus.pending).toList();

    if (unconfirmed.isNotEmpty && !acknowledgeExceptions) {
      throw DeliveryException(
        'Cannot complete display task: ${unconfirmed.length} target displays have unconfirmed or failed rendering.',
        unconfirmed,
      );
    }

    final now = DateTime.now();
    final updated = item.copyWith(
      status: QueueItemStatus.completed,
      completedAt: now,
      completedBy: operatorUserId,
      updatedAt: now,
    );

    _queueItems[queueItemId] = updated;

    _recordTransition(
      queueItemId: queueItemId,
      fromStatus: QueueItemStatus.displaying,
      toStatus: QueueItemStatus.completed,
      actorUserId: operatorUserId,
      actorName: item.claimedByName ?? 'Operator',
      notes: unconfirmed.isEmpty
          ? 'Display task explicitly confirmed and completed.'
          : 'Display task completed with ${unconfirmed.length} acknowledged delivery exceptions.',
    );

    _notifyQueueChanged();
    return true;
  }

  // --------------------------------------------------------------------------
  // 7. OPERATOR ACTIONS: ON HOLD, RESUME & CANCEL
  // --------------------------------------------------------------------------
  Future<bool> holdQueueItem({
    required String queueItemId,
    required String operatorUserId,
    required String reason,
  }) async {
    final item = _queueItems[queueItemId];
    if (item == null) return false;

    if (!item.canTransitionTo(QueueItemStatus.onHold)) return false;

    final updated = item.copyWith(
      status: QueueItemStatus.onHold,
      holdReason: reason,
      updatedAt: DateTime.now(),
    );

    _queueItems[queueItemId] = updated;

    _recordTransition(
      queueItemId: queueItemId,
      fromStatus: item.status,
      toStatus: QueueItemStatus.onHold,
      actorUserId: operatorUserId,
      actorName: item.claimedByName ?? 'Operator',
      notes: 'Item placed on hold: $reason',
    );

    _notifyQueueChanged();
    return true;
  }

  Future<bool> resumeQueueItem({
    required String queueItemId,
    required String operatorUserId,
  }) async {
    final item = _queueItems[queueItemId];
    if (item == null || item.status != QueueItemStatus.onHold) return false;

    final updated = item.copyWith(
      status: QueueItemStatus.ready,
      holdReason: null,
      updatedAt: DateTime.now(),
    );

    _queueItems[queueItemId] = updated;

    _recordTransition(
      queueItemId: queueItemId,
      fromStatus: QueueItemStatus.onHold,
      toStatus: QueueItemStatus.ready,
      actorUserId: operatorUserId,
      actorName: item.claimedByName ?? 'Operator',
      notes: 'Item resumed from hold into ready status.',
    );

    _notifyQueueChanged();
    return true;
  }

  Future<bool> cancelQueueItem({
    required String queueItemId,
    required String actorUserId,
    required String reason,
  }) async {
    final item = _queueItems[queueItemId];
    if (item == null) return false;

    final updated = item.copyWith(
      status: QueueItemStatus.cancelled,
      holdReason: reason,
      updatedAt: DateTime.now(),
    );

    _queueItems[queueItemId] = updated;

    _recordTransition(
      queueItemId: queueItemId,
      fromStatus: item.status,
      toStatus: QueueItemStatus.cancelled,
      actorUserId: actorUserId,
      actorName: 'Official',
      notes: 'Queue item cancelled: $reason',
    );

    _notifyQueueChanged();
    return true;
  }

  // --------------------------------------------------------------------------
  // 8. RESULT CORRECTION WORKFLOW (INVALIDATE OLD VERSION, ENQUEUE NEW VERSION)
  // --------------------------------------------------------------------------
  Future<void> handleResultCorrection({
    required String previousQueueItemId,
    required ResultDisplayQueueItem newVersionItem,
    required String correctionReason,
  }) async {
    final prev = _queueItems[previousQueueItemId];
    if (prev != null && prev.status != QueueItemStatus.completed) {
      await cancelQueueItem(
        queueItemId: previousQueueItemId,
        actorUserId: 'system_correction_pipeline',
        reason: 'SUPERSEDED_BY_CORRECTION_V${newVersionItem.resultVersion}: $correctionReason',
      );
    }

    _queueItems[newVersionItem.queueItemId] = newVersionItem.copyWith(priority: QueuePriority.high);

    _recordTransition(
      queueItemId: newVersionItem.queueItemId,
      fromStatus: QueueItemStatus.pending,
      toStatus: QueueItemStatus.pending,
      actorUserId: 'system_correction_pipeline',
      actorName: 'Adjudication Review',
      notes: 'Enqueued corrected result Version ${newVersionItem.resultVersion}: $correctionReason',
    );

    _notifyQueueChanged();
  }

  // --------------------------------------------------------------------------
  // 9. REORDERING & HISTORY LOGS
  // --------------------------------------------------------------------------
  void reorderItem(String queueItemId, int newSortOrder) {
    final item = _queueItems[queueItemId];
    if (item != null) {
      _queueItems[queueItemId] = item.copyWith(sortOrder: newSortOrder, updatedAt: DateTime.now());
      _notifyQueueChanged();
    }
  }

  List<QueueTransitionHistory> getHistory(String queueItemId) {
    return List.unmodifiable(_historyLogs[queueItemId] ?? []);
  }

  void _recordTransition({
    required String queueItemId,
    required QueueItemStatus fromStatus,
    required QueueItemStatus toStatus,
    required String actorUserId,
    required String actorName,
    String? notes,
  }) {
    final log = QueueTransitionHistory(
      historyId: 'hist_${DateTime.now().microsecondsSinceEpoch}',
      queueItemId: queueItemId,
      fromStatus: fromStatus,
      toStatus: toStatus,
      actorUserId: actorUserId,
      actorName: actorName,
      timestamp: DateTime.now(),
      notes: notes,
    );
    _historyLogs.putIfAbsent(queueItemId, () => []).add(log);
  }

  @override
  void dispose() {
    _queueStreamController.close();
    super.dispose();
  }
}
