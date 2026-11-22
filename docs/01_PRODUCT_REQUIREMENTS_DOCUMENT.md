# TrueLap — Product Requirements Document (PRD)

**Product Name:** TrueLap  
**Package / App ID:** `in.mahato.truelap`  
**Publisher:** Mahato Software  
**Tagline:** Every Race. Every Result. Fair.  
**Version:** 1.0.0-PROD  

---

## 1. Executive Summary & Vision
TrueLap is an enterprise-grade sports race management, precision timing, multi-device coordination, photo-finish evidence collection, and fair judging platform. TrueLap elevates athletics, fun races, swimming, cycling, and skating from ad-hoc manual stopwatches to a transparent, auditable, and resilient competition operating system.

It bridges the gap between unreliable handheld stopwatches and cost-prohibitive proprietary professional timing setups ($20,000+), enabling schools, colleges, clubs, and sports federations to run verifiable competitions with consumer hardware, optional ESP32/RFID/photocell timing controllers, and multi-angle photo-finish evidence.

---

## 2. Target Personas & Segments
1. **School & University Sports Directors:** Organize multi-discipline annual sports days with hundreds of student athletes, automated heats, bib printing, certificates, and live trackside scoreboards.
2. **Athletic Clubs & Academies:** Train athletes with repeatable electronic time trials, lap splits, personal best records, and equipment calibration tracking.
3. **Apartment Communities & Corporate Organizers:** Coordinate family/corporate fun days (100m, sack race, lemon & spoon, relays) with instant QR check-in, transparent rankings, and zero disputes.
4. **Race Officials & Starters:** Manage race starts with false-start detection, acoustic/visual countdowns, and synchronized start beacons.
5. **Finish Line Judges & Referees:** Review synced high-speed video frames, scrub through photo-finishes, annotate athlete chest crossings, adjudicate protests, and sign off official results.
6. **Spectators & Athletes:** Check live results via web portals, mobile displays, and Android TV scoreboards in real time.

---

## 3. Core Product Principles
* **Precision with Uncertainty Quantification:** No timestamp is reported without explicit accuracy bounds (\(\pm \Delta t\)) and clock synchronization confidence.
* **Append-Only Evidence Preservation:** Original video captures, sensor signals, and timing packets are cryptographically hashed (SHA-256) and never overwritten or deleted.
* **Verifiable Adjudication & Auditability:** Every status transition, DQ penalty, and result alteration is permanently logged with actor credentials, timestamp, and justification.
* **Offline-First Fault Tolerance:** Races continue uninterrupted if local Wi-Fi or cellular connections drop. Timing events and video captures buffer locally in Drift/SQLite and stream when reconnected.
* **Modular Extensibility:** Hardware adapters abstract ESP32 start triggers, IR gates, BLE timers, RFID mats, and native high-speed camera sensors without altering business logic.

---

## 4. Key Functional Modules
1. **Authentication & Multi-Tenant Organization Management:** Multi-role RBAC, invitations, staff directory.
2. **Event & Category Management:** Event templates, age-group categories, rules configuration.
3. **Participant Registration & Bib Allocation:** Bulk CSV import, QR check-in, guardian consent, age validation.
4. **Heat & Fixture Engine:** Seeded/random heat distribution, lane assignments, qualification rules (advancement by position `Q` + time `q`).
5. **Multi-Device Pairing & Clock Synchronization:** P2P & server-assisted monotonic clock synchronization with drift compensation.
6. **Starter Console & Hardware Signaling:** Start countdown, audio buzzer, LED strobe, start trigger sync, false start abort.
7. **Multi-Channel Timing Engine:** Manual multi-judge tap, IR gate, RFID, high-frame-rate video timecodes, confidence interval overlap detection.
8. **Photo-Finish & Video Review:** Frame-by-frame scrub, torso crossing line marker, slow motion, zoom/crop, bib tagging.
9. **Judging, Penalties & Protest Workflow:** False starts, lane infringements, baton drops, referee review escalation.
10. **Winner Declaration & Championship Standings:** Tie-breaker rules, points allocation, medal tallies.
11. **Live TV Scoreboard & Announcements:** Android TV large-screen display mode, automated TTS announcements.
12. **Certificates & Reports:** PDF generation for bib numbers, heat sheets, official results, participant certificates.

---

## 5. Non-Functional Requirements (NFRs)
* **Latency:** Live race status updates across connected devices within \(< 150\) ms over local Wi-Fi and \(< 500\) ms over cellular.
* **Clock Accuracy:** Local clock synchronization error bounded within \(\pm 2\) ms on local network; mobile manual tap recorded with monotonic timer resolution \(< 1\) ms.
* **Throughput:** Capable of handling 1,500 athletes, 50 heats per event, 8 simultaneous connected devices per race session.
* **Storage & Video Upload:** 1080p60/120 high-speed finish clips with chunked resumable upload and offline local SQLite caching.
* **Battery & Thermals:** Continuous camera operation for 4+ hours on mobile devices without thermal throttling or app crashes.
* **Compliance & Privacy:** COPPA / GDPR-K compliant minor data protection, parent consent audit trails, complete account deletion.
