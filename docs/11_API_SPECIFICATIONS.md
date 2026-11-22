# TrueLap — API & Cloud Functions Specifications

TrueLap uses Firebase Cloud Functions (Node.js/TypeScript) for authoritative state mutations, transactional integrity, and referee digital signing.

---

## 1. Cloud Function Callables & Schemas

### 1. `createRaceSession`
* **Caller Role:** `RACE_CONTROLLER` or `EVENT_ORGANIZER`
* **Request:**
  ```json
  {
    "eventId": "evt_abc123",
    "raceId": "race_100m_u16",
    "heatId": "heat_02"
  }
  ```
* **Response:**
  ```json
  {
    "sessionId": "sess_8912",
    "pinCode": "482910",
    "qrEnrollmentUrl": "truelap://enroll?sess=sess_8912&pin=482910",
    "expiresAt": 1740008400000
  }
  ```

---

### 2. `joinRaceSession`
* **Caller Role:** Any authenticated device
* **Request:**
  ```json
  {
    "pinCode": "482910",
    "deviceId": "dev_pixel8_001",
    "deviceRole": "STARTER",
    "deviceMeta": {
      "model": "Pixel 8 Pro",
      "os": "Android 14",
      "batteryLevel": 0.94,
      "storageAvailableMB": 48200
    }
  }
  ```
* **Response:**
  ```json
  {
    "sessionToken": "jwt_signed_device_session_token",
    "raceId": "race_100m_u16",
    "heatId": "heat_02",
    "activeLanes": [
      { "laneNumber": 1, "bibNumber": "101", "participantName": "Kabir Khan" },
      { "laneNumber": 2, "bibNumber": "102", "participantName": "Rohan Gupta" }
    ]
  }
  ```

---

### 3. `recordStartEvent`
* **Caller Role:** `STARTER`
* **Validation:** Caller must possess active `STARTER` device session token.
* **Request:**
  ```json
  {
    "sessionId": "sess_8912",
    "raceId": "race_100m_u16",
    "heatId": "heat_02",
    "attemptNumber": 1,
    "triggerType": "ESP32_GPIO",
    "t0MonotonicMicros": 1740002341908212,
    "t0WallClockISO": "2026-11-22T13:15:41.908Z",
    "uncertaintyMicros": 850
  }
  ```
* **Response:**
  ```json
  {
    "startEventId": "start_991823",
    "state": "STARTED",
    "acknowledgedAt": 1740002341915000
  }
  ```

---

### 4. `reportFalseStart`
* **Caller Role:** `STARTER`
* **Request:**
  ```json
  {
    "sessionId": "sess_8912",
    "heatId": "heat_02",
    "offendingLane": 2,
    "reason": "FLINCH_BEFORE_TONE",
    "deltaBeforeToneMillis": -45
  }
  ```
* **Response:**
  ```json
  {
    "state": "RESTART_PENDING",
    "nextAttemptNumber": 2,
    "warningLogged": true
  }
  ```

---

### 5. `signAndPublishOfficialResult`
* **Caller Role:** `REFEREE`
* **Validation:** Requires referee verification PIN / digital signature.
* **Request:**
  ```json
  {
    "raceId": "race_100m_u16",
    "heatId": "heat_02",
    "refereePin": "7721",
    "rankings": [
      { "rank": 1, "lane": 3, "bib": "104", "participantId": "p_104", "timeMillis": 11420 },
      { "rank": 2, "lane": 4, "bib": "108", "participantId": "p_108", "timeMillis": 11440 },
      { "rank": 3, "lane": 2, "bib": "102", "participantId": "p_102", "timeMillis": 11580 }
    ],
    "penaltiesApplied": []
  }
  ```
* **Response:**
  ```json
  {
    "resultId": "res_77182",
    "version": 1,
    "status": "PUBLISHED",
    "publishedAt": 1740002800000,
    "teamPointsAwarded": {
      "Green House": 10,
      "Blue House": 7,
      "Red House": 5
    }
  }
  ```

---

### 6. `syncOutboxBatch`
* **Caller Role:** Any authorized offline device
* **Request:**
  ```json
  {
    "deviceId": "dev_pixel8_001",
    "records": [
      {
        "idempotencyKey": "uuid_mutation_101",
        "entityType": "TIMING_OBSERVATION",
        "payload": { ... },
        "clientCreatedAt": 1740002345000
      }
    ]
  }
  ```
* **Response:**
  ```json
  {
    "processedCount": 1,
    "succeededKeys": ["uuid_mutation_101"],
    "rejectedKeys": []
  }
  ```
