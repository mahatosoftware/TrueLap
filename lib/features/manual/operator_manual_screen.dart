import 'package:flutter/material.dart';
import 'package:truelap/core/theme/app_theme.dart';

class OperatorManualScreen extends StatefulWidget {
  const OperatorManualScreen({super.key});

  @override
  State<OperatorManualScreen> createState() => _OperatorManualScreenState();
}

class _OperatorManualScreenState extends State<OperatorManualScreen> {
  String _searchQuery = '';

  final List<ManualSection> _sections = [
    ManualSection(
      title: '1. Quick Start Guide (Race Day Checklist)',
      category: 'Setup',
      icon: Icons.checklist_rtl,
      content: '''
• Step 1: Ensure all official devices (Starter phone, Finish cameras, Judge tablet, Stadium TV) are connected to the same local Wi-Fi or ad-hoc hotspot.
• Step 2: Open Device Hub on the director console. Note the 6-digit session PIN (e.g., 482910) or display the pairing QR code.
• Step 3: Scan the QR code or enter the PIN on each device. Wait for PTP clock synchronization to lock with uncertainty ≤ 1.0 ms.
• Step 4: Verify lane check-in for all athletes in the Athletes tab.
• Step 5: Arm the starter console, sound the start trigger, and monitor live finish line feeds.
• Step 6: Review close finishes in Photo-Finish Workspace, seal the evidence package, and broadcast podium results to Scoreboard TV.
''',
    ),
    ManualSection(
      title: '2. Multi-Device Hub & PTP Clock Synchronization',
      category: 'Network & Sync',
      icon: Icons.hub,
      content: '''
• TrueLap uses Precision Time Protocol (PTP / Cristian's Algorithm) over UDP/WebSockets to align all device internal clocks to a common T0 reference.
• Outlier Rejection: The system measures round-trip time (RTT) for every ping exchange and discards Wi-Fi jitter outliers exceeding 2.5 standard deviations.
• Uncertainty Threshold: A device status shows "LOCKED" (green) only when its clock uncertainty is strictly under ±1.5 ms.
• If a device drifts above ±2.0 ms during a session, the beacon changes to Amber Warning and initiates an automatic re-sync cycle.
• Never start a race while any device displays an unverified sync beacon.
''',
    ),
    ManualSection(
      title: '3. Starter Console & False-Start Recall Protocol',
      category: 'Starter Operations',
      icon: Icons.sports_score,
      content: '''
• Stage 1 ("1. ON YOUR MARKS"): Tap to play the spoken auditory cue. Athletes approach their starting blocks.
• Stage 2 ("2. SET"): Arms the visual camera strobe and locks the high-speed recording ring buffer. Athletes assume the set position.
• Stage 3 ("FIRE START GUN"): Dispatches an instantaneous zero-latency acoustic starter gun tone (1.2 kHz primary frequency) and flashes the camera flashlight strobe. The exact timestamp T0 is broadcast to all synchronized devices.
• False Start Recall Siren: In the event of an athlete twitch or premature departure, tap the red "FALSE START RECALL" button immediately. TrueLap sounds an alternating two-tone acoustic siren and transmits an ABORT message across all trackside devices.
''',
    ),
    ManualSection(
      title: '4. Photo-Finish Analysis & World Athletics Rule 164.2',
      category: 'Adjudication',
      icon: Icons.slow_motion_video,
      content: '''
• Frame Rate Capabilities: TrueLap captures video at 60 FPS, 120 FPS, or 240 FPS (hardware dependent).
• Torso Leading Edge Rule: In athletics (WA Rule 164.2), the finish order is determined solely by the moment an athlete's torso (chest/trunk) reaches the vertical plane of the finish line—NOT head, neck, arms, legs, or feet.
• Frame Stepping: Use the -1f and +1f buttons for single-frame precision (8.3 ms per frame at 120 FPS).
• Ultra-Slow Motion: Select the 0.1x playback speed chip to observe continuous motion during extreme close finishes.
• Draggable Hairline: Drag the red vertical hairline to align precisely with the track finish line mark.
• Marking Crossings: Align the hairline with the athlete's torso and tap "Mark Crossing" for their lane. TrueLap records the frame number and calculates the exact elapsed time down to 1/1000th of a second.
''',
    ),
    ManualSection(
      title: '5. Multi-Camera Replay & Linked Timelines',
      category: 'Video Evidence',
      icon: Icons.splitscreen,
      content: '''
• Camera A (Primary): Side in-line finish camera positioned directly along the vertical plane of the finish line.
• Camera B (Secondary): Frontal view positioned to identify participant chest bib numbers and face identity during close cluster finishes.
• Split-View Toggle: Tap the split-screen icon in the top AppBar to inspect both synchronized angles simultaneously.
• Timeline Navigation: Scrubbing the timeline or stepping frames in Camera A automatically positions Camera B at the exact matching physical timecode, adjusting for heterogeneous frame rates (120 FPS vs 60 FPS).
''',
    ),
    ManualSection(
      title: '6. Cryptographic Evidence Package & Referee Seal',
      category: 'Compliance & Audit',
      icon: Icons.verified,
      content: '''
• Evidence Packaging: When the judge completes lane crossing annotations, tapping "SUBMIT EVIDENCE TO REFEREE" packages the raw video hash, frame indices, athlete crossings, and judge observations.
• Cryptographic Seal: TrueLap computes a SHA-256 digital signature over the entire payload:
  SHA256(raceId + heatId + refereeId + rankings + timestamp)
• Audit Trails: The signed evidence package is stored immutably in Cloud Firestore `/official_results` and `/audit_logs`. Any post-race amendment requires referee authorization and increments the result version number.
''',
    ),
    ManualSection(
      title: '7. Stadium Scoreboard TV & Broadcast Mode',
      category: 'Public Display',
      icon: Icons.tv,
      content: '''
• Compatible with any Android TV, smart display, projector, or browser at 16:9 widescreen format.
• Live Clock: Real-time running timer calculated locally from T0 start time to guarantee smooth 60 FPS visual rendering without network lag.
• Podium Presentation: Highlights Gold (1st), Silver (2nd), and Bronze (3rd) medalists with official times and house/team affiliations.
• Official Verification Badge: Displays the green "OFFICIAL VERIFIED RESULT" banner once signed by the Chief Referee.
''',
    ),
    ManualSection(
      title: '8. Certificate Generation & Result Exports',
      category: 'Reports',
      icon: Icons.picture_as_pdf,
      content: '''
• PDF Certificates: Generates vector-quality participation and winner merit certificates directly from the Championship tab.
• Verification QR Code: Each certificate embeds a tamper-proof verification URL containing the athlete's bib, time, and referee signature hash.
• CSV / Excel Export: Results, split times, and house point tallies can be exported for school records or athletics federation archives.
''',
    ),
    ManualSection(
      title: '9. Hardware Integration Layer & Timing Gates',
      category: 'Hardware',
      icon: Icons.electrical_services,
      content: '''
• TrueLap includes an abstraction layer for:
  - ESP32 microcontrollers over BLE or Serial
  - Infrared photocell timing gates
  - Electronic start gun triggers
  - RFID transponder timing mats
• When physical hardware is connected, hardware trigger observations are merged with photo-finish frame evidence to provide dual-source validation.
''',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final filteredSections = _sections.where((section) {
      final query = _searchQuery.toLowerCase();
      return section.title.toLowerCase().contains(query) ||
          section.category.toLowerCase().contains(query) ||
          section.content.toLowerCase().contains(query);
    }).toList();

    return Scaffold(
      backgroundColor: TrueLapColors.darkBackground,
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('TrueLap Operator Manual & Rules'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search procedures, rules, or troubleshooting...',
                hintStyle: const TextStyle(color: TrueLapColors.textMuted, fontSize: 13),
                prefixIcon: const Icon(Icons.search, color: TrueLapColors.cyanAccent),
                filled: true,
                fillColor: TrueLapColors.darkCard,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: TrueLapColors.cardBorder),
                ),
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: filteredSections.isEmpty
          ? const Center(
              child: Text(
                'No manual entries match your search.',
                style: TextStyle(color: TrueLapColors.textMuted),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: filteredSections.length,
              itemBuilder: (context, index) {
                final section = filteredSections[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  color: TrueLapColors.darkCard,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: const BorderSide(color: TrueLapColors.cardBorder),
                  ),
                  child: ExpansionTile(
                    initiallyExpanded: index == 0,
                    leading: CircleAvatar(
                      backgroundColor: TrueLapColors.electricBlue.withOpacity(0.15),
                      child: Icon(section.icon, color: TrueLapColors.cyanAccent, size: 20),
                    ),
                    title: Text(
                      section.title,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white),
                    ),
                    subtitle: Text(
                      section.category,
                      style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 11),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                        child: Text(
                          section.content.trim(),
                          style: const TextStyle(
                            color: TrueLapColors.textWhite,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
      ),
    );
  }
}

class ManualSection {
  final String title;
  final String category;
  final IconData icon;
  final String content;

  const ManualSection({
    required this.title,
    required this.category,
    required this.icon,
    required this.content,
  });
}
