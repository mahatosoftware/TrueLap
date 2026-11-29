import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';
import 'package:truelap/features/camera_evidence/multi_camera_sync_engine.dart';
import 'package:truelap/features/camera_evidence/video_timestamp_config.dart';
import 'package:truelap/features/photo_finish/finish_line_workspace_screen.dart';

void main() {
  testWidgets('FinishLineWorkspaceScreen previews, configures, and records with timestamp overlay', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_ts_1',
      orgId: 'org_1',
      name: 'SportsTurf Championship',
      venue: 'Main Stadium',
      startDate: DateTime(2026, 11, 29),
      endDate: DateTime(2026, 11, 30),
    );
    const race = Race(
      id: 'race_ts_1',
      eventId: 'evt_ts_1',
      sportType: 'ATHLETICS',
      category: 'Senior',
      discipline: '100m Final',
      distanceMeters: 100,
    );
    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_ts_1',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 1, participantId: 'p1', participantName: 'Arjun', bibNumber: '101', teamName: 'Alpha'),
      ],
    );

    final cameraService = LiveCameraService();

    await tester.pumpWidget(
      MaterialApp(
        home: FinishLineWorkspaceScreen(
          event: event,
          race: race,
          heat: heat,
          cameraSyncEngine: MultiCameraSyncEngine(),
          liveCameraService: cameraService,
          startInLiveCameraMode: true,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Live timestamp preview is visible before recording
    expect(find.byKey(const Key('video_timestamp_live_overlay')), findsOneWidget);
    expect(find.textContaining('OVERLAY PREVIEW'), findsOneWidget);
    expect(find.textContaining('SportsTurf Championship'), findsOneWidget);

    // 2. Open timestamp settings sheet
    await tester.tap(find.byKey(const Key('btn_timestamp_settings')));
    await tester.pumpAndSettle();

    expect(find.text('Video Timestamp Burn-In Settings'), findsOneWidget);

    // Switch position to Bottom Right
    await tester.tap(find.byKey(const Key('chip_pos_bottomRight')));
    await tester.pumpAndSettle();
    expect(cameraService.timestampConfig.position, TimestampOverlayPosition.bottomRight);

    // Disable overlay and confirm preview disappears
    await tester.tap(find.byKey(const Key('switch_timestamp_overlay_enabled')));
    await tester.pumpAndSettle();
    expect(cameraService.timestampConfig.enabled, isFalse);

    // Re-enable overlay
    await tester.tap(find.byKey(const Key('switch_timestamp_overlay_enabled')));
    await tester.pumpAndSettle();
    expect(cameraService.timestampConfig.enabled, isTrue);

    // Toggle Burn Finish Line into Video switch
    expect(cameraService.timestampConfig.burnFinishLine, isTrue);
    await tester.ensureVisible(find.byKey(const Key('switch_burn_finish_line')));
    await tester.tap(find.byKey(const Key('switch_burn_finish_line')));
    await tester.pumpAndSettle();
    expect(cameraService.timestampConfig.burnFinishLine, isFalse);
    await tester.tap(find.byKey(const Key('switch_burn_finish_line')));
    await tester.pumpAndSettle();
    expect(cameraService.timestampConfig.burnFinishLine, isTrue);

    // Close settings sheet
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('video_timestamp_live_overlay')), findsOneWidget);

    // 3. Start recording and verify live recording duration & active burn-in indicator
    await tester.tap(find.byKey(const Key('btn_record_video')));
    await tester.pump(const Duration(milliseconds: 150));

    expect(cameraService.isRecording, isTrue);
    expect(find.textContaining('REC BURN-IN ACTIVE'), findsOneWidget);
    expect(find.textContaining('STOP REC ('), findsOneWidget);

    // 4. Stop recording cleanly
    await tester.tap(find.byKey(const Key('btn_record_video')));
    await tester.pumpAndSettle();
    expect(cameraService.isRecording, isFalse);
  });
}
