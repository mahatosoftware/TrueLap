import 'dart:convert';
import 'package:uuid/uuid.dart';

enum OutboxStatus {
  pending,
  inFlight,
  synced,
  failed,
}

class OutboxEntry {
  final String id;
  final String idempotencyKey;
  final String entityType;
  final String action;
  final Map<String, dynamic> payload;
  final OutboxStatus status;
  final int retryCount;
  final String? lastError;
  final DateTime createdAt;
  final DateTime? syncedAt;

  const OutboxEntry({
    required this.id,
    required this.idempotencyKey,
    required this.entityType,
    required this.action,
    required this.payload,
    this.status = OutboxStatus.pending,
    this.retryCount = 0,
    this.lastError,
    required this.createdAt,
    this.syncedAt,
  });

  OutboxEntry copyWith({
    OutboxStatus? status,
    int? retryCount,
    String? lastError,
    DateTime? syncedAt,
  }) {
    return OutboxEntry(
      id: id,
      idempotencyKey: idempotencyKey,
      entityType: entityType,
      action: action,
      payload: payload,
      status: status ?? this.status,
      retryCount: retryCount ?? this.retryCount,
      lastError: lastError ?? this.lastError,
      createdAt: createdAt,
      syncedAt: syncedAt ?? this.syncedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'idempotencyKey': idempotencyKey,
    'entityType': entityType,
    'action': action,
    'payload': jsonEncode(payload),
    'status': status.name,
    'retryCount': retryCount,
    'lastError': lastError,
    'createdAt': createdAt.toIso8601String(),
    'syncedAt': syncedAt?.toIso8601String(),
  };

  factory OutboxEntry.fromJson(Map<String, dynamic> json) => OutboxEntry(
    id: json['id'] as String,
    idempotencyKey: json['idempotencyKey'] as String,
    entityType: json['entityType'] as String,
    action: json['action'] as String,
    payload: jsonDecode(json['payload'] as String) as Map<String, dynamic>,
    status: OutboxStatus.values.byName(json['status'] as String),
    retryCount: json['retryCount'] as int? ?? 0,
    lastError: json['lastError'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
    syncedAt: json['syncedAt'] != null ? DateTime.parse(json['syncedAt'] as String) : null,
  );
}

class OutboxSyncEngine {
  final List<OutboxEntry> _entries = [];
  final Set<String> _processedIdempotencyKeys = {};

  List<OutboxEntry> get pendingEntries =>
      _entries.where((e) => e.status == OutboxStatus.pending).toList();

  List<OutboxEntry> get allEntries => List.unmodifiable(_entries);

  /// Enqueues a new trackside action into the outbox with a unique idempotency key
  OutboxEntry enqueue({
    required String entityType,
    required String action,
    required Map<String, dynamic> payload,
    String? explicitKey,
  }) {
    final idempotencyKey = explicitKey ?? const Uuid().v4();

    // Prevent duplicate submission if key already exists
    final existingIndex = _entries.indexWhere((e) => e.idempotencyKey == idempotencyKey);
    if (existingIndex >= 0) {
      return _entries[existingIndex];
    }

    final entry = OutboxEntry(
      id: const Uuid().v4(),
      idempotencyKey: idempotencyKey,
      entityType: entityType,
      action: action,
      payload: payload,
      createdAt: DateTime.now(),
    );

    _entries.add(entry);
    return entry;
  }

  /// Simulates syncing a batch of outbox entries to cloud endpoint
  Future<int> processBatch({
    required Future<bool> Function(OutboxEntry entry) transmitRecord,
  }) async {
    int syncedCount = 0;
    final toProcess = pendingEntries;

    for (final entry in toProcess) {
      final index = _entries.indexWhere((e) => e.id == entry.id);
      if (index < 0) continue;

      // Mark in-flight
      _entries[index] = _entries[index].copyWith(status: OutboxStatus.inFlight);

      try {
        final success = await transmitRecord(_entries[index]);
        if (success) {
          _entries[index] = _entries[index].copyWith(
            status: OutboxStatus.synced,
            syncedAt: DateTime.now(),
          );
          _processedIdempotencyKeys.add(entry.idempotencyKey);
          syncedCount++;
        } else {
          _entries[index] = _entries[index].copyWith(
            status: OutboxStatus.failed,
            retryCount: _entries[index].retryCount + 1,
            lastError: 'Transmission rejected by server',
          );
        }
      } catch (e) {
        _entries[index] = _entries[index].copyWith(
          status: OutboxStatus.failed,
          retryCount: _entries[index].retryCount + 1,
          lastError: e.toString(),
        );
      }
    }

    return syncedCount;
  }
}
