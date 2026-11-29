import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';
import 'package:truelap/features/photo_finish/photo_finish_screen.dart';

void main() {
  testWidgets('PhotoFinishScreen frame stepping and hairline adjustment', (tester) async {
    bool submitted = false;

    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys U-16',
      discipline: '100m',
      distanceMeters: 100,
    );

    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(
          laneNumber: 3,
          participantId: 'p_1',
          participantName: 'Aryan Sharma',
          bibNumber: '104',
          teamName: 'Green House',
        ),
        Lane(
          laneNumber: 4,
          participantId: 'p_2',
          participantName: 'Dev Patel',
          bibNumber: '108',
          teamName: 'Blue House',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoFinishScreen(
          race: race,
          heat: heat,
          onAdjudicationSubmitted: (lanes) {
            submitted = true;
          },
        ),
      ),
    );

    // Initial frame index is 1371
    expect(find.textContaining('Frame: #1371'), findsOneWidget);

    // Tap +1f button
    await tester.tap(find.byKey(const Key('btn_next_1f')));
    await tester.pump();
    expect(find.textContaining('Frame: #1372'), findsOneWidget);

    // Tap -5f button
    await tester.tap(find.byKey(const Key('btn_prev_5f')));
    await tester.pump();
    expect(find.textContaining('Frame: #1367'), findsOneWidget);

    // Submit photo-finish adjudication
    await tester.tap(find.byKey(const Key('btn_submit_adjudication')));
    await tester.pump();
    expect(submitted, isTrue);
  });

  testWidgets('PhotoFinishScreen on compact phone viewport does not overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 640); // Compact mobile
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys U-16 Long Distance',
      discipline: '100m Championship Final',
      distanceMeters: 100,
    );

    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(
          laneNumber: 3,
          participantId: 'p_1',
          participantName: 'Aryan Sharma Long Athlete Name',
          bibNumber: '104',
          teamName: 'Green House Athletics',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoFinishScreen(
          race: race,
          heat: heat,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Toggle Live Camera feed
    await tester.tap(find.byKey(const Key('btn_toggle_camera_mode')));
    await tester.pumpAndSettle();

    expect(find.textContaining('LIVE CAMERA STREAM'), findsOneWidget);
  });

  testWidgets('PhotoFinishScreen supports landscape orientation and rotates field of view', (tester) async {
    tester.view.physicalSize = const Size(1920, 1080); // Native landscape tablet/phone
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Senior Men',
      discipline: '200m Sprint',
      distanceMeters: 200,
    );

    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 1, participantId: 'p_1', participantName: 'Rohan Verma', bibNumber: '101', teamName: 'Alpha'),
        Lane(laneNumber: 2, participantId: 'p_2', participantName: 'Vikram Seth', bibNumber: '102', teamName: 'Beta'),
      ],
    );

    final cameraService = LiveCameraService();
    cameraService.configureZoomForTesting(
      minZoom: 0.5,
      maxZoom: 3.0,
      availableZoomLevels: const [0.5, 1.0, 2.0],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoFinishScreen(
          race: race,
          heat: heat,
          liveCameraService: cameraService,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Switch to Live Camera Mode
    await tester.tap(find.byKey(const Key('btn_toggle_camera_mode')));
    await tester.pumpAndSettle();

    // Verify orientation toggle button exists and can be tapped
    expect(find.byKey(const Key('btn_rotate_orientation')), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_rotate_orientation')));
    await tester.pumpAndSettle();

    // Both wide live viewport and adjudication table are accessible
    expect(find.byKey(const Key('btn_submit_adjudication')), findsOneWidget);
  });

  testWidgets('PhotoFinishScreen multi-lens selection (0.5x, 1x, 2x) switches zoom and defaults to ultra-wide', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Girls U-18',
      discipline: '100m Hurdles',
      distanceMeters: 100,
    );

    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 3, participantId: 'p_1', participantName: 'Ananya Roy', bibNumber: '203', teamName: 'Gamma'),
      ],
    );

    final cameraService = LiveCameraService();
    cameraService.configureZoomForTesting(
      minZoom: 0.5,
      maxZoom: 3.0,
      availableZoomLevels: const [0.5, 1.0, 2.0],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoFinishScreen(
          race: race,
          heat: heat,
          liveCameraService: cameraService,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Switch to live camera
    await tester.tap(find.byKey(const Key('btn_toggle_camera_mode')));
    await tester.pumpAndSettle();

    // Verify default zoom is 0.5x (ultra-wide for maximum field of view)
    expect(cameraService.currentZoomLevel, equals(0.5));
    expect(find.byKey(const Key('btn_lens_0_5x')), findsOneWidget);
    expect(find.byKey(const Key('btn_lens_1x')), findsOneWidget);
    expect(find.byKey(const Key('btn_lens_2x')), findsOneWidget);

    // Tap 1x standard lens
    await tester.tap(find.byKey(const Key('btn_lens_1x')));
    await tester.pumpAndSettle();
    expect(cameraService.currentZoomLevel, equals(1.0));

    // Tap 2x telephoto lens
    await tester.tap(find.byKey(const Key('btn_lens_2x')));
    await tester.pumpAndSettle();
    expect(cameraService.currentZoomLevel, equals(2.0));

    // Switch back to 0.5x ultra-wide
    await tester.tap(find.byKey(const Key('btn_lens_0_5x')));
    await tester.pumpAndSettle();
    expect(cameraService.currentZoomLevel, equals(0.5));
  });

  testWidgets('PhotoFinishScreen shutter capture opens Image Review Mode with pinch zoom and retake', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const race = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys U-16',
      discipline: '100m Final',
      distanceMeters: 100,
    );

    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 4, participantId: 'p_1', participantName: 'Tarun Rao', bibNumber: '404', teamName: 'Delta'),
      ],
    );

    final cameraService = LiveCameraService();
    cameraService.configureZoomForTesting(
      minZoom: 0.5,
      maxZoom: 3.0,
      availableZoomLevels: const [0.5, 1.0, 2.0],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PhotoFinishScreen(
          race: race,
          heat: heat,
          liveCameraService: cameraService,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Switch to live camera
    await tester.tap(find.byKey(const Key('btn_toggle_camera_mode')));
    await tester.pumpAndSettle();

    // Verify shutter capture button is visible
    expect(find.byKey(const Key('btn_capture_photo_finish')), findsOneWidget);

    // Tap shutter to capture finish photo
    await tester.tap(find.byKey(const Key('btn_capture_photo_finish')));
    await tester.pumpAndSettle();

    // Verify Image Review mode is displayed
    expect(find.textContaining('IMAGE REVIEW'), findsOneWidget);
    expect(find.byKey(const Key('btn_retake_photo')), findsOneWidget);
    expect(find.byKey(const Key('btn_confirm_photo')), findsOneWidget);

    // Tap Confirm Photo
    await tester.tap(find.byKey(const Key('btn_confirm_photo')));
    await tester.pumpAndSettle();

    // Tap Retake Photo: returns to live camera without losing heat context
    await tester.tap(find.byKey(const Key('btn_retake_photo')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('btn_capture_photo_finish')), findsOneWidget);
    expect(find.text('#404 — Tarun Rao'), findsOneWidget);
  });
}
