import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:truelap/core/theme/app_theme.dart';

class DeviceHubScreen extends StatelessWidget {
  final String sessionPin;
  final VoidCallback onProceedToStarter;

  const DeviceHubScreen({
    super.key,
    this.sessionPin = '482910',
    required this.onProceedToStarter,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TrueLapColors.darkBackground,
      appBar: AppBar(
        title: const Text('TrueLap Device Hub'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {},
          )
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // PIN & QR Enrollment Card
            Card(
              color: TrueLapColors.darkCard,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(8),
                      child: QrImageView(
                        data: 'truelap://enroll?pin=$sessionPin',
                        version: QrVersions.auto,
                        size: 110.0,
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SESSION JOIN PIN',
                            style: TextStyle(
                              color: TrueLapColors.textMuted,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            sessionPin,
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w900,
                              color: TrueLapColors.electricBlue,
                              letterSpacing: 4.0,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Scan QR with TrueLap camera or enter PIN on trackside devices.',
                            style: TextStyle(fontSize: 12, color: TrueLapColors.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            const Text(
              'CONNECTED DEVICES & READINESS (4/4)',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.0,
                color: TrueLapColors.textMuted,
              ),
            ),
            const SizedBox(height: 12),

            _buildDeviceStatusCard(
              title: 'Starter Phone (Pixel 8)',
              role: 'STARTER_DEVICE',
              icon: Icons.sports_score,
              battery: 94,
              syncErrorMs: 0.8,
              isReady: true,
            ),
            _buildDeviceStatusCard(
              title: 'Finish Line Camera (Galaxy S24)',
              role: 'FINISH_CAMERA (120 FPS)',
              icon: Icons.videocam,
              battery: 89,
              syncErrorMs: 1.1,
              isReady: true,
            ),
            _buildDeviceStatusCard(
              title: 'Judge Tablet Console (iPad Air)',
              role: 'JUDGE_CONSOLE',
              icon: Icons.gavel,
              battery: 91,
              syncErrorMs: 1.4,
              isReady: true,
            ),
            _buildDeviceStatusCard(
              title: 'Trackside Scoreboard (Android TV)',
              role: 'PUBLIC_SCOREBOARD',
              icon: Icons.tv,
              battery: 100,
              syncErrorMs: 0.9,
              isReady: true,
            ),

            const SizedBox(height: 24),
            ElevatedButton(
              key: const Key('btn_proceed_starter'),
              style: ElevatedButton.styleFrom(
                backgroundColor: TrueLapColors.emeraldVerified,
                padding: const EdgeInsets.symmetric(vertical: 18),
              ),
              onPressed: onProceedToStarter,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_outline, color: Colors.white),
                  SizedBox(width: 10),
                  Text(
                    'ALL DEVICES READY — OPEN STARTER CONSOLE',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceStatusCard({
    required String title,
    required String role,
    required IconData icon,
    required int battery,
    required double syncErrorMs,
    required bool isReady,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: TrueLapColors.electricBlue.withOpacity(0.15),
          child: Icon(icon, color: TrueLapColors.electricBlue),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(
          '$role • Battery: $battery% • Sync: ±${syncErrorMs}ms',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: TrueLapColors.emeraldVerified.withOpacity(0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Text(
            'LOCKED',
            style: TextStyle(
              color: TrueLapColors.emeraldVerified,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}
