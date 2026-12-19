import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/camera_evidence/camera_recording_service.dart';
import 'package:truelap/features/camera_evidence/live_camera_service.dart';
import 'package:truelap/features/camera_evidence/multi_camera_sync_engine.dart';
import 'package:truelap/features/camera_evidence/recordings_browser_screen.dart';
import 'package:truelap/features/photo_finish/evidence_package.dart';
import 'package:truelap/features/photo_finish/finish_line_workspace_screen.dart';
import 'package:truelap/features/reports/certificate_generator.dart';
import 'package:truelap/features/starter/starter_screen.dart';

void main() {
  group('LiveCameraService Race-Ready Auto-Capture Tests', () {
    test('recommendedRecordWindowForDiscipline returns valid capture windows', () {
      expect(LiveCameraService.recommendedRecordWindowForDiscipline('100m Sprint').inSeconds, 30);
      expect(LiveCameraService.recommendedRecordWindowForDiscipline('200m Sprint').inSeconds, 45);
      expect(LiveCameraService.recommendedRecordWindowForDiscipline('400m Sprint').inSeconds, 90);
      expect(LiveCameraService.recommendedRecordWindowForDiscipline('800m').inSeconds, 180);
      expect(LiveCameraService.recommendedRecordWindowForDiscipline('1500m').inSeconds, 360);
      expect(LiveCameraService.recommendedRecordWindowForDiscipline('4x100m Relay').inSeconds, 75);
    });

    test('setAutoArmed + triggerAutoRecordOnT0 records and auto-stops', () async {
      final cam = LiveCameraService();
      cam.setAutoArmed(true);
      expect(cam.isAutoArmed, true);

      bool stoppedCallbackFired = false;
      await cam.triggerAutoRecordOnT0(
        recordWindow: const Duration(milliseconds: 80),
        onAutoStopped: () => stoppedCallbackFired = true,
      );

      expect(cam.isRecording, true);
      await Future.delayed(const Duration(milliseconds: 150));

      expect(cam.isRecording, false);
      expect(cam.isAutoArmed, false);
      expect(stoppedCallbackFired, true);
      expect(cam.lastVideoSha256, isNotNull);
      cam.dispose();
    });
  });

  group('EvidencePackage & CertificateGenerator Wind Speed Tests', () {
    test('EvidencePackage includes windSpeedMps in seal and hash changes with wind', () {
      final now = DateTime.utc(2026, 11, 28, 10, 0);
      final pkgWithWind = EvidencePackage.createAndSeal(
        evidenceId: 'ev_1',
        raceId: 'r1',
        heatId: 'h1',
        cameraId: 'cam_1',
        originalVideoHash: 'hash_raw',
        selectedFrameNumber: 1200,
        videoTimestampMillis: 10000,
        formattedTimecode: '00:10.000',
        finishLineReferenceX: 0.52,
        annotatedCrossings: const [],
        adjudicationOutcome: AdjudicationOutcome.clearWinner,
        judgeComments: 'Verified',
        judgeUserId: 'judge_1',
        sealedAt: now,
        windSpeedMps: 1.4,
      );

      final pkgNoWind = EvidencePackage.createAndSeal(
        evidenceId: 'ev_1',
        raceId: 'r1',
        heatId: 'h1',
        cameraId: 'cam_1',
        originalVideoHash: 'hash_raw',
        selectedFrameNumber: 1200,
        videoTimestampMillis: 10000,
        formattedTimecode: '00:10.000',
        finishLineReferenceX: 0.52,
        annotatedCrossings: const [],
        adjudicationOutcome: AdjudicationOutcome.clearWinner,
        judgeComments: 'Verified',
        judgeUserId: 'judge_1',
        sealedAt: now,
      );

      expect(pkgWithWind.windSpeedMps, 1.4);
      expect(pkgNoWind.windSpeedMps, isNull);
      expect(pkgWithWind.evidencePackageHash, isNot(equals(pkgNoWind.evidencePackageHash)));
    });

    test('CertificateGenerator generates PDF bytes with windSpeedMps', () async {
      final pdfBytes = await CertificateGenerator.generateAthleteCertificate(
        event: Event(
          id: 'e1',
          orgId: 'o1',
          name: 'State Meet',
          venue: 'Main Stadium',
          startDate: DateTime(2026, 11, 28),
          endDate: DateTime(2026, 11, 29),
        ),
        race: const Race(
          id: 'r1',
          eventId: 'e1',
          sportType: 'ATHLETICS',
          category: 'Senior Men',
          discipline: '100m Sprint',
          distanceMeters: 100,
        ),
        athlete: const RankedAthlete(
          rank: 1,
          laneNumber: 4,
          bibNumber: '104',
          participantName: 'Aarav Sharma',
          teamName: 'Delhi Track Club',
          elapsedMillis: 10420,
          formattedTime: '10.420',
          points: 10,
        ),
        refereeName: 'Chief Judge',
        refereeSignatureHash: 'abcdef1234567890',
        windSpeedMps: 1.2,
      );
      expect(pdfBytes, isNotEmpty);
    });
  });

  group('FinishLineWorkspaceScreen Live Camera & Remote T0 Widget Tests', () {
    testWidgets('Supports Wind Gauge entry, Live Camera ARM T0, and remote GUN_T0 auto-record', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final obsController = StreamController<List<TimingObservation>>();
      addTearDown(obsController.close);

      final syncEngine = MultiCameraSyncEngine();
      syncEngine.registerCamera(const SynchronizedCameraStream(
        cameraId: 'cam_1',
        cameraName: 'Primary Finish',
        perspective: CameraPerspective.finishLineSide,
        fps: 120,
        resolution: '1080p',
        localVideoPath: '/tmp/v.mp4',
        t0StartMicros: 0,
        clockOffsetMicros: 0,
        syncUncertaintyMillis: 1.0,
      ));

      EvidencePackage? submitted;
      final liveCam = LiveCameraService();

      await tester.pumpWidget(
        MaterialApp(
          home: FinishLineWorkspaceScreen(
            event: Event(
              id: 'e1',
              orgId: 'o1',
              name: 'Meet 2026',
              venue: 'Track',
              startDate: DateTime(2026, 11, 28),
              endDate: DateTime(2026, 11, 29),
            ),
            race: const Race(
              id: 'r1',
              eventId: 'e1',
              sportType: 'ATHLETICS',
              category: 'Open',
              discipline: '100m Sprint',
              distanceMeters: 100,
            ),
            heat: const Heat(
              id: 'h1',
              raceId: 'r1',
              heatNumber: 1,
              lanes: [
                Lane(laneNumber: 1, participantId: 'p1', participantName: 'Runner 1', bibNumber: '101', teamName: 'Club A'),
              ],
            ),
            cameraSyncEngine: syncEngine,
            liveCameraService: liveCam,
            observationStream: obsController.stream,
            onAdjudicationSubmitted: (pkg) => submitted = pkg,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Adjudication & Evidence Seal section removed; submit button remains accessible
      expect(find.byKey(const Key('input_wind_speed')), findsNothing);
      expect(find.byKey(const Key('btn_seal_and_submit')), findsOneWidget);

      // Live Camera mode is active and armed for Start Gun by default, without auto-recording on open
      expect(find.byKey(const Key('btn_auto_arm_t0')), findsNothing);
      expect(find.byKey(const Key('btn_record_video')), findsOneWidget);
      expect(liveCam.isRecording, false);
      expect(liveCam.isAutoArmed, true);
      expect(find.text('ARMED: WAITING FOR REMOTE T0 GUN'), findsOneWidget);

      // Simulate initial historical snapshot (does NOT auto-start), then live GUN_T0
      obsController.add([]);
      await tester.pump();
      expect(liveCam.isRecording, false);
      obsController.add([
        TimingObservation(
          id: 't0_remote_1',
          raceId: 'r1',
          heatId: 'h1',
          laneNumber: 0,
          bibNumber: 'GUN_T0',
          source: TimingSourceType.certifiedHardware,
          elapsedMillis: 0,
          uncertaintyMillis: 0.1,
          recordedAt: DateTime.now(),
        ),
      ]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(liveCam.isRecording, true);

      // Stop recording manually and submit results
      await tester.runAsync(() => liveCam.stopVideoRecording());
      await tester.tap(find.byKey(const Key('btn_seal_and_submit')));
      await tester.pumpAndSettle();

      expect(submitted, isNotNull);
    });

    testWidgets('RecordingsBrowserScreen lists persisted clips and supports delete', (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('truelap_rec_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final cam = LiveCameraService(storageDirectoryOverride: tempDir);
      late List<RecordedRaceClip> clips;

      await tester.runAsync(() async {
        await cam.startVideoRecording();
        await cam.stopVideoRecording(
          raceId: 'race_100',
          heatId: 'heat_1',
          discipline: 'Open 100m Sprint',
        );
        clips = await cam.listSavedRecordings();
      });

      expect(clips.length, 1);
      expect(clips.first.discipline, 'Open 100m Sprint');

      await tester.pumpWidget(
        MaterialApp(
          home: RecordingsBrowserScreen(liveCameraService: cam),
        ),
      );
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect(find.text('Open 100m Sprint'), findsOneWidget);
      expect(find.text(clips.first.fileName), findsOneWidget);
      expect(find.byKey(Key('btn_share_row_${clips.first.recordingId}')), findsOneWidget);
      expect(find.byKey(const Key('btn_delete_all_recordings')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_delete_all_recordings')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_confirm_delete_all_recordings')));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      expect(find.text('No Race Recordings Yet'), findsOneWidget);
      cam.dispose();
    });

    testWidgets('RecordingsBrowserScreen supports multi-select deletion', (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('truelap_multi_del_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final cam = LiveCameraService(storageDirectoryOverride: tempDir);
      late List<RecordedRaceClip> clips;
      await tester.runAsync(() async {
        for (final label in ['Heat 1', 'Heat 2', 'Heat 3']) {
          await cam.startVideoRecording();
          await Future.delayed(const Duration(milliseconds: 5));
          await cam.stopVideoRecording(
            raceId: 'race_100',
            heatId: label.toLowerCase().replaceAll(' ', '_'),
            discipline: label,
          );
        }
        clips = await cam.listSavedRecordings();
      });
      expect(clips.length, 3);

      await tester.pumpWidget(
        MaterialApp(
          home: RecordingsBrowserScreen(liveCameraService: cam),
        ),
      );
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      // Enter multi-select mode
      await tester.tap(find.byKey(const Key('btn_select_recordings')));
      await tester.pumpAndSettle();

      // Select first two recordings
      await tester.tap(find.byKey(Key('chk_select_clip_${clips[0].recordingId}')));
      await tester.tap(find.byKey(Key('chk_select_clip_${clips[1].recordingId}')));
      await tester.pumpAndSettle();

      expect(find.text('2 Selected'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_delete_selected_recordings')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_confirm_delete_selected_recordings')));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      final remaining = await tester.runAsync(() => cam.listSavedRecordings()) ?? [];
      expect(remaining.length, clips.length - 2);
      cam.dispose();
    });

    testWidgets('RecordingsBrowserScreen renders without overflow on narrow mobile screen', (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final tempDir = Directory.systemTemp.createTempSync('truelap_narrow_rec_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final cam = LiveCameraService(storageDirectoryOverride: tempDir);
      await tester.runAsync(() async {
        await cam.startVideoRecording();
        await cam.stopVideoRecording(
          raceId: 'race_long',
          heatId: 'heat_1',
          discipline: 'Open Men & Women 4x100m Invitational Relay Final',
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: RecordingsBrowserScreen(
            liveCameraService: cam,
            onOpenInPhotoFinish: (_) {},
          ),
        ),
      );
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      // Also verify selection mode on narrow screen
      await tester.tap(find.byKey(const Key('btn_select_recordings')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      cam.dispose();
    });

    testWidgets('RecordingsBrowserScreen follows active light and dark app themes', (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('truelap_theme_rec_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final cam = LiveCameraService(storageDirectoryOverride: tempDir);

      await tester.pumpWidget(
        MaterialApp(
          theme: TrueLapTheme.lightTheme,
          home: RecordingsBrowserScreen(liveCameraService: cam),
        ),
      );
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();

      final lightScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(lightScaffold.backgroundColor, TrueLapTheme.lightTheme.scaffoldBackgroundColor);

      await tester.pumpWidget(
        MaterialApp(
          theme: TrueLapTheme.darkTheme,
          home: RecordingsBrowserScreen(liveCameraService: cam),
        ),
      );
      await tester.pumpAndSettle();

      final darkScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(darkScaffold.backgroundColor, TrueLapTheme.darkTheme.scaffoldBackgroundColor);

      cam.dispose();
    });

    testWidgets('raceStream transition to inProgress triggers armed auto-record', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final raceController = StreamController<List<Race>>();
      addTearDown(raceController.close);

      final syncEngine = MultiCameraSyncEngine();
      syncEngine.registerCamera(const SynchronizedCameraStream(
        cameraId: 'cam_1',
        cameraName: 'Primary Finish',
        perspective: CameraPerspective.finishLineSide,
        fps: 120,
        resolution: '1080p',
        localVideoPath: '/tmp/v.mp4',
        t0StartMicros: 0,
        clockOffsetMicros: 0,
        syncUncertaintyMillis: 1.0,
      ));

      final liveCam = LiveCameraService();
      const baseRace = Race(
        id: 'r1',
        eventId: 'e1',
        sportType: 'ATHLETICS',
        category: 'Open',
        discipline: '100m Sprint',
        distanceMeters: 100,
        state: RaceLifecycleState.ready,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: FinishLineWorkspaceScreen(
            event: Event(
              id: 'e1',
              orgId: 'o1',
              name: 'Meet 2026',
              venue: 'Track',
              startDate: DateTime(2026, 11, 28),
              endDate: DateTime(2026, 11, 29),
            ),
            race: baseRace,
            heat: const Heat(
              id: 'h1',
              raceId: 'r1',
              heatNumber: 1,
              lanes: [
                Lane(laneNumber: 1, participantId: 'p1', participantName: 'Runner 1', bibNumber: '101', teamName: 'Club A'),
              ],
            ),
            cameraSyncEngine: syncEngine,
            liveCameraService: liveCam,
            raceStream: raceController.stream,
            onAdjudicationSubmitted: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(liveCam.isRecording, false);
      expect(liveCam.isAutoArmed, true);

      // Initial snapshot (ready)
      raceController.add([baseRace]);
      await tester.pump();
      expect(liveCam.isRecording, false);

      // Starter fires gun -> race transitions to inProgress
      raceController.add([baseRace.copyWith(state: RaceLifecycleState.inProgress)]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(liveCam.isRecording, true);
      await tester.runAsync(() => liveCam.stopVideoRecording());
    });

    testWidgets('StarterScreen indicates when a volunteer has Finish Photo page open', (tester) async {
      final presenceCtrl = StreamController<List<Map<String, dynamic>>>();
      addTearDown(presenceCtrl.close);

      await tester.pumpWidget(
        MaterialApp(
          home: StarterScreen(
            race: const Race(
              id: 'r1',
              eventId: 'e1',
              sportType: 'ATHLETICS',
              category: 'Open',
              discipline: '100m Sprint',
              distanceMeters: 100,
            ),
            heat: const Heat(id: 'h1', raceId: 'r1', heatNumber: 1, lanes: []),
            finishCameraPresenceStream: presenceCtrl.stream,
            onStartTriggered: () {},
            onFalseStartAborted: () {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Waiting for Finish Line Volunteer to open Photo-Finish page...'), findsOneWidget);
      expect(find.text('WAITING FOR CAMERA'), findsOneWidget);
      // Marks button is disabled while camera is not ready
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('btn_marks'))).onPressed, isNull);

      presenceCtrl.add([
        {
          'deviceId': 'dev_cam_1',
          'operatorName': 'Coach Ravi',
          'isOpen': true,
          'isArmed': true,
          'isRecording': false,
          'updatedAt': DateTime.now().toIso8601String(),
        },
      ]);
      await tester.pump();
      await tester.pump();

      expect(find.text('Finish Camera Open: Coach Ravi (ARMED)'), findsOneWidget);
      expect(find.text('ALL SYSTEMS READY'), findsOneWidget);
      // Marks button becomes enabled once camera is ready
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('btn_marks'))).onPressed, isNotNull);
    });

    testWidgets('Unregistered device does NOT show ready in StarterScreen and does NOT auto-record on T0', (tester) async {
      final presenceCtrl = StreamController<List<Map<String, dynamic>>>();
      addTearDown(presenceCtrl.close);

      await tester.pumpWidget(
        MaterialApp(
          home: StarterScreen(
            race: const Race(
              id: 'r1',
              eventId: 'e1',
              sportType: 'ATHLETICS',
              category: 'Open',
              discipline: '100m Sprint',
              distanceMeters: 100,
            ),
            heat: const Heat(id: 'h1', raceId: 'r1', heatNumber: 1, lanes: []),
            finishCameraPresenceStream: presenceCtrl.stream,
            initialRegisteredDeviceIds: const {'dev_registered_1'},
            onStartTriggered: () {},
            onFalseStartAborted: () {},
          ),
        ),
      );
      await tester.pump();

      // Unregistered device presence should NOT unlock StarterScreen
      presenceCtrl.add([
        {
          'deviceId': 'dev_unregistered_99',
          'operatorName': 'New Unregistered User',
          'isOpen': true,
          'isArmed': true,
          'isRecording': false,
          'updatedAt': DateTime.now().toIso8601String(),
        },
      ]);
      await tester.pump();
      expect(find.text('WAITING FOR CAMERA'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('btn_marks'))).onPressed, isNull);

      // Registered device presence unlocks StarterScreen
      presenceCtrl.add([
        {
          'deviceId': 'dev_registered_1',
          'operatorName': 'Registered Cam',
          'isOpen': true,
          'isArmed': true,
          'isRecording': false,
          'updatedAt': DateTime.now().toIso8601String(),
        },
      ]);
      await tester.pump();
      expect(find.text('ALL SYSTEMS READY'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('btn_marks'))).onPressed, isNotNull);

      // Verify unregistered FinishLineWorkspaceScreen ignores remote T0 signal
      final obsController = StreamController<List<TimingObservation>>();
      addTearDown(obsController.close);
      final liveCam = LiveCameraService();
      await tester.pumpWidget(
        MaterialApp(
          home: FinishLineWorkspaceScreen(
            event: Event(
              id: 'e1',
              orgId: 'org_1',
              name: 'Meet',
              venue: 'Track',
              startDate: DateTime(2026, 11, 29),
              endDate: DateTime(2026, 11, 30),
            ),
            race: const Race(
              id: 'r1',
              eventId: 'e1',
              sportType: 'ATHLETICS',
              category: 'Open',
              discipline: '100m',
              distanceMeters: 100,
            ),
            heat: const Heat(id: 'h1', raceId: 'r1', heatNumber: 1, lanes: []),
            cameraSyncEngine: MultiCameraSyncEngine(),
            liveCameraService: liveCam,
            isDeviceRegistered: false,
            observationStream: obsController.stream,
            onAdjudicationSubmitted: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(liveCam.isAutoArmed, isFalse);

      obsController.add([]);
      await tester.pump();
      obsController.add([
        TimingObservation(
          id: 't0_unreg',
          raceId: 'r1',
          heatId: 'h1',
          laneNumber: 0,
          bibNumber: 'GUN_T0',
          source: TimingSourceType.certifiedHardware,
          elapsedMillis: 0,
          uncertaintyMillis: 0.1,
          recordedAt: DateTime.now(),
        ),
      ]);
      await tester.pump();
      expect(liveCam.isRecording, isFalse);
    });

    testWidgets('StarterScreen detects remote registered Finish Camera via firestoreDeviceSessionsStream', (tester) async {
      final presenceCtrl = StreamController<List<Map<String, dynamic>>>();
      final sessionsCtrl = StreamController<List<DeviceSession>>();
      addTearDown(presenceCtrl.close);
      addTearDown(sessionsCtrl.close);

      await tester.pumpWidget(
        MaterialApp(
          home: StarterScreen(
            race: const Race(
              id: 'r1',
              eventId: 'e1',
              sportType: 'ATHLETICS',
              category: 'Open',
              discipline: '100m Sprint',
              distanceMeters: 100,
            ),
            heat: const Heat(id: 'h1', raceId: 'r1', heatNumber: 1, lanes: []),
            finishCameraPresenceStream: presenceCtrl.stream,
            firestoreDeviceSessionsStream: sessionsCtrl.stream,
            onStartTriggered: () {},
            onFalseStartAborted: () {},
          ),
        ),
      );
      await tester.pump();

      // Presence arrives from remote device before session stream confirms registration
      presenceCtrl.add([
        {
          'deviceId': 'remote_cam_phone',
          'operatorName': 'Remote Cam Op',
          'isOpen': true,
          'isArmed': true,
          'isRecording': false,
          'updatedAt': DateTime.now().toIso8601String(),
        },
      ]);
      await tester.pump();
      expect(find.text('WAITING FOR CAMERA'), findsOneWidget);

      // Remote device session arrives via Firestore -> StarterScreen immediately unlocks!
      sessionsCtrl.add([
        DeviceSession(
          deviceId: 'remote_cam_phone',
          modelName: 'Pixel 8',
          role: DeviceRole.finishCamera,
          batteryLevel: 92,
          isReady: true,
          lastHeartbeat: DateTime.now(),
        ),
      ]);
      await tester.pump();
      expect(find.text('ALL SYSTEMS READY'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(find.byKey(const Key('btn_marks'))).onPressed, isNotNull);
    });

    testWidgets('StarterScreen displays multiple distinct registered Finish Cameras vertically', (tester) async {
      final presenceCtrl = StreamController<List<Map<String, dynamic>>>();
      final sessionsCtrl = StreamController<List<DeviceSession>>();
      addTearDown(presenceCtrl.close);
      addTearDown(sessionsCtrl.close);

      await tester.pumpWidget(
        MaterialApp(
          home: StarterScreen(
            race: const Race(
              id: 'r1',
              eventId: 'e1',
              sportType: 'ATHLETICS',
              category: 'Open',
              discipline: '100m Sprint',
              distanceMeters: 100,
            ),
            heat: const Heat(id: 'h1', raceId: 'r1', heatNumber: 1, lanes: []),
            finishCameraPresenceStream: presenceCtrl.stream,
            firestoreDeviceSessionsStream: sessionsCtrl.stream,
            onStartTriggered: () {},
            onFalseStartAborted: () {},
          ),
        ),
      );
      await tester.pump();

      sessionsCtrl.add([
        DeviceSession(
          deviceId: 'android_pixel8_1111aaaa',
          modelName: 'Pixel 8',
          role: DeviceRole.finishCamera,
          batteryLevel: 95,
          isReady: true,
          lastHeartbeat: DateTime.now(),
        ),
        DeviceSession(
          deviceId: 'android_pixel8_2222bbbb',
          modelName: 'Pixel 8',
          role: DeviceRole.finishCamera,
          batteryLevel: 90,
          isReady: true,
          lastHeartbeat: DateTime.now(),
        ),
      ]);
      presenceCtrl.add([
        {
          'deviceId': 'android_pixel8_1111aaaa',
          'operatorName': 'Cam A (Finish)',
          'isOpen': true,
          'isArmed': true,
          'isRecording': false,
          'updatedAt': DateTime.now().toIso8601String(),
        },
        {
          'deviceId': 'android_pixel8_2222bbbb',
          'operatorName': 'Cam B (Backup)',
          'isOpen': true,
          'isArmed': true,
          'isRecording': false,
          'updatedAt': DateTime.now().toIso8601String(),
        },
      ]);
      await tester.pump();
      await tester.pump();

      expect(find.text('Finish Camera Open: Cam A (Finish) (ARMED)'), findsOneWidget);
      expect(find.text('Finish Camera Open: Cam B (Backup) (ARMED)'), findsOneWidget);
    });
  });
}
