import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/camera_evidence/camera_recording_service.dart';
import 'package:truelap/features/camera_evidence/multi_camera_sync_engine.dart';
import 'package:truelap/features/photo_finish/evidence_package.dart';
import 'package:truelap/features/photo_finish/finish_line_workspace_screen.dart';

void main() {
  testWidgets('FinishLineWorkspaceScreen interactive landscape adjudication workspace', (tester) async {
    // 1280x800 Landscape Tablet Viewport
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_1',
      orgId: 'org_1',
      name: 'Inter-School Championship 2026',
      venue: 'Main Track',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 1)),
    );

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
          bibNumber: '101',
          teamName: 'Green House',
        ),
        Lane(
          laneNumber: 4,
          participantId: 'p_2',
          participantName: 'Dev Patel',
          bibNumber: '102',
          teamName: 'Blue House',
        ),
      ],
    );

    final syncEngine = MultiCameraSyncEngine();
    syncEngine.registerCamera(const SynchronizedCameraStream(
      cameraId: 'cam_a',
      cameraName: 'Camera A (Side Finish)',
      perspective: CameraPerspective.finishLineSide,
      fps: 120,
      resolution: '1080p',
      localVideoPath: '/storage/cam_a.mp4',
      t0StartMicros: 0,
      clockOffsetMicros: 0,
      syncUncertaintyMillis: 0.8,
    ));

    syncEngine.registerCamera(const SynchronizedCameraStream(
      cameraId: 'cam_b',
      cameraName: 'Camera B (Frontal)',
      perspective: CameraPerspective.finishLineFrontal,
      fps: 60,
      resolution: '1080p',
      localVideoPath: '/storage/cam_b.mp4',
      t0StartMicros: 0,
      clockOffsetMicros: 500,
      syncUncertaintyMillis: 1.2,
    ));

    EvidencePackage? submittedEvidence;

    await tester.pumpWidget(
      MaterialApp(
        home: FinishLineWorkspaceScreen(
          event: event,
          race: race,
          heat: heat,
          cameraSyncEngine: syncEngine,
          startInLiveCameraMode: false,
          onAdjudicationSubmitted: (evidence) {
            submittedEvidence = evidence;
          },
        ),
      ),
    );

    // Initial assertions
    expect(find.textContaining('TIMECODE:'), findsOneWidget);
    expect(find.textContaining('±1.2ms'), findsOneWidget);

    // 1. Frame stepping: Tap +1 frame
    await tester.tap(find.byKey(const Key('btn_step_fwd_1')));
    await tester.pump();
    expect(find.text('#1371'), findsOneWidget);

    // 2. Tap 0.1x speed chip
    await tester.tap(find.text('0.1x'));
    await tester.pump();

    // 3. Toggle multi-camera split view
    await tester.tap(find.byKey(const Key('btn_toggle_split')));
    await tester.pump();
    expect(find.textContaining('Camera B: Frontal Bib View'), findsOneWidget);

    // 4. Mark crossing for Lane 3
    await tester.tap(find.byKey(const Key('btn_mark_lane_3')));
    await tester.pump();
    expect(find.textContaining('f#1371'), findsOneWidget);

    // 5. Submit evidence to referee
    await tester.tap(find.byKey(const Key('btn_seal_and_submit')));
    await tester.pump();

    expect(submittedEvidence, isNotNull);
    expect(submittedEvidence!.raceId, equals('race_1'));
    expect(submittedEvidence!.annotatedCrossings.first.laneNumber, equals(3));
    expect(submittedEvidence!.evidencePackageHash.length, equals(64)); // Valid SHA-256 seal
  });

  testWidgets('FinishLineWorkspaceScreen supports AI Torso and IR Gate automated adjudication with 1-tap accept and frame nudging', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_1',
      orgId: 'org_1',
      name: 'Inter-School Championship 2026',
      venue: 'Main Track',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 1)),
    );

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
          bibNumber: '101',
          teamName: 'Green House',
        ),
        Lane(
          laneNumber: 4,
          participantId: 'p_2',
          participantName: 'Dev Patel',
          bibNumber: '102',
          teamName: 'Blue House',
        ),
      ],
    );

    final syncEngine = MultiCameraSyncEngine();
    syncEngine.registerCamera(const SynchronizedCameraStream(
      cameraId: 'cam_a',
      cameraName: 'Camera A (Side Finish)',
      perspective: CameraPerspective.finishLineSide,
      fps: 120,
      resolution: '1080p',
      localVideoPath: '/storage/cam_a.mp4',
      t0StartMicros: 0,
      clockOffsetMicros: 0,
      syncUncertaintyMillis: 0.8,
    ));

    EvidencePackage? submittedEvidence;

    await tester.pumpWidget(
      MaterialApp(
        home: FinishLineWorkspaceScreen(
          event: event,
          race: race,
          heat: heat,
          cameraSyncEngine: syncEngine,
          startInLiveCameraMode: false,
          onAdjudicationSubmitted: (evidence) {
            submittedEvidence = evidence;
          },
        ),
      ),
    );

    // 1. Verify Auto-Adjudication toolbar buttons exist
    expect(find.byKey(const Key('btn_auto_adjudicate_ai')), findsOneWidget);
    expect(find.byKey(const Key('btn_auto_adjudicate_hardware')), findsOneWidget);
    expect(find.byKey(const Key('btn_accept_all_auto')), findsOneWidget);

    // 2. Trigger AI Torso Auto-Detection
    await tester.ensureVisible(find.byKey(const Key('btn_auto_adjudicate_ai')));
    await tester.tap(find.byKey(const Key('btn_auto_adjudicate_ai')));
    await tester.pumpAndSettle();

    // Verify AI detected status with OpenCV + ONNX YOLOX + ByteTrack + MediaPipe stack and close finish flags
    expect(find.textContaining('OpenCV • ONNX YOLOX • ByteTrack • MediaPipe'), findsOneWidget);
    expect(find.textContaining('CLOSE (<10ms)'), findsNWidgets(2));

    // 3. Nudge Lane 3 by +1 frame
    await tester.tap(find.byKey(const Key('btn_nudge_lane_3_plus')));
    await tester.pump();

    // 4. Trigger 1-Tap Accept All Auto-Marks
    await tester.ensureVisible(find.byKey(const Key('btn_accept_all_auto')));
    await tester.tap(find.byKey(const Key('btn_accept_all_auto')));
    await tester.pump();

    // 5. Submit and verify evidence package reflects auto-adjudicated markings
    await tester.tap(find.byKey(const Key('btn_seal_and_submit')));
    await tester.pump();

    expect(submittedEvidence, isNotNull);
    expect(submittedEvidence!.annotatedCrossings.length, equals(2));
    expect(submittedEvidence!.adjudicationOutcome, equals(AdjudicationOutcome.closeFinishResolved));
  });

  testWidgets('FinishLineWorkspaceScreen on compact phone viewport does not overflow', (tester) async {
    tester.view.physicalSize = const Size(800, 390); // Mobile landscape
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_1',
      orgId: 'org_1',
      name: 'Inter-School Championship 2026',
      venue: 'Main Track',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 1)),
    );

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
          participantName: 'Aryan Sharma With A Really Long Name That Might Overflow',
          bibNumber: '101',
          teamName: 'Green House Athletics Academy Elite Team',
        ),
        Lane(
          laneNumber: 4,
          participantId: 'p_2',
          participantName: 'Dev Patel',
          bibNumber: '102',
          teamName: 'Blue House',
        ),
      ],
    );

    final syncEngine = MultiCameraSyncEngine();
    syncEngine.registerCamera(const SynchronizedCameraStream(
      cameraId: 'cam_a',
      cameraName: 'Camera A (Side Finish)',
      perspective: CameraPerspective.finishLineSide,
      fps: 120,
      resolution: '1080p',
      localVideoPath: '/storage/cam_a.mp4',
      t0StartMicros: 0,
      clockOffsetMicros: 0,
      syncUncertaintyMillis: 0.8,
    ));

    await tester.pumpWidget(
      MaterialApp(
        home: FinishLineWorkspaceScreen(
          event: event,
          race: race,
          heat: heat,
          cameraSyncEngine: syncEngine,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );

    await tester.pumpAndSettle();
  });

  testWidgets('FinishLineWorkspaceScreen toggles Live Camera mode, camera HUD and controls', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_1',
      orgId: 'org_1',
      name: 'Inter-School Championship 2026',
      venue: 'Main Track',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 1)),
    );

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
          bibNumber: '101',
          teamName: 'Green House',
        ),
      ],
    );

    final syncEngine = MultiCameraSyncEngine();

    await tester.pumpWidget(
      MaterialApp(
        home: FinishLineWorkspaceScreen(
          event: event,
          race: race,
          heat: heat,
          cameraSyncEngine: syncEngine,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify Live Camera elements are visible by default
    expect(find.textContaining('LIVE CAMERA:'), findsOneWidget);
    expect(find.byKey(const Key('btn_capture_finish_frame')), findsOneWidget);

    // Tap Capture Finish Burst
    await tester.tap(find.byKey(const Key('btn_capture_finish_frame')));
    await tester.pumpAndSettle();

    // After capture, shows timecode and Live Camera return button
    expect(find.textContaining('TIMECODE:'), findsOneWidget);
    expect(find.byKey(const Key('btn_back_to_live_cam')), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_back_to_live_cam')));
    await tester.pumpAndSettle();

    expect(find.textContaining('LIVE CAMERA:'), findsOneWidget);
  });

  testWidgets('FinishLineWorkspaceScreen opens directly in Automatic Mode when autoAdjudicateOnOpen is true', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_1',
      orgId: 'org_1',
      name: 'Inter-School Championship 2026',
      venue: 'Main Track',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 1)),
    );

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
          bibNumber: '101',
          teamName: 'Green House',
        ),
      ],
    );

    final syncEngine = MultiCameraSyncEngine();

    // Pump widget with autoAdjudicateOnOpen: true
    await tester.pumpWidget(
      MaterialApp(
        home: FinishLineWorkspaceScreen(
          event: event,
          race: race,
          heat: heat,
          cameraSyncEngine: syncEngine,
          autoAdjudicateOnOpen: true,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Should open directly in Automatic mode with AI detection active
    expect(find.textContaining('MODE: AUTO'), findsOneWidget);
    expect(find.textContaining('OpenCV • ONNX YOLOX • ByteTrack • MediaPipe'), findsOneWidget);

    // Toggle back to Manual mode via AppBar badge
    await tester.tap(find.byKey(const Key('btn_toggle_auto_mode')));
    await tester.pumpAndSettle();

    expect(find.textContaining('MODE: MANUAL'), findsOneWidget);
    expect(find.textContaining('Manual Mode: Ready'), findsOneWidget);

    // Toggle back to Automatic mode via toolbar segment button
    await tester.tap(find.byKey(const Key('btn_mode_auto')));
    await tester.pumpAndSettle();

    expect(find.textContaining('MODE: AUTO'), findsOneWidget);
  });

  testWidgets('FinishLineWorkspaceScreen automatically ranks 1st, 2nd, 3rd with crossing seconds', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_rank',
      orgId: 'org_1',
      name: 'Ranking Test Meet',
      venue: 'Main Track',
      startDate: DateTime(2026, 11, 29),
      endDate: DateTime(2026, 11, 30),
    );
    const race = Race(
      id: 'race_rank',
      eventId: 'evt_rank',
      sportType: 'ATHLETICS',
      category: 'Open',
      discipline: '100m',
      distanceMeters: 100,
    );
    const heat = Heat(
      id: 'heat_1',
      raceId: 'race_rank',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 1, participantId: 'p1', participantName: 'Runner One', bibNumber: '101', teamName: 'A'),
        Lane(laneNumber: 2, participantId: 'p2', participantName: 'Runner Two', bibNumber: '102', teamName: 'B'),
        Lane(laneNumber: 3, participantId: 'p3', participantName: 'Runner Three', bibNumber: '103', teamName: 'C'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: FinishLineWorkspaceScreen(
          event: event,
          race: race,
          heat: heat,
          cameraSyncEngine: MultiCameraSyncEngine(),
          autoAdjudicateOnOpen: true,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Podium banner should show 1st, 2nd, and 3rd with crossing seconds
    expect(find.byKey(const Key('provisional_winner_banner')), findsOneWidget);
    expect(find.textContaining('1st:'), findsAtLeastNWidgets(1));
    expect(find.textContaining('2nd:'), findsAtLeastNWidgets(1));
    expect(find.textContaining('3rd:'), findsAtLeastNWidgets(1));

    // Toggle Order: Rank -> Order: Lane
    expect(find.text('Order: Rank'), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_toggle_sort_by_rank')));
    await tester.pumpAndSettle();
    expect(find.text('Order: Lane'), findsOneWidget);
  });

  testWidgets('FinishLineWorkspaceScreen updates active race and heat when Starter broadcasts selection', (tester) async {
    tester.view.physicalSize = const Size(1024, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final event = Event(
      id: 'evt_1',
      orgId: 'org_1',
      name: 'District Meet 2026',
      venue: 'Main Track',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 1)),
    );

    const heat1 = Heat(
      id: 'heat_1',
      raceId: 'race_1',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 1, participantId: 'p1', participantName: 'Aryan', bibNumber: '101', teamName: 'Alpha'),
      ],
    );
    const race1 = Race(
      id: 'race_1',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Boys U-16',
      discipline: '100m',
      distanceMeters: 100,
    );

    const heat2 = Heat(
      id: 'heat_2',
      raceId: 'race_2',
      heatNumber: 2,
      lanes: [
        Lane(laneNumber: 2, participantId: 'p2', participantName: 'Meera', bibNumber: '205', teamName: 'Beta'),
      ],
    );
    const race2 = Race(
      id: 'race_2',
      eventId: 'evt_1',
      sportType: 'ATHLETICS',
      category: 'Girls U-18',
      discipline: '200m',
      distanceMeters: 200,
    );

    final activeRaceController = StreamController<Map<String, dynamic>?>.broadcast();
    addTearDown(activeRaceController.close);

    Race? changedRace;
    Heat? changedHeat;

    await tester.pumpWidget(
      MaterialApp(
        home: FinishLineWorkspaceScreen(
          event: event,
          race: race1,
          heat: heat1,
          availableRaces: const [race1, race2],
          availableHeats: const [heat1, heat2],
          activeRaceSelectionStream: activeRaceController.stream,
          onActiveRaceChanged: (r, h) {
            changedRace = r;
            changedHeat = h;
          },
          cameraSyncEngine: MultiCameraSyncEngine(),
          startInLiveCameraMode: false,
          onAdjudicationSubmitted: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Boys U-16 100m — Heat 1 Adjudication'), findsOneWidget);

    activeRaceController.add({
      'raceId': 'race_2',
      'heatId': 'heat_2',
      'updatedAt': DateTime.now().toIso8601String(),
    });
    await tester.pumpAndSettle();

    expect(changedRace?.id, 'race_2');
    expect(changedHeat?.id, 'heat_2');
    expect(find.text('Girls U-18 200m — Heat 2 Adjudication'), findsOneWidget);
  });
}
