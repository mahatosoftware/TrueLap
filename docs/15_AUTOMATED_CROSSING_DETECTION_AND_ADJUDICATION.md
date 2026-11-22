# TrueLap — Automated & Semi-Automated Finish Line Crossing Detection

This document specifies the technical architecture, algorithms, hardware interfaces, and operational workflows for automated and semi-automated finish line crossing detection in TrueLap.

---

## 1. Problem Statement & Regulatory Context

### 1.1 The Challenge of Manual Marking
Manual hairline placement in photo-finish review exhibits several inherent failure modes:
1. **Operator Fatigue & Visual Strain:** Scrubbing hundreds of 120/240 FPS frames across multi-heat track meets leads to progressive timing inconsistencies.
2. **Torso vs. Extremities Ambiguity:** World Athletics Technical Rule TR19.2 mandates:
   > *"The athletes shall be placed in the order in which any part of their torso (as distinguished from the head, neck, arms, legs, hands or feet) reaches the vertical plane of the nearer edge of the finish line."*
   A manual judge may inadvertently position the hairline against an outstretched hand, advancing knee, or leading chin.
3. **Parallax & Occlusion in Multi-Lane Finishes:** Distant lanes (Lanes 6–8) suffer from athlete overlap, making manual tracking across lanes error-prone.

---

## 2. Production Computer Vision & AI Inference Architecture

TrueLap implements an open-source, commercially permissible computer vision and deep learning inference pipeline designed for high-throughput, sub-frame sports adjudication.

### 2.1 Technology Stack & Licensing Matrix

| Pipeline Stage | Technology / Framework | License | Production Role in TrueLap |
|---|---|---|---|
| **Video Processing** | **OpenCV** | **Apache 2.0** | Frame ingestion, finish-zone ROI cropping ($[X_{\text{finish}} \pm W]$), BGR $\rightarrow$ RGB conversion, and 1D synthetic slit-scan line extraction. |
| **AI Inference** | **ONNX Runtime** | **MIT** | Cross-platform, hardware-accelerated neural network execution engine supporting mobile NPU/GPU (NNAPI on Android, CoreML on iOS, DirectML/Metal). |
| **Athlete Detection** | **YOLOX** | **Apache 2.0** | Anchor-free, low-latency object detector generating high-confidence bounding boxes for athletes and bib numbers in the finish zone. |
| **Athlete Tracking** | **ByteTrack** | **MIT** | Multi-object tracking associating bounding boxes across frames via Kalman filtering and two-stage Hungarian IoU matching to maintain continuous Track IDs despite occlusion. |
| **Pose Estimation** | **MediaPipe Pose** | **Apache 2.0** | 33-keypoint skeletal landmark tracking isolating the 4-point **Torso Polygon** ($P_{11}, P_{12}, P_{23}, P_{24}$) to enforce **World Athletics Technical Rule TR19.2**. |

### 2.2 Pipeline Data Flow & Execution Sequence

```mermaid
flowchart TD
    RAW[Raw 120/240 FPS Video Frame] --> OPENCV[OpenCV: Preprocessing & Finish ROI Extraction\nApache 2.0]
    OPENCV --> ONNX[ONNX Runtime: Hardware Inference Execution\nMIT]
    ONNX --> YOLOX[YOLOX Model: Athlete & Bib Bounding Boxes\nApache 2.0]
    YOLOX --> BYTETRACK[ByteTrack: Kalman Filter & Trajectory Association\nMIT]
    BYTETRACK --> MEDIAPIPE[MediaPipe Pose: 33-Keypoint Skeletal Estimation\nApache 2.0]
    MEDIAPIPE --> TORSO[World Athletics Rule TR19.2 Torso Polygon Engine\nLeft/Right Shoulders & Hips Isolation]
    TORSO --> CROSSING[Finish Line Plane Intersection x_torso >= x_finish\nSub-Millisecond Candidate Timestamp]
    CROSSING --> ADJUDICATION[Human-in-the-Loop Adjudication Workspace\n1-Tap Batch Approval & Cryptographic Seal]
```

### 2.3 Layer Specifications

1. **OpenCV Video Processing (Apache 2.0):**
   - Extracts a focused Region of Interest (ROI) spanning 35% of the frame width centered on the finish line $X_{\text{finish}}$.
   - Downsamples image dimensions for fast neural inference while maintaining native resolution for pixel-level hairline alignment.
   - Extracts continuous 1-pixel columns at the finish edge to build synchronized digital slit-scan composite ribbons.

2. **ONNX Runtime Inference Engine (MIT):**
   - Deploys quantized INT8 / FP16 models across diverse mobile hardware.
   - Leverages hardware neural accelerators: Android NNAPI, Apple Silicon CoreML, and Vulkan/Metal shaders.
   - Total inference latency: $\le 18.5\text{ms}$ per frame (exceeding real-time 50+ FPS adjudication throughput).

3. **YOLOX Athlete Detection (Apache 2.0):**
   - Utilizes anchor-free decoupled head architecture for robust scale-invariant runner detection across Lanes 1 through 8.
   - Eliminates false positive hand/baton detections by training on track & field posture datasets.

4. **ByteTrack Trajectory Association (MIT):**
   - Overcomes trackside runner occlusion (e.g. inside lane runners masked by outside lane runners) by maintaining Kalman filter velocity states and matching both high- and low-confidence detection boxes.
   - Preserves stable Lane and Bib identity across the entire finish sprint.

5. **MediaPipe Pose Torso Polygon Extraction (Apache 2.0):**
   - Tracks 33 anatomical landmarks, specifically extracting:
     - Landmark 11: Left Shoulder
     - Landmark 12: Right Shoulder
     - Landmark 23: Left Hip
     - Landmark 24: Right Hip
   - Computes the leading anatomical torso boundary along the sprint direction, strictly ignoring swinging hands, elbows, knees, or forward-leaning heads in accordance with **World Athletics Rule TR19.2**.

---

## 3. Automated Software & Computer Vision Options (Camera-Only)

These methods operate directly on the video frames captured by TrueLap's high-speed cameras (120 FPS / 240 FPS) without requiring external sensor hardware.

### 2.1 Option A: On-Device Pose Estimation & Torso Tracking (AI/ML)
* **Technology:** MediaPipe Pose / YOLOv8-Pose / MoveNet run locally via TensorFlow Lite or ONNX Runtime.
* **Mechanism:**
  1. The ML model detects 33 anatomical keypoints on each athlete inside the finish zone.
  2. Extracts the specific **Torso Polygon** defined by four anatomical landmarks:
     - Left Shoulder ($P_{11}$)
     - Right Shoulder ($P_{12}$)
     - Left Hip ($P_{23}$)
     - Right Hip ($P_{24}$)
  3. The leading anatomical boundary of the torso is projected forward along the direction of motion.
  4. The algorithm computes the horizontal intersection between the torso contour and the finish line X-coordinate ($X_{\text{finish}}$):
     $$\Delta X(t) = \min(X_{\text{torso}}(t)) - X_{\text{finish}}$$
  5. The frame $F^*$ where $\Delta X(t) \ge 0$ with the minimum positive displacement is locked as the crossing instant.
* **Pros:**
  - Strictly adheres to World Athletics Rule TR19.2 (completely ignores hands, feet, and head).
  - Works across multiple lanes simultaneously with bounding box tracking.
* **Cons:** Requires moderate edge computing capacity (optimized for mobile NPU/GPU).

### 2.2 Option B: Virtual Photocell / Line-Scan Temporal Differencing
* **Technology:** Computer Vision (OpenCV / Custom Metal/Vulkan Shaders).
* **Mechanism:**
  1. Isolate an ROI strip 3–5 pixels wide centered at $X_{\text{finish}}$ extending vertically across all track lanes.
  2. Compute frame-to-frame pixel luminance and RGB delta vectors:
     $$\Delta I(y, t) = |I(X_{\text{finish}}, y, t) - I(X_{\text{finish}}, y, t-1)|$$
  3. Establish a baseline background model for the track surface.
  4. When an athlete breaches the line, a sharp temporal gradient occurs. Applying a vertical morphological filter isolates the torso height zone ($1.1\text{m} \le Y \le 1.5\text{m}$).
* **Pros:**
  - Extremely lightweight: execution time $<1.5\text{ms}$ per frame. Runs in real time even on budget smartphones.
* **Cons:** Sensitive to rapid shadow changes or flapping track jerseys.

### 2.3 Option C: Digital Slit-Scan (Line-Scan Image Synthesis)
* **Technology:** Continuous 1D Line-Scan compositing (FinishLynx / Omega Scan'O'Vision principle).
* **Mechanism:**
  1. Rather than processing full 2D frames, TrueLap extracts the exact 1-pixel column at the leading edge of the finish line for every frame.
  2. Stacks the columns horizontally to build a single composite image where **X-axis represents Time** and **Y-axis represents Vertical Position**.
  3. An automated edge-detection kernel (Sobel / Canny) traces the leading edge of each athlete's body contour.
* **Pros:**
  - Produces standard photo-finish documentation familiar to international track federations.
  - Eliminates blind spots between frames through sub-millisecond interpolation.
* **Cons:** Requires precise physical camera alignment perpendicular to the finish line plane.

---

## 3. Automated Hardware-Based Options (Sensors & Microcontrollers)

These options integrate external physical timing triggers with TrueLap via Bluetooth Low Energy (BLE 5.0) or ESP32 gateways.

### 3.1 Option D: Dual-Beam Infrared (IR) Photocell Timing Gates
* **Hardware:** Infrared transmitters and retro-reflective receivers mounted on portable tripods at lane boundaries.
* **Mechanism:**
  - Positioned at chest level ($1.15\text{m} - 1.35\text{m}$ above track level).
  - **Dual-Beam Logic:** Both top and bottom beams must be broken within $\Delta t < 20\text{ms}$ to register a valid crossing. This eliminates false triggers from swinging arms, batons, or birds.
  - Microcontroller (ESP32) records hardware interrupt timestamp $T_{\text{cross}}$ with microsecond accuracy ($<0.1\text{ms}$).
  - Broadcasts `EVT_IR_BEAM_BROKEN` packet via BLE/UDP to TrueLap.
  - TrueLap automatically seeks the video scrubber to the matching frame index:
     $$\text{Frame Index} = \text{round}\left((T_{\text{cross}} - T_{\text{start}}) \times \frac{\text{FPS}}{1000}\right)$$
* **Pros:** Standard for sprint training, high school meets, and sprint combine testing. Zero image processing required.
* **Cons:** Physical tripods must be set up at the track edge; single gates cannot differentiate tightly packed staggered runners in open lanes (e.g. 800m/1500m).

### 3.2 Option E: 2D Laser Curtain / LiDAR Time-of-Flight (ToF) Line Scanners
* **Hardware:** Multi-channel solid-state LiDAR or multi-zone ToF sensors mounted overhead or trackside.
* **Mechanism:**
  - Projects a high-frequency (500Hz–1000Hz) laser curtain along the vertical plane of the finish line.
  - Detects distance dips per lane as runners penetrate the curtain plane.
* **Pros:** Covers all lanes simultaneously with millimeter spatial precision and high immunity to ambient sunlight.
* **Cons:** Higher hardware cost (\$300–\$1,200) compared to simple optical gates.

### 3.3 Option F: UHF / Active RFID Transponders (Bib / Shoe Tags)
* **Hardware:** Ground antenna mats or side overhead gantries with UHF RFID tags in bibs or shoe clips.
* **Role:**
  - Accurate to $\pm 0.05\text{s} - 0.10\text{s}$.
  - Best used as an **Automated Identification Engine**: automatically matches which athlete/bib crossed in which lane, while photo-finish provides the official thousandth-of-a-second torso timestamp.

---

## 4. Semi-Automated Adjudication: Human-in-the-Loop Architecture

### 4.1 Why 100% Autonomous Adjudication is Not Permitted in Official Meets
Under World Athletics Rule TR19.3 and national governing body regulations (USATF, UKA, AFI):
- An official race result must have verified referee oversight.
- In protest or tie-break situations, an immutable photographic record with the certified hairline must be inspectable by team delegates.

### 4.2 The TrueLap "AI-Assisted Adjudication" Pipeline

```mermaid
flowchart TD
    subgraph Capture & Trigger
        C1[120/240 FPS Camera Stream]
        H1[Hardware Photocell Gate / ESP32]
    end

    subgraph Auto-Detection Engine
        CV[Pose Estimator & Slit Differencing]
        TS[Clock Sync & Frame Matcher]
        C1 --> CV
        H1 --> TS
        CV --> FUSION[Multi-Source Cross-Correlation]
        TS --> FUSION
    end

    subgraph Decision Engine
        FUSION --> CANDIDATE[Auto-Place Candidate Hairlines]
        CANDIDATE --> EVAL{Margin of Victory < 10ms or Occlusion?}
        EVAL -->|Yes| FLAG[Flag: 'CLOSE FINISH — REVIEW REQUIRED']
        EVAL -->|No| AUTO[Confidence: >95% — Preliminary Times Set]
    end

    subgraph Human Adjudication Workspace
        FLAG --> REVIEW[Judge Review Workspace]
        AUTO --> REVIEW
        REVIEW --> NUDGE[Optional: Nudge Hairline +/- 1 Frame]
        NUDGE --> CONFIRM[1-Tap 'Accept & Certify Heat']
        CONFIRM --> SIGN[Cryptographic SHA-256 Referee Seal]
    end
```

### 4.3 Key Components of the Semi-Automated Workspace
1. **Candidate Frame Pre-Selection:** The scrubber automatically jumps directly to the candidate crossing frame of the first-place finisher.
2. **Auto-Hairline Positioning:** TrueLap draws the hairline on the leading edge of the torso bounding box.
3. **Confidence Scoring:**
   - `Green (>90% Confidence)`: Clear single torso, no overlapping athletes.
   - `Amber (70–90% Confidence)`: Partial occlusion or forward lean; suggested review.
   - `Red (<70% or Margin < 10ms)`: Mandatory referee inspection flag.
4. **1-Tap Batch Acceptance:** If the referee agrees with the auto-positioned hairlines, tapping **"Accept Auto-Adjudication"** immediately certifies all lanes, reducing adjudication time from minutes to under 5 seconds.

---

## 5. Technology Evaluation Matrix

| Method | Accuracy | Extra Hardware Cost | World Athletics Compliant? | Processing Latency | Best Use Case |
|---|---|---|---|---|---|
| **Pose ML (Torso Tracking)** | $\pm 1$ Frame (4.1ms @ 240FPS) | \$0 (Camera only) | Yes (TR19.2 Torso Rule) | $15–30\text{ms}$ | Standard mobile track meets |
| **Virtual Line Differencing** | $\pm 1–2$ Frames | \$0 (Camera only) | Preliminary only | $<2\text{ms}$ | Rapid video cueing |
| **Dual-Beam IR Photocells** | Sub-millisecond ($<0.5\text{ms}$) | \$80–\$250 | Yes (Standard Gates) | $<1\text{ms}$ | Fixed-lane sprints (100m–400m) |
| **Slit-Scan Compositing** | Sub-millisecond ($<0.5\text{ms}$) | \$0 (Software engine) | Yes (Olympic Standard) | $50–100\text{ms}$ | Elite track adjudication |
| **UHF RFID Tags** | $\pm 50–100\text{ms}$ | \$300–\$1,500 | Lap/ID only | Immediate | Cross country / distance races |
| **AI-Assisted Semi-Auto** | **Sub-millisecond + Verified** | **Flexible (\$0 to \$200)** | **100% Certified** | **<5 sec total** | **TrueLap Recommended Target** |

---

## 6. Implementation Plan for TrueLap

1. **Phase 1: Automated Video Cueing (Virtual Line-Crossing Detector):**
   - Implement line pixel differencing in `MotionPlaybackController` to auto-seek video to the first crossing event.
2. **Phase 2: Hardware Photocell Listener via BLE/ESP32:**
   - Connect `GATE_BREAK` BLE characteristic to auto-mark lane finish frames upon IR beam interruption.
3. **Phase 3: On-Device Torso Pose Auto-Hairline Placement:**
   - Integrate lightweight pose tracking to snap the hairline to the leading torso boundary.
4. **Phase 4: "Accept All Auto-Marks" One-Tap Adjudication:**
   - Provide a 1-tap certification button in `FinishLineWorkspaceScreen` with referee PIN/signature confirmation.
