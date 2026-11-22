# TrueLap — Race Lifecycle State Machine

This document defines the deterministic finite state machine (FSM) governing every race and heat within TrueLap. Every state transition is rigorously validated on both client and backend, logged to `audit_logs`, and accompanied by cryptographic audit tokens.

---

## 1. Lifecycle State Machine Diagram

```mermaid
stateDiagram-v2
    [*] --> DRAFT
    DRAFT --> SCHEDULED: Fixture generated & lanes assigned
    SCHEDULED --> DEVICE_CHECK: Session opened, devices enrolled
    DEVICE_CHECK --> READY: All devices pass battery/sync/camera checks
    DEVICE_CHECK --> SCHEDULED: Devices unlinked / aborted
    READY --> COUNTDOWN: Starter issues "Marks / Set" sequence
    READY --> DEVICE_CHECK: Device disconnects or clock desyncs
    COUNTDOWN --> STARTED: Start trigger / gun fires (T0 locked)
    COUNTDOWN --> RESTART_PENDING: False start / premature movement
    STARTED --> IN_PROGRESS: Runners on track, running clock active
    IN_PROGRESS --> FINISHED: All lanes cross finish or timeout reached
    IN_PROGRESS --> ABORTED: Track obstruction / emergency recall
    FINISHED --> EVIDENCE_REVIEW: High-fps video ingested & close finish flagged
    FINISHED --> PROVISIONAL_RESULTS: Timing clear without photo finish
    EVIDENCE_REVIEW --> PROVISIONAL_RESULTS: Torso crossings annotated & times aligned
    PROVISIONAL_RESULTS --> JUDGING: Infractions submitted / penalties reviewed
    JUDGING --> APPROVED: Referee verifies results & attaches digital signature
    JUDGING --> UNDER_DISPUTE: Formal protest lodged with deposit
    UNDER_DISPUTE --> JUDGING: Protest reviewed and resolved
    APPROVED --> PUBLISHED: Results released to live scoreboard & web
    PUBLISHED --> AMENDED: Post-race correction approved by Jury of Appeal
    RESTART_PENDING --> READY: Athletes reset, attempt # incremented
    ABORTED --> RESTART_PENDING: Track cleared
    DRAFT --> CANCELLED: Organizer cancels event/race
    SCHEDULED --> CANCELLED: Weather/scheduling conflict
    PUBLISHED --> [*]
```

---

## 2. Transition Rules, Invariants & Role Authorizations

| Current State | Next State | Trigger / Event | Authorized Role | Mandatory Validation Invariants |
|---|---|---|---|---|
| `DRAFT` | `SCHEDULED` | `ALLOCATE_FIXTURES` | Race Controller, Organizer | At least 2 participants assigned to valid lanes. Distance & sport rules configured. |
| `SCHEDULED` | `DEVICE_CHECK` | `OPEN_SESSION` | Race Controller, Starter | PIN generated. Starter device and timing/camera devices connected to session. |
| `DEVICE_CHECK` | `READY` | `ALL_DEVICES_READY` | System / Starter | Clock sync uncertainty \(\le \pm 2.0\) ms. Battery \(\ge 20\%\). Camera locked at 60+ fps. |
| `READY` | `COUNTDOWN` | `START_COUNTDOWN` | Starter | Starter taps countdown. Hardware strobe / buzzer armed. |
| `COUNTDOWN` | `STARTED` | `START_TRIGGER_FIRED` | Hardware / Starter | Monotonic \(T_0\) timestamp captured. Uncertainty recorded. Sound cue emitted. |
| `COUNTDOWN` | `RESTART_PENDING` | `FALSE_START_DETECTED` | Starter, Sensor | Abort siren fired immediately. Violating lane flagged. Attempt counter incremented. |
| `STARTED` | `IN_PROGRESS` | `RUNNING_TICK` | System | Ephemeral running clock broadcasts via RTDB and local WebSocket. |
| `IN_PROGRESS` | `FINISHED` | `ALL_LANES_CROSSED` | Timing Engine | Every active lane has either a crossing timestamp, DNF, or DSQ status. |
| `IN_PROGRESS` | `ABORTED` | `EMERGENCY_ABORT` | Starter, Referee, Controller | Immediate safety halt. Reason logged in audit trail. |
| `FINISHED` | `EVIDENCE_REVIEW` | `FLAG_PHOTO_FINISH` | Timing Engine | Finish delta \(\le 3 \times (\text{uncertainty})\) or mandatory video check. |
| `FINISHED` | `PROVISIONAL_RESULTS` | `TIMING_UNAMBIGUOUS` | Timing Engine | Automatic if time differences exceed uncertainty bounds and no objections. |
| `EVIDENCE_REVIEW` | `PROVISIONAL_RESULTS` | `JUDGE_ANNOTATED` | Finish Judge | Frame-by-frame torso alignment confirmed by judge for all ambiguous lanes. |
| `PROVISIONAL_RESULTS` | `JUDGING` | `SUBMIT_INFRACTIONS` | Finish Judge, Referee | Lane infractions, baton exchange checks, or false start penalties applied. |
| `JUDGING` | `APPROVED` | `REFEREE_SIGN_OFF` | Referee | Referee reviews final ranking, enters verification PIN, cryptographic sign-off attached. |
| `APPROVED` | `PUBLISHED` | `PUBLISH_RESULTS` | Referee, Organizer | Results made public on live TV scoreboard, web portal, and exported to team points. |
| `PUBLISHED` | `AMENDED` | `AMEND_OFFICIAL_RESULT` | Referee | Requires formal written justification. Prior result version preserved immutably. |

---

## 3. Restart Attempt Management
When a race is aborted or a false start occurs:
1. The current `start_event` record is marked `isFalseStart: true`.
2. A new `attemptNumber = previousAttempt + 1` is spawned.
3. Raw sensor recordings from the aborted start are preserved for forensic review.
4. Athletes reset behind starting lines.
5. FSM transitions from `RESTART_PENDING` back to `READY`.
