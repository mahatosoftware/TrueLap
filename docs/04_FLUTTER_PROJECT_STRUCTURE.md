# TrueLap — Flutter Project Structure & Dependencies

**Android Package Name:** `in.mahato.truelap`  
**iOS Bundle Identifier:** `in.mahato.truelap`  
**Flutter SDK:** `>=3.24.0 <4.0.0` (Stable channel)  
**Dart SDK:** `>=3.5.0 <4.0.0`  

---

## 1. Directory Tree & Conventions

```
truelap_mobile/
├── android/
│   ├── app/
│   │   ├── build.gradle.kts       # namespace = "in.mahato.truelap"
│   │   └── src/main/AndroidManifest.xml (Camera, BLE, High-Refresh Rate, TV banner)
├── ios/
│   ├── Runner/
│   │   └── Info.plist             # Camera, BLE, Photo library permissions
├── web/
│   └── index.html
├── assets/
│   ├── icons/                     # SVG icons & branding
│   ├── sounds/                    # Start buzzer, recall horn, countdown beeps
│   ├── fonts/                     # Monospaced athletic typography & display fonts
│   └── images/                    # TrueLap track logos, medal badges
├── lib/
│   ├── main.dart                  # Flutter entrypoint, error zones, DI init
│   ├── app/
│   │   ├── app.dart               # MaterialApp.router with TrueLap Theme
│   │   ├── config/
│   │   │   ├── app_config.dart    # Environment variables (DEV, STAGING, PROD)
│   │   │   └── constants.dart     # App keys, timing thresholds, defaults
│   │   ├── router/
│   │   │   ├── app_router.dart    # GoRouter hierarchy & redirects
│   │   │   └── route_paths.dart   # Strongly-typed path definitions
│   │   └── theme/
│   │       ├── app_colors.dart    # Deep Navy, Electric Blue, Emerald Green, High-Vis Amber
│   │       ├── app_typography.dart
│   │       └── app_theme.dart     # Material 3 Light, Dark & TV High-Contrast themes
│   ├── core/
│   │   ├── database/
│   │   │   ├── app_database.dart  # Drift SQLite database definition
│   │   │   ├── tables/            # Outbox, Cache, Timing, Offline records
│   │   │   └── daos/              # Data Access Objects
│   │   ├── hardware/
│   │   │   ├── ble_adapter.dart   # BLE 5.0 timing gate & trigger connector
│   │   │   ├── audio_controller.dart # Low-latency synthesized sound generator
│   │   │   └── camera_service.dart# High-FPS frame capture & exposure lock
│   │   ├── sync/
│   │   │   ├── clock_synchronizer.dart # NTP/PTP offset & drift estimator
│   │   │   └── outbox_sync_engine.dart # Offline sync queue with backoff
│   │   └── utils/
│   │       ├── formatting.dart    # Millisecond/Microsecond time formatters (00:11.428)
│   │       └── logger.dart
│   └── features/
│       ├── auth/                  # Login, Sign up, Session, Multi-Org Switcher
│       ├── organization/          # Org profile, staff members, role assign
│       ├── events/                # Event creation, category configuration, dates
│       ├── participants/          # Roster, CSV import, bib number generator, QR
│       ├── sports_rules/          # Athletics, Fun races, Swimming rules engine
│       ├── fixtures/              # Heats generator, lane seeding algorithms
│       ├── devices/               # Device Hub, QR pairing, readiness checker
│       ├── starter/               # Start screen, acoustic tones, false start abort
│       ├── timing/                # Stopwatches, multi-channel inputs, split times
│       ├── camera_evidence/       # Finish line camera view, recording trigger
│       ├── photo_finish/          # Scrubbing tool, hairline marker, bib tagger
│       ├── judging/               # Judge console, infraction flags, dispute log
│       ├── results/               # Ranking engine, tie-break solver, winner medals
│       ├── scoreboard/            # TV mode, spectator live screen, TTS speaker
│       └── reports/               # Printable PDF certificates & result sheets
└── test/
    ├── unit/
    │   ├── clock_sync_test.dart
    │   ├── heat_generation_test.dart
    │   ├── lane_seeding_test.dart
    │   ├── timing_engine_test.dart
    │   ├── tie_breaking_test.dart
    │   └── outbox_sync_test.dart
    └── widget/
        ├── starter_screen_test.dart
        ├── photo_finish_scrubber_test.dart
        └── scoreboard_tv_test.dart
```

---

## 2. Production Dependencies (`pubspec.yaml`)

* **State Management & Routing:**
  * `flutter_riverpod: ^2.5.1`
  * `riverpod_annotation: ^2.3.5`
  * `go_router: ^14.2.0`
* **Local Persistence & Offline Sync:**
  * `drift: ^2.18.0`
  * `sqlite3_flutter_libs: ^0.5.24`
  * `path_provider: ^2.1.3`
  * `path: ^1.9.0`
* **Firebase Ecosystem:**
  * `firebase_core: ^3.3.0`
  * `firebase_auth: ^5.1.4`
  * `cloud_firestore: ^5.2.1`
  * `firebase_database: ^11.0.3`
  * `firebase_storage: ^12.1.3`
  * `firebase_crashlytics: ^4.0.4`
  * `firebase_analytics: ^11.2.2`
  * `firebase_app_check: ^0.3.0`
* **Camera, Media & QR:**
  * `camera: ^0.11.0+1`
  * `mobile_scanner: ^5.1.1`
  * `qr_flutter: ^4.1.0`
  * `audioplayers: ^6.0.0`
  * `flutter_tts: ^4.0.2`
  * `pdf: ^3.10.8`
  * `printing: ^5.12.0`
* **Hardware & Connectivity:**
  * `flutter_blue_plus: ^1.31.14` (BLE hardware start/gate adapters)
  * `connectivity_plus: ^6.0.3`
  * `device_info_plus: ^10.1.0`
  * `battery_plus: ^6.0.1`
* **Utilities & UI Polish:**
  * `uuid: ^4.4.0`
  * `crypto: ^3.0.3`
  * `intl: ^0.19.0`
  * `flutter_animate: ^4.5.0`
  * `google_fonts: ^6.2.1`
  * `csv: ^6.0.0`
