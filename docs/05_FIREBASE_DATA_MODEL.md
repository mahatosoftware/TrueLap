# TrueLap — Firebase & Firestore Data Model

This document specifies the Firestore database schemas, subcollections, references, composite indexes, and Realtime Database structure.

---

## 1. Cloud Firestore Master Collections Schema

### `organizations/{orgId}`
* `orgId: string` (UUID)
* `name: string`
* `type: string` ('SCHOOL' | 'COLLEGE' | 'CLUB' | 'COMPANY' | 'COMMUNITY' | 'FEDERATION')
* `logoUrl: string?`
* `address: map { street, city, state, country, postalCode }`
* `createdAt: timestamp`
* `updatedAt: timestamp`
* `subscriptionTier: string` ('FREE' | 'PRO' | 'CHAMPIONSHIP')

### `organization_members/{membershipId}`
* Composite key: `${orgId}_${userId}`
* `orgId: string`
* `userId: string`
* `role: string` ('ORG_ADMIN' | 'ORGANIZER' | 'OFFICIAL' | 'STAFF')
* `assignedAt: timestamp`

### `events/{eventId}`
* `eventId: string` (UUID)
* `orgId: string` (Reference)
* `name: string` (e.g. "Annual Inter-House Sports Day 2026")
* `description: string`
* `venue: map { name, trackType: 'SYNTHETIC'|'CINDER'|'GRASS'|'ROAD', laneCount: 8 }`
* `startDate: timestamp`
* `endDate: timestamp`
* `timezone: string` (e.g. "Asia/Kolkata")
* `status: string` ('DRAFT'|'PUBLISHED'|'REGISTRATION_OPEN'|'REGISTRATION_CLOSED'|'IN_PROGRESS'|'COMPLETED'|'CANCELLED')
* `scoringModel: map { first: 10, second: 7, third: 5, fourth: 3, fifth: 1, participation: 0 }`
* `createdAt: timestamp`
* `createdBy: string` (userId)

### `event_members/{eventMemberId}`
* Composite key: `${eventId}_${userId}`
* `eventId: string`
* `userId: string`
* `role: string` ('EVENT_ORGANIZER'|'RACE_CONTROLLER'|'STARTER'|'TIMEKEEPER'|'CAMERA_OPERATOR'|'FINISH_JUDGE'|'REFEREE'|'ANNOUNCER')
* `assignedAt: timestamp`

### `participants/{participantId}`
* `participantId: string` (UUID)
* `eventId: string` (Reference)
* `orgId: string`
* `name: string`
* `gender: string` ('M' | 'F' | 'OTHER')
* `dob: string` (YYYY-MM-DD)
* `teamId: string?` (Reference)
* `bibNumber: string` (e.g., "104")
* `qrCodePayload: string` (Signed hash)
* `status: string` ('REGISTERED' | 'CHECKED_IN' | 'DNS' | 'WITHDRAWN')
* `guardianConsent: map { name, phone, consentSignedAt: timestamp }?`
* `checkedInAt: timestamp?`

### `teams/{teamId}`
* `teamId: string`
* `eventId: string`
* `name: string` (e.g. "Emerald Dragons" / "Green House")
* `colorHex: string` (e.g. "#10B981")
* `totalPoints: number`
* `goldCount: number`, `silverCount: number`, `bronzeCount: number`

### `races/{raceId}`
* `raceId: string`
* `eventId: string`
* `sportType: string` ('ATHLETICS' | 'FUN_RACE' | 'SWIMMING' | 'SKATING' | 'CYCLING')
* `category: string` (e.g. "Boys U-16")
* `discipline: string` (e.g. "100m", "4x100m Relay", "Sack Race")
* `distanceMeters: number`
* `phase: string` ('PRELIMINARY' | 'HEAT' | 'SEMIFINAL' | 'FINAL')
* `timingMethod: string` ('MANUAL_STOPWATCH' | 'MOBILE_PHOTO_FINISH' | 'IR_GATE' | 'CHIP_RFID' | 'CERTIFIED_HARDWARE')
* `lifecycleState: string` (See State Machine: DRAFT ... PUBLISHED)
* `activeHeatId: string?`
* `currentAttemptNumber: number` (Increments on false-start restart)

### `heats/{heatId}`
* `heatId: string`
* `raceId: string`
* `heatNumber: number` (1, 2, 3...)
* `scheduledStartTime: timestamp?`
* `status: string` ('SCHEDULED' | 'READY' | 'STARTED' | 'FINISHED' | 'OFFICIAL')
* `qualificationCriteria: map { topPositionsToAdvance: 2, fastestTimesToAdvance: 2 }`

### `lanes/{laneId}`
* Composite key: `${heatId}_lane${laneNumber}`
* `heatId: string`
* `laneNumber: number` (1 to 8)
* `participantId: string`
* `bibNumber: string`
* `teamId: string?`
* `status: string` ('ALLOCATED' | 'READY' | 'DNS' | 'DNF' | 'DSQ' | 'FINISHED')
* `finishPosition: number?`
* `officialTimeMillis: number?`

### `race_sessions/{sessionId}`
* `sessionId: string`
* `raceId: string`
* `heatId: string`
* `pinCode: string` (6-digit pairing code)
* `qrEnrollmentUrl: string`
* `status: string` ('OPEN' | 'LOCKED' | 'TERMINATED')
* `createdAt: timestamp`

### `devices/{deviceId}` & `device_sessions/{deviceSessionId}`
* `deviceId: string` (Hardware UUID)
* `role: string` ('STARTER' | 'FINISH_CAMERA' | 'TIMEKEEPER_1' | 'JUDGE_1' | 'SCOREBOARD')
* `sessionId: string`
* `batteryLevel: number` (0.0 - 1.0)
* `isStorageAdequate: boolean`
* `clockOffsetMicros: number`
* `syncUncertaintyMillis: number`
* `lastHeartbeat: timestamp`
* `readinessStatus: string` ('UNREADY' | 'SYNCING' | 'READY' | 'DISCONNECTED')

### `start_events/{startEventId}`
* `startEventId: string`
* `raceId: string`
* `heatId: string`
* `attemptNumber: number`
* `starterUserId: string`
* `starterDeviceId: string`
* `triggerType: string` ('MANUAL_SCREEN_TAP' | 'BLE_GUN' | 'ESP32_GPIO' | 'AUDIO_TONE')
* `t0MonotonicMicros: number`
* `t0WallClock: timestamp`
* `uncertaintyMicros: number`
* `isFalseStart: boolean`
* `recalledAt: timestamp?`

### `timing_observations/{observationId}`
* `observationId: string`
* `raceId: string`
* `heatId: string`
* `laneNumber: number`
* `participantId: string`
* `deviceId: string`
* `timingSource: string` ('JUDGE_TAP' | 'IR_SENSOR' | 'PHOTO_FINISH_FRAME' | 'RFID_TAG')
* `rawTimestampMicros: number`
* `normalizedElapsedMillis: number`
* `uncertaintyMillis: number`
* `sourceConfidence: number` (0.0 - 1.0)
* `isAppendOnlyOriginal: boolean` (Always true)
* `supersededBy: string?`

### `evidence_files/{evidenceId}`
* `evidenceId: string`
* `raceId: string`
* `heatId: string`
* `deviceCaptureId: string`
* `fileType: string` ('VIDEO_MP4' | 'PHOTO_FRAME_PNG')
* `storagePath: string`
* `sha256Hash: string`
* `fps: number` (e.g. 60, 120, 240)
* `t0SyncFrameIndex: number`
* `recordedAt: timestamp`

### `photo_finish_reviews/{reviewId}`
* `reviewId: string`
* `raceId: string`
* `heatId: string`
* `evidenceId: string`
* `judgeUserId: string`
* `torsoCrossings: array of maps { laneNumber, bibNumber, frameIndex, elapsedMillis, confidence }`
* `lineCalibrationX: number` (Finish line pixel coord)
* `submittedAt: timestamp`

### `official_results/{resultId}`
* `resultId: string`
* `raceId: string`
* `heatId: string`
* `version: number` (Increments on amendments)
* `rankings: array of maps { rank, lane, participantId, bib, team, timeMillis, timeFormatted, status, pointsAwarded }`
* `refereeUserId: string`
* `refereeSignature: string` (Cryptographic verification token)
* `signedAt: timestamp`
* `status: string` ('PROVISIONAL' | 'APPROVED' | 'PUBLISHED' | 'AMENDED')
* `amendmentReason: string?`

### `penalties/{penaltyId}`
* `penaltyId: string`
* `raceId: string`
* `participantId: string`
* `infractionRule: string` (e.g., 'WA_163_3A_LANE_INFRINGEMENT')
* `penaltyType: string` ('WARNING' | 'TIME_PENALTY' | 'DSQ')
* `appliedByUserId: string`
* `reason: string`
* `timestamp: timestamp`

### `audit_logs/{logId}`
* `logId: string`
* `eventId: string`
* `actorUserId: string`
* `action: string` (e.g. 'START_SIGNAL_DISPATCHED', 'RESULT_APPROVED')
* `previousState: map?`
* `newState: map?`
* `ipAddress: string?`
* `timestamp: timestamp`

---

## 2. Firebase Realtime Database (RTDB) Live Topology

```json
{
  "live_races": {
    "<raceId>": {
      "state": "COUNTDOWN",
      "heatId": "heat_01",
      "t0_monotonic": 1740001234500,
      "t0_wall_clock": 1740001234500,
      "elapsed_display_ms": 11420,
      "is_running": true,
      "recall_signaled": false
    }
  },
  "device_presence": {
    "<sessionId>": {
      "<deviceId>": {
        "role": "STARTER",
        "ready": true,
        "battery": 94,
        "offset_ms": -1.2,
        "last_ping": 1740001239000
      }
    }
  },
  "live_scoreboard": {
    "<eventId>": {
      "activeRaceId": "<raceId>",
      "leadRunner": "Aryan Sharma - Green House",
      "provisionalOrder": [
        {"lane": 3, "bib": "104", "time": "11.42s"},
        {"lane": 4, "bib": "108", "time": "11.45s"}
      ]
    }
  }
}
```

---

## 3. Firestore Composite Index Requirements

1. `races`: `(eventId ASC, status ASC, scheduledStartTime ASC)`
2. `lanes`: `(heatId ASC, laneNumber ASC)`
3. `timing_observations`: `(heatId ASC, laneNumber ASC, rawTimestampMicros ASC)`
4. `participants`: `(eventId ASC, status ASC, bibNumber ASC)`
5. `audit_logs`: `(eventId ASC, timestamp DESC)`
6. `penalties`: `(raceId ASC, timestamp DESC)`
