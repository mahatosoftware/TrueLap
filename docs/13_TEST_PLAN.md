# TrueLap — Comprehensive Test Plan

This test plan defines the testing matrix, test fixtures, coverage goals, and automated verification suites for TrueLap.

---

## 1. Testing Scope & Coverage Targets

* **Overall Code Coverage Target:** $\ge 85\%$ for core and domain modules.
* **Critical Paths Target:** $100\%$ line coverage for:
  * Clock synchronization and uncertainty estimation (`ClockSynchronizer`).
  * Heat fixture generator and serpentine lane allocator (`HeatGenerator`).
  * Timing engine, interval overlap, and close-finish detector (`TimingEngine`).
  * Race lifecycle finite state machine (`RaceLifecycleFSM`).
  * Drift SQLite outbox serialization and sync (`OutboxSyncEngine`).

---

## 2. Test Suites Matrix

### A. Unit Test Suite (`test/unit/`)
1. **`clock_sync_test.dart`:**
   * Test symmetric RTT calculations.
   * Test asymmetric delay with positive/negative offset.
   * Test outlier rejection (verify samples $> 1.5 \times \text{median}$ are pruned).
   * Test drift compensation over time intervals.
2. **`heat_generation_test.dart`:**
   * Test 8-lane serpentine seeding with 24 competitors (3 heats).
   * Test team separation invariant (no 2 runners from the same house in the same heat if heats $\ge \text{team count}$).
   * Test lane assignment priority (seeds 1-4 placed in lanes 3, 4, 5, 6; seeds 5-6 in lanes 2, 7; seeds 7-8 in lanes 1, 8).
3. **`timing_engine_test.dart`:**
   * Test elapsed time calculation: $t_{\text{elapsed}} = T_{\text{finish}} - T_0$.
   * Test precision formatting (`00:11.428`).
   * Test close-finish overlap detection:
     * Runner A: $11.42\text{s} \pm 0.03\text{s}$ vs Runner B: $11.44\text{s} \pm 0.03\text{s} \implies$ Overlap Detected $\rightarrow$ Flagged.
     * Runner A: $11.42\text{s} \pm 0.01\text{s}$ vs Runner B: $11.48\text{s} \pm 0.01\text{s} \implies$ No Overlap $\rightarrow$ Clean rank.
4. **`race_fsm_test.dart`:**
   * Test valid sequential transitions (`DRAFT` $\rightarrow$ `SCHEDULED` $\rightarrow \dots \rightarrow$ `PUBLISHED`).
   * Test invalid transition rejections (e.g., cannot jump from `READY` to `FINISHED` without `STARTED`).
   * Test false start abort and attempt incrementation.
5. **`outbox_sync_test.dart`:**
   * Test idempotency key deduplication.
   * Test transactional commit to local DB.
   * Test backoff retry on simulated network failures.

---

### B. Widget Test Suite (`test/widget/`)
1. **`starter_screen_test.dart`:**
   * Verify "ON YOUR MARKS" audio/visual cue displays.
   * Verify "SET" triggers strobe arming.
   * Verify "START" button locks $T_0$ and starts live timer.
   * Verify "FALSE START" button immediately activates recall alarm and disables finish sensors.
2. **`photo_finish_scrubber_test.dart`:**
   * Verify dragging the vertical hairline marker updates pixel coordinate and torso crossing frame index.
   * Verify step forward (+1f) and step backward (-1f) navigation buttons.
   * Verify zoom and crop controls.
3. **`scoreboard_tv_test.dart`:**
   * Verify high-contrast landscape layout renders correctly on 1080p and 4K screen sizes.
   * Verify top 3 podium cards render Gold, Silver, and Bronze badges.
   * Verify live running clock updates smoothly without widget rebuild jank.

---

### C. Hardware Simulator & Integration Suite
* **`race_simulation_test.dart`:** Runs an automated end-to-end race simulation with 8 simulated runners, simulated sensor noise, one false start, one close finish, photo-finish resolution, and referee sign-off.
