# TrueLap — UI Wireframes & Design System

TrueLap employs a modern, high-contrast, athletic sports-tech design system built on Flutter Material 3, optimized for both outdoor sunlight trackside conditions and large-format Android TV scoreboards.

---

## 1. Color Palette & Theming

* **Primary Dark Surface (Deep Navy):** `#0A0F1D` (Grounds the interface, reduces glare trackside)
* **Secondary Surface (Charcoal / Card):** `#1E293B`
* **Electric Accent Blue:** `#2563EB` (Primary buttons, active tabs, clock highlights)
* **Precision Emerald Green:** `#10B981` (Verified sync, clean start, official status)
* **High-Vis Attention Amber:** `#F59E0B` (Warnings, close finish review, DNS/DNF)
* **False Start / Penalty Crimson:** `#EF4444` (False start alert, DSQ, system error)
* **High-Contrast Text White:** `#F8FAFC`
* **Muted Subtext Slate:** `#94A3B8`

---

## 2. Key Screen Wireframes

### A. Outdoor High-Contrast Starter Screen
Designed for one-handed operation in harsh direct sunlight:

```
+-------------------------------------------------------+
|  <- TrueLap Starter Console       [Sync: +/-1.1ms (o)]|
|  Event: Inter-School 2026 | Heat 2: Boys U-16 100m    |
+-------------------------------------------------------+
| [✓] Lane 1: Bib 101 (Green)    [✓] Lane 5: Bib 105   |
| [✓] Lane 2: Bib 102 (Red)      [✓] Lane 6: Bib 106   |
| [✓] Lane 3: Bib 103 (Blue)     [✓] Lane 7: Bib 107   |
| [✓] Lane 4: Bib 104 (Yellow)   [✓] Lane 8: Bib 108   |
+-------------------------------------------------------+
|                     SYSTEM READY                      |
|          All 4 Devices Locked • Battery 94%           |
+-------------------------------------------------------+
|                                                       |
|              [  1. ON YOUR MARKS  ]                   |
|                                                       |
|              [     2. SET         ]                   |
|                                                       |
|  +-------------------------------------------------+  |
|  |                                                 |  |
|  |                 [   START   ]                   |  |
|  |                (GIANT STROBE)                   |  |
|  |                                                 |  |
|  +-------------------------------------------------+  |
|                                                       |
|           [ !!! FALSE START / RECALL !!! ]            |
+-------------------------------------------------------+
```

---

### B. Device Readiness Hub (Session PIN & QR)
```
+-------------------------------------------------------+
| TrueLap Device Hub             Session PIN: [ 4 8 2 9 1 0 ] |
+-------------------------------------------------------+
|  [ QR Code to Join ]    Connected Devices (4 / 4):    |
|                         ----------------------------- |
|  Scan with TrueLap      1. Starter (Pixel 8)          |
|  camera to enroll       [✓] Battery 92%  Sync: 0.8ms  |
|                         2. Finish Cam (Galaxy S24)    |
|                         [✓] 120 FPS Locked  Sync: 1.1ms|
|                         3. Judge Tablet (iPad Air)    |
|                         [✓] Battery 88%  Sync: 1.4ms  |
|                         4. Scoreboard (Sony Bravia TV)|
|                         [✓] Display Connected         |
+-------------------------------------------------------+
| [ ALL SYSTEMS OPERATIONAL - PROCEED TO START CONSOLE ]|
+-------------------------------------------------------+
```

---

### C. Photo-Finish Analysis Workspace
```
+-------------------------------------------------------+
| Photo-Finish: Heat 2 - Boys 100m       FPS: 120 (8.3ms)|
+-------------------------------------------------------+
| [ VIDEO FRAME VIEWPORT: Ultra Slow-Mo Scrub ]         |
|                                                       |
|            | <- Adjustable Hairline Torso Marker      |
|     ... ___|___ ...                                   |
|        /   |   \    <-- Runner Torso reaching plane   |
|       |    |    |                                     |
|                                                       |
| Timecode: 00:11.428 | Frame: #1371 | Delta: +0.008s   |
+-------------------------------------------------------+
| [< -5f] [<- 1f] [ > PLAY 0.2x ] [1f ->] [+5f >] Zoom:+|
+-------------------------------------------------------+
| Confirmed Crossings:                                  |
| 1st: Lane 3 (Bib 104) - 11.428s  [✓ Torso Aligned]    |
| 2nd: Lane 4 (Bib 108) - 11.436s  [✓ Torso Aligned]    |
| [ SUBMIT PHOTO-FINISH ADJUDICATION TO REFEREE ]       |
+-------------------------------------------------------+
```

---

### D. Android TV Scoreboard Mode (16:9 Landscape)
```
+-------------------------------------------------------------------------+
| TRUELAP LIVE       INTER-SCHOOL ATHLETICS 2026       100M BOYS U-16     |
+-------------------------------------------------------------------------+
|                                                                         |
|   1st  [GOLD]    #104  Aryan Sharma       Green House       11.42 s     |
|   2nd  [SILVER]  #108  Dev Patel          Blue House        11.44 s     |
|   3rd  [BRONZE]  #102  Rohan Gupta        Red House         11.58 s     |
|   4th            #107  Aditya Verma       Yellow House      11.72 s     |
|   5th            #101  Kabir Khan         Blue House        11.90 s     |
|                                                                         |
+-------------------------------------------------------------------------+
| [OFFICIAL RESULT APPROVED BY REFEREE]    Next Heat: Girls U-16 in 3 min |
+-------------------------------------------------------------------------+
```
