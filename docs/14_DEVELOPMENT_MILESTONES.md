# TrueLap — Development Milestones & Phased Execution Plan

TrueLap is engineered in 6 systematic phases. Each phase builds upon verified foundations with strict acceptance criteria and zero placeholder shortcuts.

---

## Phase 1: Foundation, Architecture & Organization Management
* **Objective:** Establish the Flutter production project, Material 3 design system, authentication, multi-tenant organizations, events, role permissions, and Firestore security rules.
* **Key Deliverables:**
  * Clean Flutter production project setup with `in.mahato.truelap` identifier.
  * TrueLap Athletic Design System (themes, colors, typography, monospaced clock display).
  * Feature modules: `auth`, `organization`, `events`, `core/database`.
  * Local Drift SQLite foundation with Outbox pattern.
  * Firebase Security Rules (`firestore.rules`, `storage.rules`).
* **Verification & Acceptance:**
  * Project compiles on macOS, Android, iOS, and Web.
  * User can authenticate, create an organization, configure an event, and view event list.
  * Unit tests pass for database and core utilities.

---

## Phase 2: Enrollment, Sports Rules & Heat Fixture Engine
* **Objective:** Implement athlete rosters, bulk CSV parsing, QR code bib generation, sports rules engine, and automated serpentine heat/lane fixtures.
* **Key Deliverables:**
  * Feature modules: `participants`, `sports_rules`, `fixtures`.
  * CSV batch import parser with deduplication and age-category validation.
  * Printable/scannable QR bib code generator.
  * Serpentine heat generator algorithm with lane preference allocation (Lanes 3, 4, 5, 6 priority) and team separation.
* **Verification & Acceptance:**
  * Roster of 200 participants imported and split into balanced heats with zero duplicate lane assignments.
  * Comprehensive unit tests for heat generation and qualification logic pass with $100\%$ coverage.

---

## Phase 3: Multi-Device Race Operations & Timing Engine
* **Objective:** Enable multi-device pairing, microsecond clock synchronization, starter console, acoustic countdown beeper, and multi-channel timing engine.
* **Key Deliverables:**
  * Feature modules: `devices`, `starter`, `timing`.
  * Device Hub with 6-digit PIN and QR pairing.
  * Clock synchronization engine (PTP/Cristian's algorithm with outlier filtering and uncertainty bounds).
  * High-contrast Starter console with "Marks / Set / Gun" flow, audio buzzer, and false-start recall.
  * Multi-channel timing engine with manual tap, monotonic timestamping, and close-finish overlap detector.
* **Verification & Acceptance:**
  * 3 devices pair to the same race session. Clock offset calculated within $\pm 2\text{ms}$.
  * Start signal triggers running clock on all devices simultaneously.
  * Close finish within uncertainty threshold correctly escalates to review.

---

## Phase 4: Photo-Finish Evidence & Fair Adjudication
* **Objective:** High-speed video evidence capture, frame-by-frame photo-finish scrubber, hairline torso alignment marker, judge workspace, penalties, and referee sign-off.
* **Key Deliverables:**
  * Feature modules: `camera_evidence`, `photo_finish`, `judging`, `results`.
  * High-FPS camera service with exposure lock and frame indexing to $T_0$.
  * Interactive photo-finish analysis canvas with movable finish-line hairline marker and millisecond scrub controls.
  * Infraction logging (false starts, lane violations, baton exchange errors).
  * Referee digital approval workflow with cryptographic signing.
* **Verification & Acceptance:**
  * Frame-by-frame scrub allows pinpointing torso crossings within $8.3\text{ms}$ (120fps).
  * Referee approves results, updating status to `APPROVED` and immutably recording audit tokens.

---

## Phase 5: Live Scoreboard, TV Mode, Reports & Championships
* **Objective:** Android TV large-format scoreboard, public spectator live web view, automated TTS audio announcements, championship points engine, and PDF export (bibs, results, certificates).
* **Key Deliverables:**
  * Feature modules: `scoreboard`, `reports`.
  * Android TV 16:9 high-contrast landscape scoreboard with automatic transitions (Countdown $\rightarrow$ Running Clock $\rightarrow$ Podium).
  * Flutter Text-to-Speech (TTS) race announcements.
  * Championship standings and medal tally calculator (Gold/Silver/Bronze house points).
  * High-resolution printable PDF generator for participant certificates, bib numbers, and official result sheets.
* **Verification & Acceptance:**
  * Scoreboard reflects race state in real time without lag.
  * Complete PDF certificates generated with dynamic athlete names and official race times.

---

## Phase 6: Hardware Integration, ESP32 & System Hardening
* **Objective:** ESP32 hardware timing controller firmware and protocol, BLE gate adapters, RFID mat interface, and full offline-to-online reconciliation testing.
* **Key Deliverables:**
  * `core/hardware` BLE GATT service & ESP32 serial/UDP adapter.
  * Software Hardware Simulator for automated CI/CD race runs.
  * Stress and offline resilience testing (complete race executed while offline, outbox synced seamlessly on reconnect).
  * End-to-end acceptance scenarios (All 12 scenarios from specification).
