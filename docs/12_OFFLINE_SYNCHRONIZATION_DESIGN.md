# TrueLap — Offline Synchronization & Conflict Resolution Design

TrueLap operates under the strict assumption that trackside cellular and internet connectivity will degrade, drop, or become completely unavailable during competition. This document formalizes the offline-first data model, the outbox replication pattern, and the conflict resolution engine.

---

## 1. Local Drift SQLite Schema

Every TrueLap mobile and tablet client runs a local embedded SQLite database via the `drift` package:

```dart
// Local Outbox Table
class OutboxRecords extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get idempotencyKey => text().unique()();
  TextColumn get entityType => text()(); // 'TIMING_OBSERVATION', 'START_EVENT', 'INFRACTION'
  TextColumn get action => text()();     // 'CREATE', 'UPDATE'
  TextColumn get payloadJson => text()();
  TextColumn get status => text().withDefault(const Constant('PENDING'))(); // 'PENDING', 'IN_FLIGHT', 'SYNCED', 'FAILED'
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get syncedAt => dateTime().nullable()();
}

// Local Cached Timing Observations Table
class LocalTimingRecords extends Table {
  TextColumn get id => text()();
  TextColumn get raceId => text()();
  TextColumn get heatId => text()();
  IntColumn get laneNumber => integer()();
  TextColumn get bibNumber => text()();
  IntColumn get elapsedMillis => integer()();
  RealColumn get uncertaintyMillis => real()();
  TextColumn get source => text()();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}
```

---

## 2. The Outbox Replication Flow

```mermaid
sequenceDiagram
    participant UI as Trackside UI (Starter / Judge)
    participant LocalDB as Drift SQLite (Outbox)
    participant SyncManager as Background Sync Manager
    participant Network as Connectivity Watcher
    participant Cloud as Firebase Cloud Functions

    UI->>LocalDB: 1. Record Action (e.g. Tap Finish Lane 3)
    Note over LocalDB: Writes to LocalTimingRecords<br/>AND appends OutboxRecord in single transaction
    UI-->>UI: Update local UI immediately (<5ms)
    
    loop Connectivity Polling / SSE
        Network->>SyncManager: 2. Network status changed (Online)
        SyncManager->>LocalDB: 3. Query pending outbox entries (status = 'PENDING')
        LocalDB-->>SyncManager: Returns batch of up to 50 records
        SyncManager->>Cloud: 4. POST syncOutboxBatch(records)
        alt Success (200 OK)
            Cloud-->>SyncManager: { succeededKeys: [idempotencyKey] }
            SyncManager->>LocalDB: Mark status = 'SYNCED', syncedAt = now()
        else Network Drops Mid-flight
            SyncManager->>LocalDB: Increment retryCount, exponential backoff
        end
    end
```

---

## 3. Conflict Resolution Strategies

| Entity Domain | Conflict Nature | Resolution Strategy |
|---|---|---|
| **Timing Observations** | Multiple timekeepers tap for the same lane | **Append-Only Multi-Observation:** Both observations are permanently recorded. The timing engine computes the confidence-weighted mean and flags any discrepancy $> 0.1\text{s}$ for photo-finish review. Original records are never deleted. |
| **Race Lifecycle State** | Starter triggers start locally while Controller pauses race online | **Monotonic Timestamp Precedence & Attempt Segregation:** If a valid start trigger was fired with physical strobe, the attempt is preserved and replayed upon sync. Controller intervention spawns a new attempt. |
| **Participant Status** | Check-in occurs on two separate gate tablets offline | **Idempotent CRDT Set Union:** `status = 'CHECKED_IN'` is idempotent. The earliest `checkedInAt` timestamp is preserved. |
| **Official Results** | Offline draft result vs Cloud published result | **Server-Authoritative Referee Signature:** Only results signed by the authorized referee with a valid cryptographic token are committed. Unsigned drafts yield to signed official results. |

---

## 4. Resumable Evidence Upload (Large High-Speed Video Files)

High-frame-rate finish videos (1080p @ 60/120 fps) can range from 80 MB to 400 MB per heat:
1. Video files are recorded directly to the device's persistent app documents directory.
2. An SHA-256 hash is computed immediately upon recording completion:
   $$\text{Hash} = \text{SHA-256}(\text{video\_bytes})$$
3. A lightweight metadata stub containing the hash, duration, and frame count is queued in the Outbox immediately.
4. The binary video payload is uploaded via **Firebase Storage Resumable Upload Task**:
   * Chunk size: 2 MB per chunk.
   * Pause/resume listeners persist session URI to local SQLite.
   * If Wi-Fi cuts out at 78%, upload resumes from byte $78\%$ when connection restores.
   * Hash is validated on the backend post-upload.
