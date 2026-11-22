# TrueLap — Detailed Use-Case Catalogue

This catalogue defines end-to-end user journeys, system behaviors, pre-conditions, triggers, post-conditions, and exception handling for all core roles in TrueLap.

---

## UC-01: Multi-Role Organization Setup & Event Creation
* **Primary Actor:** Organization Administrator / Event Organizer.
* **Pre-conditions:** User is authenticated via Firebase Auth with verified credentials.
* **Trigger:** Admin initiates "Create New Event" from the Organization Dashboard.
* **Main Success Scenario:**
  1. Admin selects organization profile (e.g., "St. Jude Academy") or creates a new one.
  2. Selects an Event Template (e.g., "Annual Inter-School Athletics Meet").
  3. Fills in event parameters: Venue, Date, Timezone, Registration window, Visibility (Public/Unlisted/Private).
  4. Configures categories (U-12 Boys, U-14 Girls, Open Men, etc.) and sports (100m sprint, 4x100m relay, sack race).
  5. Sets scoring system (1st: 10 pts, 2nd: 7 pts, 3rd: 5 pts, 4th: 3 pts, 5th: 1 pt).
  6. Submits event. Firestore creates `/events/{eventId}` with `status = 'DRAFT'`.
* **Exceptions:**
  * Network unavailable: Event saved locally in Drift DB with pending sync state.
  * Incomplete mandatory fields: Form validation displays inline contextual errors.

---

## UC-02: Bulk Participant Enrollment & QR Check-In
* **Primary Actor:** Registration Manager / Parent / Athlete.
* **Pre-conditions:** Event status is `'REGISTRATION_OPEN'`.
* **Main Success Scenario:**
  1. Registration Manager uploads CSV roster with columns: `Name, DOB, Gender, Team/House, Contact, EmergencyContact, Category, Events`.
  2. System parses file, validates age against category cutoff rules, flags duplicates by normalized `(Name + DOB + Team)`.
  3. System assigns unique sequential Bib numbers (e.g., `101`, `102`) and generates QR codes containing signed cryptographic registration tokens.
  4. On race day, Registration Manager scans athlete bib with device camera.
  5. App transitions participant status from `REGISTERED` to `CHECKED_IN` and syncs real-time counter to event dashboard.

---

## UC-03: Automated Heat & Lane Allocation (Seeding & Qualifications)
* **Primary Actor:** Race Controller.
* **Pre-conditions:** Check-in closed or ongoing; participants assigned to specific race category.
* **Main Success Scenario:**
  1. Race Controller selects Race (e.g., "Boys U-16 100m Preliminary").
  2. Chooses track parameters (e.g., 8 lanes available, Lanes 3-6 preferred for top seeds).
  3. Selects allocation mode:
     * **Serpentine Seeding:** Ranked by preliminary seed times into zigzag heats.
     * **Random Draw with Team Separation:** Ensures athletes from the same school/house do not share the same heat where possible.
  4. System generates Heats and assigns lanes, producing reproducible deterministic fixture configuration.
  5. Controller reviews and adjusts lanes if required, signing off with digital confirmation.
  6. Fixture status transitions to `SCHEDULED`.

---

## UC-04: Multi-Device Race Session Enrollment & Clock Sync
* **Primary Actor:** Race Controller, Starter, Camera Operator, Finish Judges.
* **Pre-conditions:** Race is in `SCHEDULED` status.
* **Main Success Scenario:**
  1. Race Controller opens "Device Hub" on tablet, generating a short session PIN and dynamic QR code.
  2. Starter scans QR code on phone \(\rightarrow\) Enrolled as `STARTER_DEVICE`.
  3. Camera Operator scans QR code on high-fps camera device \(\rightarrow\) Enrolled as `FINISH_CAMERA`.
  4. Finish Judge tablet scans QR code \(\rightarrow\) Enrolled as `JUDGE_CONSOLE`.
  5. Device clock synchronization daemon runs:
     * Calculates round-trip time (RTT) and one-way delay.
     * Computes monotonic offset relative to Controller reference clock.
     * Estimates clock uncertainty (\(\pm \epsilon\) ms).
  6. Device Hub shows live readiness green checkmarks: Clock Sync (\(\pm 1.2\) ms), Battery (92%), Camera Ready (60fps locked), Storage (42 GB free).

---

## UC-05: Race Start Signaling & False Start Abort
* **Primary Actor:** Starter.
* **Pre-conditions:** All mandatory devices are in `READY` status in Device Hub.
* **Main Success Scenario:**
  1. Starter verifies all athletes are in assigned lanes.
  2. Starter taps "ON YOUR MARKS" \(\rightarrow\) System plays audio cue / displays visual indicator.
  3. Starter taps "SET" \(\rightarrow\) Audio tone changes; hardware strobe arms.
  4. Random hold interval (1.5s - 2.5s) elapses to prevent anticipatory jump.
  5. Starter triggers "START" or hardware trigger fires.
  6. Controller records high-precision monotonic start timestamp \(T_0\).
  7. Start signal broadcasts via local UDP/WebSocket and Realtime Database.
  8. Connected cameras and timers start recording elapsed time from \(T_0\).
* **Alternative Flow (False Start):**
  * Starter or sensor detects movement prior to tone \(\rightarrow\) Starter hits "RECALL / FALSE START".
  * Dual horn sounds immediately; race transitions to `RESTART_PENDING`.
  * Offending athlete lane recorded; starter issues warning or disqualification per rules.

---

## UC-06: Multi-Method Finish Timing & Close-Finish Escalation
* **Primary Actor:** Timekeepers, Infrared Sensor, Camera.
* **Pre-conditions:** Race is `IN_PROGRESS`.
* **Main Success Scenario:**
  1. Timekeepers on finish line tap lane buttons as runners cross.
  2. Hardware infrared beam / ESP32 gate sends finish break timestamp.
  3. Finish line camera captures continuous video feed at 60/120 fps with frame-level timestamps.
  4. Timing engine correlates timestamps for each lane:
     * If \(\Delta t_{1st, 2nd} > 3 \times (\text{uncertainty})\), preliminary order is clear.
     * If \(\Delta t \le 3 \times (\text{uncertainty})\) (e.g., within 0.04s on manual tap), system flags **CLOSE FINISH — MANDATORY PHOTO-FINISH REVIEW**.
  5. Race transitions to `EVIDENCE_REVIEW`.

---

## UC-07: Photo-Finish Review & Torso Alignment
* **Primary Actor:** Finish Judge.
* **Pre-conditions:** High-speed video clip ingested and indexed to race start \(T_0\).
* **Main Success Scenario:**
  1. Judge opens Photo-Finish Workspace on tablet.
  2. The video auto-seeks to calculated finish window \([T_0 + t_{\text{est}} - 2s, T_0 + t_{\text{est}} + 5s]\).
  3. Judge drags interactive vertical hairline to align with the leading edge of the finish line.
  4. Judge steps frame-by-frame (e.g., 16.6ms at 60fps or 8.3ms at 120fps).
  5. In accordance with Athletics rules (WA Rule 164.2), judge marks the exact frame where the athlete's torso (excluding head, neck, arms, legs, hands, feet) reaches the vertical plane of the finish line edge.
  6. Judge assigns bib to the finish order and confirms timestamps.
  7. Judge submits recommendation to Referee.

---

## UC-08: Adjudication, Penalties & Referee Sign-Off
* **Primary Actor:** Referee.
* **Pre-conditions:** Judge recommendations submitted; race in `JUDGING`.
* **Main Success Scenario:**
  1. Referee inspects judge finish order, lap split records, and any logged infractions (e.g., Lane 4 step-out violation).
  2. If infraction confirmed, Referee applies `DSQ - Rule 163.3a (Lane Infringement)`.
  3. System recalculates rankings, moving subsequent runners up.
  4. Referee enters cryptographic digital signature / PIN to sign off official result.
  5. Race status transitions to `APPROVED` then `PUBLISHED`.
  6. Live scoreboards and spectator web views update instantly.

---

## UC-09: Live Scoreboard Streaming & Android TV Display
* **Primary Actor:** Spectator / Display Operator.
* **Pre-conditions:** Scoreboard device connected in display mode.
* **Main Success Scenario:**
  1. Android TV / Projector browser connects to `/live/{eventId}` or launches TrueLap TV mode.
  2. Display switches automatically based on race state:
     * **Idle/Upcoming:** Shows event banner, schedule, team points table.
     * **Countdown/Ready:** Shows current heat, lane list, athlete photos, bib numbers.
     * **In Progress:** Shows running clock synchronized to \(T_0\).
     * **Finished:** Shows provisional finishing order.
     * **Published:** Shows official winner podium animation with medal badges and times.
  3. System uses Flutter TTS or audio announcements to declare: "First place, Lane 3, Aryan Sharma, Green House, 11.42 seconds."

---

## UC-10: Offline Race Execution & Outbox Sync
* **Primary Actor:** Starter, Timekeeper, Judge.
* **Pre-conditions:** Venue internet connectivity drops completely.
* **Main Success Scenario:**
  1. TrueLap switches to Local Mode without interrupting UI.
  2. Starter conducts countdown and start using local monotonic clock.
  3. Finish line judge captures video and logs timestamps into local SQLite database (`drift`).
  4. Local mutations are queued in an append-only `OutboxRecord` table with idempotency keys.
  5. When internet returns, Sync Manager uploads records in transactional batches.
  6. Server Cloud Functions validate idempotency keys, ingest timestamps, and update Firestore without conflicts.
