# TRUELAP — OFFICIAL OPERATOR MANUAL & COMPETITION GUIDE
**TrueLap: Precision Timing, Fair Judging & Multi-Device Race Management**  
**Package:** `in.mahato.truelap`  
**Publisher:** Mahato Software  
**Version:** 1.0.0 Production  

---

## TABLE OF CONTENTS
1. [System Architecture & Roles](#1-system-architecture--roles)
2. [Hardware & Network Requirements](#2-hardware--network-requirements)
3. [Pre-Competition Setup](#3-pre-competition-setup)
   - 3.1 Organization & Event Creation
   - 3.2 Participant Enrollment & CSV Import
   - 3.3 Fixtures & Heat Generation (World Athletics Seeding)
4. [Device Hub & Clock Synchronization](#4-device-hub--clock-synchronization)
   - 4.1 Pairing Trackside Devices
   - 4.2 PTP Clock Synchronization & Uncertainty Limits
5. [Starter Console Operations](#5-starter-console-operations)
   - 5.1 Starter Voice Cues (Marks, Set)
   - 5.2 Fire Start Gun & Acoustic/Strobe Trigger
   - 5.3 False Start Acoustic Recall Siren
6. [Video Capture & Multi-Camera Setup](#6-video-capture--multi-camera-setup)
   - 6.1 Camera Placements (Side Finish vs. Frontal View)
   - 6.2 Frame Rates (60, 120, 240 FPS) & Ring Buffer
7. [Finish-Line Photo-Finish Adjudication Workspace](#7-finish-line-photo-finish-adjudication-workspace)
   - 7.1 World Athletics Rule 164.2 (Torso Leading Edge)
   - 7.2 Draggable Reference Hairline Calibration
   - 7.3 Frame Stepping & 0.1x Ultra-Slow Motion
   - 7.4 Multi-Camera Linked Timeline
8. [Evidence Packaging & Referee Digital Signing](#8-evidence-packaging--referee-digital-signing)
   - 8.1 SHA-256 Cryptographic Evidence Seal
   - 8.2 Dispute Resolution & Official Publish
9. [Stadium Scoreboard TV & Podium Broadcast](#9-stadium-scoreboard-tv--podium-broadcast)
10. [Certificate Generation & Verification](#10-certificate-generation--verification)
11. [Offline Mode & Outbox Synchronization](#11-offline-mode--outbox-synchronization)
12. [Troubleshooting & Emergency Protocol](#12-troubleshooting--emergency-protocol)

---

## 1. SYSTEM ARCHITECTURE & ROLES

TrueLap organizes sports event operations into distinct, secure operational roles:

| Role | Primary Device | Key Responsibilities |
| :--- | :--- | :--- |
| **Event Director** | Tablet / Desktop | Creates events, schedules races, enrolls participants, generates heats. |
| **Starter Official** | High-Brightness Phone | Controls track starts: "On your marks", "Set", Acoustic fire, Recall siren. |
| **Finish-Line Judge** | Tablet (Landscape) | Inspects 120/240 FPS recordings, steps single frames, aligns torso hairline. |
| **Chief Referee** | Tablet / Phone | Reviews photo-finish evidence, approves finish order, cryptographically signs results. |
| **Scoreboard Operator** | Android TV / Projector | Displays 16:9 widescreen real-time running clock, finish splits, and podium standings. |
| **Timekeeper (Manual)**| Mobile Phone | Backup manual tap timing, split lap recording. |

---

## 2. HARDWARE & NETWORK REQUIREMENTS

### Local Network Setup
- **Wi-Fi Router / Mobile Hotspot:** 5 GHz Wi-Fi 802.11ac/ax recommended for minimum packet jitter.
- **Internet Connection:** Optional. TrueLap operates completely offline using local UDP/PTP clock synchronization and Drift/SQLite outbox queueing. When internet is restored, all data synchronizes to Cloud Firestore (`truelap-prod`).

### Device Specifications
- **Finish Camera Device:** Android phone with $\ge 120\text{ FPS}$ slow-motion camera support (e.g. Google Pixel 7/8/9, Samsung Galaxy S23/S24). Minimum 2 GB free internal storage.
- **Starter Device:** Mobile phone with loud speaker ($\ge 85\text{ dB}$) or connected to a trackside PA system via 3.5mm jack / Bluetooth Low Latency.
- **Judge Console:** Android tablet or iPad in landscape orientation ($\ge 10\text{ inch}$ display recommended for photo-finish alignment).

---

## 3. PRE-COMPETITION SETUP

### 3.1 Organization & Event Creation
1. Open TrueLap and tap the **Cloud Sign In** icon on the top right.
2. Sign in with your official account (or register as an Event Director).
3. Tap **New Competition** to configure:
   - Event Name (e.g., `State Athletics Championship 2026`).
   - Track Venue (e.g., `Main Synthetic Stadium`).
   - Number of Lanes (e.g., 6 or 8 lanes).
   - Scoring Rules (Default: 1st: 10 pts, 2nd: 7 pts, 3rd: 5 pts, 4th: 3 pts, 5th: 1 pt).

### 3.2 Participant Enrollment & CSV Import
Participants can be enrolled through two methods:
- **Bulk CSV Upload:** Navigate to **Athletes Tab** $\rightarrow$ **Import CSV**. Format:
  ```csv
  bibNumber,name,gender,teamName,seedTimeSeconds
  101,Aryan Sharma,M,Green House,11.45
  102,Dev Patel,M,Blue House,11.48
  103,Rohan Gupta,M,Red House,11.52
  ```
- **Trackside Manual Enrollment:** Tap **Add Athlete** in the Athletes Tab $\rightarrow$ enter Bib number, full name, house/club, and assigned lane.

### 3.3 Fixtures & Heat Generation (World Athletics Seeding)
TrueLap implements official **World Athletics Rule 166.3** for heat lane priority:
- In an 8-lane track, preferred lanes are assigned based on seed times:  
  **Priority Order:** Lane 4 $\rightarrow$ Lane 5 $\rightarrow$ Lane 3 $\rightarrow$ Lane 6 $\rightarrow$ Lane 2 $\rightarrow$ Lane 7 $\rightarrow$ Lane 1 $\rightarrow$ Lane 8.
- Serpentine distribution distributes athletes across heats to prevent teammates from competing against each other prematurely.

---

## 4. DEVICE HUB & CLOCK SYNCHRONIZATION

```
[ Director Console ] ---( PTP Ping/Pong )---> [ Starter Phone ]  (Sync: ±0.8ms)
         |            ---( PTP Ping/Pong )---> [ Finish Cam A ]  (Sync: ±0.9ms)
         |            ---( PTP Ping/Pong )---> [ Finish Cam B ]  (Sync: ±1.1ms)
         +------------( PTP Ping/Pong )---> [ Scoreboard TV ] (Sync: ±0.7ms)
```

### 4.1 Pairing Trackside Devices
1. On the main director tablet, navigate to **Race Ops** $\rightarrow$ **Device Hub**.
2. Note the generated **6-digit Session PIN** (e.g., `482910`) or display the large on-screen QR code.
3. Open TrueLap on secondary devices (Starter, Finish Camera, Scoreboard TV), tap **Join Session**, and scan the QR code or enter the PIN.

### 4.2 PTP Clock Synchronization & Uncertainty Limits
- TrueLap exchanges 10 rapid Cristian's Algorithm PTP sync packets every 2 seconds.
- Outlier filtering removes Wi-Fi latency spikes.
- **Readiness Standard:** A device achieves **LOCKED** status only when its calculated clock uncertainty is strictly under $\pm 1.5\text{ ms}$.
- When all 4 devices display green checkmarks, tap **ALL DEVICES READY — OPEN STARTER CONSOLE**.

---

## 5. STARTER CONSOLE OPERATIONS

The Starter Console is designed with an **ultra-high contrast black background** for outdoor track visibility under direct sunlight.

### 5.1 Starter Protocol
1. **Stage 1 ("1. ON YOUR MARKS"):**
   - Tap the button. TrueLap sounds the auditory cue.
   - Athletes step up to their starting blocks.
2. **Stage 2 ("2. SET"):**
   - Tap the amber button.
   - Arms the finish camera video ring buffer and enables the visual flashlight strobe.
   - Athletes rise into their set positions.
3. **Stage 3 ("3. FIRE START GUN"):**
   - Tap the red trigger.
   - Sounds an instantaneous zero-latency acoustic starter gun tone (1.2 kHz synthesized punch).
   - Simultaneously fires the camera strobe flash for optical validation.
   - Broadcasts the exact physical timestamp $T_0$ across all connected devices.

### 5.2 False Start Acoustic Recall Siren
- If an athlete breaks early before the gun, tap **FALSE START RECALL** immediately.
- TrueLap instantly sounds a dual-frequency alternating acoustic recall siren (World Athletics compliant) and recycles the race state to `RESTART_PENDING`.

---

## 6. VIDEO CAPTURE & MULTI-CAMERA SETUP

### 6.1 Recommended Camera Placements
- **Camera A (Primary In-Line Finish):** Tripod mounted directly perpendicular to the finish line on the outside rail, elevated at 1.5–2.0 meters. The vertical hairline must align with the outer leading edge of the track line.
- **Camera B (Secondary Frontal View):** Tripod mounted 15–20 meters past the finish line facing the incoming athletes. Captures bib numbers and torso orientations.

### 6.2 Recording Management
- TrueLap maintains a **10-second continuous pre-race ring buffer** in RAM.
- When $T_0$ fires, recording is locked to internal disk storage.
- Storage guard: TrueLap requires at least 2 GB of available device storage before permitting camera arming.

---

## 7. FINISH-LINE PHOTO-FINISH ADJUDICATION WORKSPACE

```
+-------------------------------------------------------------------------+
| [Camera A: 120 FPS]   |  [Camera B: 60 FPS]                             |
|       Aryan (Lane 3)  |        Aryan (Bib #101)                         |
|             \         |        Dev   (Bib #102)                         |
|      [======|====]    |                                                 |
|             |         |                                                 |
|      HAIRLINE (Ref)   |                                                 |
+-------------------------------------------------------------------------+
| [<< -10f] [-1f]  [ Frame #1371 / 11.425s ]  [+1f] [+10f]  [Speed: 0.1x] |
+-------------------------------------------------------------------------+
| Lane 3: #101 Aryan Sharma  | 11.416s (f#1370) | [Mark Crossing]         |
| Lane 4: #102 Dev Patel     | 11.425s (f#1371) | [Mark Crossing]         |
| Lane 2: #103 Rohan Gupta   | 11.433s (f#1372) | [Mark Crossing]         |
| Decision: Close Finish - Photo Resolved  | [SUBMIT EVIDENCE TO REFEREE] |
+-------------------------------------------------------------------------+
```

### 7.1 World Athletics Rule 164.2 (Torso Leading Edge)
> *"The athletes shall be placed in the order in which any part of their torso (as distinguished from the head, neck, arms, legs, hands or feet) reaches the vertical plane of the nearer edge of the finish line."*

- Do **NOT** align the hairline with the head, outstretched arm, or forward foot.
- Inspect the leading edge of the chest / rib cage.

### 7.2 Workspace Controls
- **Frame Stepping:**
  - `-1f` / `+1f`: Move backward or forward exactly one physical frame (8.3 ms per step at 120 FPS). No frames are skipped.
  - `-10f` / `+10f`: Fast jump 10 frames (83.3 ms).
- **Playback Speed:**
  - Tap `0.1x` for ultra-slow-motion evaluation during close finishes.
- **Draggable Reference Line:**
  - Drag the vertical red hairline on the canvas to match the exact physical paint mark of the track finish line.
- **Marking Crossings:**
  - When an athlete's torso reaches the hairline, tap **Mark Crossing** next to their lane.
  - TrueLap stamps their crossing frame and calculates the elapsed time to the millisecond.

### 7.3 Multi-Camera Linked Timeline
- Tap the **Split Screen** icon in the AppBar to view Camera A (Side) and Camera B (Frontal) side-by-side.
- Scrubbing the timeline keeps both cameras synchronized in time, even when Camera A is 120 FPS and Camera B is 60 FPS.

---

## 8. EVIDENCE PACKAGING & REFEREE DIGITAL SIGNING

### 8.1 SHA-256 Cryptographic Seal
When the finish judge marks all athletes and selects the outcome (`Close Finish — Photo Resolved`), tapping **SUBMIT EVIDENCE TO REFEREE** generates an immutable evidence package containing:
- Selected Frame Index & Timestamp.
- Camera IDs and Raw Video Hashes.
- Annotated Crossing Milliseconds & Deltas.
- World Athletics Rule Applied (`athleticsTorsoPlane`).
- 64-character SHA-256 seal:
  $$\text{Evidence Hash} = \text{SHA256}(\text{raceId} + \text{heatId} + \text{frame} + \text{timecode} + \text{rankings})$$

### 8.2 Chief Referee Approval
1. The Chief Referee reviews the marked video snapshot and crossing times.
2. The referee enters their 6-digit secure PIN and taps **Approve & Publish**.
3. Results immediately push to Cloud Firestore and illuminate the Stadium Scoreboard.

---

## 9. STADIUM SCOREBOARD TV & PODIUM BROADCAST

- **Launch:** Connect an Android TV, smart monitor, or laptop to the track display and select **Scoreboard TV** in TrueLap.
- **Aspect Ratio:** Optimized for 16:9 widescreen 4K/1080p displays.
- **Real-Time Clock:** Runs locally at 60 FPS derived from $T_0$, ensuring zero lag or jitter during live sprint finishes.
- **Podium Showcase:**
  - 🥇 **Gold (1st Place):** Large golden medal badge, athlete name, team, and time.
  - 🥈 **Silver (2nd Place):** Silver badge and time difference ($\Delta$).
  - 🥉 **Bronze (3rd Place):** Bronze badge and time difference ($\Delta$).
- **Official Badge:** Displays the verified green shield once referee digital sign-off is complete.

---

## 10. CERTIFICATE GENERATION & VERIFICATION

1. In the **Championship Tab**, tap **GENERATE WINNER CERTIFICATES (PDF)**.
2. TrueLap automatically compiles:
   - Event Title, Venue & Date.
   - Athlete Full Name, Bib Number & Team/House.
   - Race Discipline (e.g., Boys U-16 100m Final).
   - Official Winning Time (e.g., `11.416s`).
   - Chief Referee Full Name and SHA-256 Signature Hash.
   - Verification QR Code linking to the immutable Cloud Firestore result record.
3. Tap **Print** or **Share** to export PDF files directly to trackside printers or send via email/WhatsApp.

---

## 11. OFFLINE MODE & OUTBOX SYNCHRONIZATION

- **TrueLap operates 100% offline.** All race states, device sessions, timing triggers, and photo-finish evidence packages are queued locally in SQLite with UUID idempotency keys.
- **Reconnection:** Once Wi-Fi / cellular internet reconnects, the background Outbox Sync Engine transmits pending records to Firebase Cloud Firestore using exponential backoff retry.
- **Audit Logging:** Every start trigger, crossing mark, dispute, and result amendment is appended to immutable audit logs.

---

## 12. TROUBLESHOOTING & EMERGENCY PROTOCOL

| Issue | Cause | Immediate Resolution |
| :--- | :--- | :--- |
| **Sync Uncertainty > ±2.0 ms** | Wi-Fi interference or microwave clutter. | Move router closer to track or switch to a 5 GHz dedicated mobile hotspot. |
| **RenderFlex Text Overflow** | Extremely long athlete name on small screen. | Update to TrueLap 1.0.0+ (ellipsis and scrollable layouts are enabled). |
| **Camera Drops Below 60 FPS** | Device battery saver enabled or overheating. | Disable battery saver, remove heavy protective cases in hot weather, or plug in an external battery bank. |
| **Dead Heat (Identical Times)** | Two athletes' torsos reach hairline on exact same frame. | Apply **World Athletics Rule 167**: Select `Dead Heat Tie` in adjudication outcome. TrueLap assigns tied ranks and splits medal points equally. |
| **False Start Not Detected** | Starter missed twitch. | Recall immediately before 100m mark using the red siren button; reset to `RESTART_PENDING`. |

---
*TrueLap Competition Platform © 2026 Mahato Software. All Rights Reserved.*
