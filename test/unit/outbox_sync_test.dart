import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/database/outbox_sync_engine.dart';

void main() {
  group('OutboxSyncEngine Unit Tests', () {
    late OutboxSyncEngine syncEngine;

    setUp(() {
      syncEngine = OutboxSyncEngine();
    });

    test('Enqueues records and handles idempotency deduplication', () {
      final entry1 = syncEngine.enqueue(
        entityType: 'TIMING_OBSERVATION',
        action: 'CREATE',
        payload: {'lane': 3, 'time': 11420},
        explicitKey: 'unique_key_001',
      );

      expect(syncEngine.pendingEntries.length, equals(1));
      expect(entry1.idempotencyKey, equals('unique_key_001'));

      // Enqueue again with same key -> Must return existing without duplicate!
      final entry2 = syncEngine.enqueue(
        entityType: 'TIMING_OBSERVATION',
        action: 'CREATE',
        payload: {'lane': 3, 'time': 11420},
        explicitKey: 'unique_key_001',
      );

      expect(entry2.id, equals(entry1.id));
      expect(syncEngine.pendingEntries.length, equals(1));
    });

    test('Transitions from pending to synced upon successful transmission', () async {
      syncEngine.enqueue(
        entityType: 'START_EVENT',
        action: 'CREATE',
        payload: {'t0': 174000000},
      );

      expect(syncEngine.pendingEntries.length, equals(1));

      final syncedCount = await syncEngine.processBatch(
        transmitRecord: (entry) async => true, // Simulated network success
      );

      expect(syncedCount, equals(1));
      expect(syncEngine.pendingEntries.length, equals(0));
      expect(syncEngine.allEntries.first.status, equals(OutboxStatus.synced));
    });

    test('Increments retry count on network failure', () async {
      syncEngine.enqueue(
        entityType: 'JUDGE_INFRACTION',
        action: 'CREATE',
        payload: {'lane': 2, 'infraction': 'FALSE_START'},
      );

      final syncedCount = await syncEngine.processBatch(
        transmitRecord: (entry) async => false, // Simulated network failure
      );

      expect(syncedCount, equals(0));
      expect(syncEngine.allEntries.first.status, equals(OutboxStatus.failed));
      expect(syncEngine.allEntries.first.retryCount, equals(1));
    });
  });
}
