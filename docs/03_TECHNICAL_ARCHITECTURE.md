# TrueLap — Technical Architecture

This document defines the high-level system architecture, service topology, data flow planes, and component boundaries for TrueLap.

---

## 1. System Topology Overview

```mermaid
flowchart TD
    subgraph Trackside Hardware & Devices
        HW[ESP32 / BLE Start Trigger / IR Beam]
        SC[Starter Phone - Camera / Tone]
        FC[Finish-Line Camera Phone / Tablet]
        JC[Judge Tablet Console]
        TV[Android TV / Large Scoreboard Display]
    end

    subgraph Local Track Area Network [Offline Capable LAN / Wi-Fi / BLE]
        MDNS[mDNS Discovery & Local WebSocket Hub]
        DRIFT[(Drift SQLite Local DB & Outbox)]
    end

    subgraph Firebase Cloud Platform
        AUTH[Firebase Auth & App Check]
        RTDB[Firebase Realtime Database<br/>Ephemeral Live Race State & Presence]
        CF[Cloud Functions TypeScript<br/>Server Validation & Adjudication Engine]
        FS[(Cloud Firestore<br/>Transactional Master Store)]
        GCS[(Firebase Storage<br/>Evidence Videos, Photos & Reports)]
    end

    subgraph Web & Administrative Tier
        NEXT[Next.js + TypeScript Web Dashboard]
        SPECTATOR[Public Live Spectator Web Portal]
    end

    HW -->|BLE / Serial / GPIO| SC
    SC <-->|Local UDP / WS| MDNS
    FC <-->|Local UDP / WS| MDNS
    JC <-->|Local UDP / WS| MDNS
    TV <-->|Local UDP / WS| MDNS

    SC --> DRIFT
    FC --> DRIFT
    JC --> DRIFT

    DRIFT <-->|Sync Engine via HTTPS| CF
    MDNS <-->|Bridge Sync when Online| RTDB

    CF --> FS
    CF --> RTDB
    FC -->|Chunked Resumable Upload| GCS
    NEXT --> AUTH
    NEXT --> CF
    NEXT --> FS
    SPECTATOR --> RTDB
    SPECTATOR --> FS
```

---

## 2. Multi-Plane Architecture

TrueLap partitions operations into three distinct architectural planes to guarantee maximum reliability and microsecond timing accuracy:

### A. The Precision Signaling Plane (Local & P2P)
* **Purpose:** Hardware trigger polling, tone emission, photo-finish frame capture, monotonic clock delta measurement.
* **Technology:** Native Android/iOS High-Precision Monotonic Timer (`CLOCK_MONOTONIC_RAW`), Bluetooth Low Energy (BLE 5.0), local UDP multicast/WebSocket over local Wi-Fi router or Wi-Fi Direct.
* **Latency Profile:** Sub-millisecond to \(< 5\) ms. Never routes through the public internet for start or finish triggers.

### B. The Live Race State & Coordination Plane (Realtime Ephemeral)
* **Purpose:** Live countdown broadcast, runner bib positions on track, device battery/readiness heartbeats, and live scoreboard updates.
* **Technology:** Firebase Realtime Database (RTDB) when online, mirrored via local WebSocket server when offline.
* **Guarantees:** Eventual consistency with fast fan-out (\(< 100\) ms). Does not hold authoritative financial or historical records.

### C. The Authoritative Persistence & Audit Plane (Transactional)
* **Purpose:** User identities, organization management, event configurations, immutable raw timing observations, encrypted evidence blobs, referee signatures, official results.
* **Technology:** Cloud Firestore with strict Security Rules, Firebase Storage with signed URLs, and Cloud Functions (Node.js/TypeScript) executing ACID transactions.
* **Guarantees:** Strict serializability, append-only logs, zero client-trusted result mutations.

---

## 3. Flutter Application Modular Layering

TrueLap adopts a **Feature-First Layered Architecture**:

```
lib/
├── app/                  # Application bootstrap, routing, theme, environment
│   ├── app.dart
│   ├── router/           # GoRouter route declarations & guards
│   └── theme/            # Material 3 athletic design system
├── core/                 # Shared foundational utilities
│   ├── constants/
│   ├── database/         # Drift SQLite tables, DAOs, migrations
│   ├── errors/           # Failure models & exception handling
│   ├── network/          # HTTP client, connectivity monitor, sync engine
│   ├── security/         # Cryptographic hashing (SHA-256), HMAC validation
│   ├── synchronization/  # Monotonic clock offset & uncertainty calculator
│   └── utils/            # Formatters, math helpers, logger
└── features/             # Independent domain modules
    ├── auth/             # Login, multi-tenant org selector, profiles
    ├── organizations/    # Organization directory, staff & branding
    ├── events/           # Event creation, categories, templates
    ├── participants/     # Enrollment, CSV import, bib allocator, QR check-in
    ├── sports_config/    # Sport definitions, rules engine, metric settings
    ├── fixtures_heats/   # Heat generation, serpentine seeding, lane assignments
    ├── devices/          # QR pairing, heartbeat, battery/camera readiness
    ├── starter/          # Start gun console, visual/audio tones, false-start recall
    ├── timing/           # Multi-method timer, IR gate listener, time records
    ├── camera_finish/    # Native camera capture, high-fps buffer, evidence pack
    ├── photo_finish/     # Video scrubber, hairline torso marker, frame analysis
    ├── judging/          # Judge workspace, penalty flags, dispute escalation
    ├── results/          # Winner declaration engine, tie-breakers, medal tally
    ├── scoreboard/       # Android TV mode, spectator live screen, audio TTS
    └── reports/          # PDF generator (bibs, results, certificates)
```

---

## 4. Key Architectural Patterns
1. **Repository Pattern with Outbox:** All UI reads come from local Drift tables. All mutations write to local Drift tables and append an `OutboxEntry`. The background Sync Engine watches network availability and streams outbox batches to Cloud Functions.
2. **State Management via Riverpod 2.x:** High performance, testable, compile-safe dependency injection and reactive state with `AsyncNotifier` and code generation.
3. **Decoupled Hardware Adapters:** Hardware access is coded against abstract interfaces:
   * `StartTriggerSource`: Mobile button, BLE button, ESP32 GPIO, Audio threshold.
   * `FinishDetector`: High-speed camera, IR beam interrupt, RFID antenna reader.
   * `DisplayOutput`: On-screen UI, WebSocket scoreboard, external LED matrix (via serial/TCP).
