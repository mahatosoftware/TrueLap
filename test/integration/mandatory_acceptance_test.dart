import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/camera_evidence/camera_recording_service.dart';
import 'package:truelap/features/camera_evidence/multi_camera_sync_engine.dart';
import 'package:truelap/features/photo_finish/evidence_package.dart';
import 'package:truelap/features/photo_finish/finish_line_workspace_screen.dart';
import 'package:truelap/features/timing/timing_engine.dart';

void main() {
  group('Mandatory Acceptance Test: 3 Close-Finishing Athletes Adjudication', () {
    testWidgets('Judge completes full photo-finish adjudication workflow with 3 close finishers', (tester) async {
      // Set Landscape Tablet Viewport (1280x800)
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Setup Race & 3 Close Finishing Competitors
      final event = Event(
        id: 'evt_inter_school_2026',
        orgId: 'org_mahato',
        name: 'State Athletic Championship 2026',
        venue: 'Track Stadium',
        startDate: DateTime.now(),
        endDate: DateTime.now().add(const Duration(days: 1)),
      );

      const race = Race(
        id: 'race_boys_100m_final',
        eventId: 'evt_inter_school_2026',
        sportType: 'ATHLETICS',
        category: 'Boys U-16',
        discipline: '100m Final',
        distanceMeters: 100,
      );

      // Three athletes in adjacent lanes with razor-thin finish separation
      const heat = Heat(
        id: 'heat_final_01',
        raceId: 'race_boys_100m_final',
        heatNumber: 1,
        lanes: [
          Lane(
            laneNumber: 3,
            participantId: 'p_aryan',
            participantName: 'Aryan Sharma',
            bibNumber: '101',
            teamName: 'Green House',
          ),
          Lane(
            laneNumber: 4,
            participantId: 'p_dev',
            participantName: 'Dev Patel',
            bibNumber: '102',
            teamName: 'Blue House',
          ),
          Lane(
            laneNumber: 2,
            participantId: 'p_rohan',
            participantName: 'Rohan Gupta',
            bibNumber: '103',
            teamName: 'Red House',
          ),
        ],
      );

      // Multi-camera setup: 120 FPS in-line photo-finish camera + 60 FPS frontal bib recognition camera
      final syncEngine = MultiCameraSyncEngine();
      syncEngine.registerCamera(const SynchronizedCameraStream(
        cameraId: 'cam_finish_line_120fps',
        cameraName: 'Camera A: In-Line Photo-Finish (120 FPS)',
        perspective: CameraPerspective.finishLineSide,
        fps: 120,
        resolution: '1080p',
        localVideoPath: '/storage/truelap/cam_a.mp4',
        t0StartMicros: 1740000000000,
        clockOffsetMicros: 0.0,
        syncUncertaintyMillis: 0.8,
      ));

      syncEngine.registerCamera(const SynchronizedCameraStream(
        cameraId: 'cam_frontal_bib_60fps',
        cameraName: 'Camera B: Frontal Bib Recognition (60 FPS)',
        perspective: CameraPerspective.finishLineFrontal,
        fps: 60,
        resolution: '1080p',
        localVideoPath: '/storage/truelap/cam_b.mp4',
        t0StartMicros: 1740000000500,
        clockOffsetMicros: 500.0,
        syncUncertaintyMillis: 1.2,
      ));
      syncEngine.selectSecondaryCamera('cam_frontal_bib_60fps');

      EvidencePackage? generatedEvidence;

      // 2. Open the recorded race in the Finish Line Analysis Workspace
      await tester.pumpWidget(
        MaterialApp(
          home: FinishLineWorkspaceScreen(
            event: event,
            race: race,
            heat: heat,
            cameraSyncEngine: syncEngine,
            startInLiveCameraMode: false,
            onAdjudicationSubmitted: (evidence) {
              generatedEvidence = evidence;
            },
          ),
        ),
      );

      // Verify the race and all 3 athletes are identified
      expect(find.textContaining('Boys U-16 100m Final — Heat 1 Adjudication'), findsOneWidget);
      expect(find.textContaining('#101 — Aryan Sharma'), findsOneWidget);
      expect(find.textContaining('#102 — Dev Patel'), findsOneWidget);
      expect(find.textContaining('#103 — Rohan Gupta'), findsOneWidget);

      // 3. Play normally (1.0x)
      await tester.tap(find.byKey(const Key('btn_play_pause')));
      await tester.pump();
      // Pause playback
      await tester.tap(find.byKey(const Key('btn_play_pause')));
      await tester.pump();

      // 4. Play at 0.1x speed (Ultra Slow-Motion Adjudication)
      await tester.tap(find.text('0.1x'));
      await tester.pump();

      // 5. Move forward and backward one frame at a time
      // Step backward -1 frame to frame 1369
      await tester.tap(find.byKey(const Key('btn_step_back_1')));
      await tester.pump();
      expect(find.text('#1369'), findsOneWidget);

      // Step forward +1 frame to frame 1370 (Athlete 1: Aryan Sharma crosses)
      await tester.tap(find.byKey(const Key('btn_step_fwd_1')));
      await tester.pump();
      expect(find.text('#1370'), findsOneWidget);

      // 6. Mark crossing frame for Athlete 1 (Lane 3) at frame 1370
      await tester.tap(find.byKey(const Key('btn_mark_lane_3')));
      await tester.pump();
      expect(find.textContaining('f#1370'), findsOneWidget);

      // Step forward +1 frame to frame 1371 (Athlete 2: Dev Patel crosses - 8.3ms later!)
      await tester.tap(find.byKey(const Key('btn_step_fwd_1')));
      await tester.pump();
      expect(find.text('#1371'), findsOneWidget);

      // Mark crossing frame for Athlete 2 (Lane 4) at frame 1371
      await tester.tap(find.byKey(const Key('btn_mark_lane_4')));
      await tester.pump();
      expect(find.textContaining('f#1371'), findsOneWidget);

      // Step forward +1 frame to frame 1372 (Athlete 3: Rohan Gupta crosses - 8.3ms later!)
      await tester.tap(find.byKey(const Key('btn_step_fwd_1')));
      await tester.pump();
      expect(find.text('#1372'), findsOneWidget);

      // Mark crossing frame for Athlete 3 (Lane 2) at frame 1372
      await tester.tap(find.byKey(const Key('btn_mark_lane_2')));
      await tester.pump();
      expect(find.textContaining('f#1372'), findsOneWidget);

      // 7. Toggle multi-camera split to verify bibs from frontal camera B
      await tester.tap(find.byKey(const Key('btn_toggle_split')));
      await tester.pump();
      expect(find.textContaining('Camera B: Frontal Bib Recognition'), findsOneWidget);

      // 8. Submit adjudication decision and generate cryptographic evidence package
      await tester.tap(find.byKey(const Key('btn_seal_and_submit')));
      await tester.pump();

      // 9. Verify Evidence Package Generation & Integrity
      expect(generatedEvidence, isNotNull);
      expect(generatedEvidence!.raceId, equals('race_boys_100m_final'));
      expect(generatedEvidence!.heatId, equals('heat_final_01'));
      expect(generatedEvidence!.adjudicationOutcome, equals(AdjudicationOutcome.closeFinishResolved));
      expect(generatedEvidence!.annotatedCrossings.length, equals(3));

      // Verify the recommended finishing order
      final crossings = generatedEvidence!.annotatedCrossings;
      expect(crossings[0].recommendedRank, equals(1));
      expect(crossings[0].bibNumber, equals('101'));
      expect(crossings[0].crossingFrame, equals(1370));
      expect(crossings[0].isTorsoAligned, isTrue);

      expect(crossings[1].recommendedRank, equals(2));
      expect(crossings[1].bibNumber, equals('102'));
      expect(crossings[1].crossingFrame, equals(1371));
      expect(crossings[1].deltaFromLeaderMillis, equals(9)); // 9 ms delta!

      expect(crossings[2].recommendedRank, equals(3));
      expect(crossings[2].bibNumber, equals('103'));
      expect(crossings[2].crossingFrame, equals(1372));
      expect(crossings[2].deltaFromLeaderMillis, equals(17)); // 17 ms delta!

      // Verify SHA-256 evidence package seal
      expect(generatedEvidence!.evidencePackageHash.length, equals(64));

      // 10. Chief Referee Approval & Result Publishing
      final refereeSignedAt = DateTime.utc(2026, 11, 22, 14, 0, 0);
      final rankedAthletes = crossings.map((c) {
        return RankedAthlete(
          rank: c.recommendedRank,
          laneNumber: c.laneNumber,
          bibNumber: c.bibNumber,
          participantName: c.athleteName,
          teamName: c.teamName,
          elapsedMillis: c.elapsedMillis,
          formattedTime: TimingEngine.formatElapsed(c.elapsedMillis),
          points: c.recommendedRank == 1 ? 10 : c.recommendedRank == 2 ? 7 : 5,
        );
      }).toList();

      final refereeSignature = TimingEngine.generateRefereeSignature(
        raceId: race.id,
        heatId: heat.id,
        refereeUserId: 'ref_col_nair',
        refereePin: '9921',
        rankings: rankedAthletes,
        signedAt: refereeSignedAt,
      );

      final officialResult = OfficialResult(
        id: 'official_res_final_01',
        raceId: race.id,
        heatId: heat.id,
        version: 1,
        rankings: rankedAthletes,
        refereeUserId: 'ref_col_nair',
        refereeSignature: refereeSignature,
        signedAt: refereeSignedAt,
        isPublished: true,
      );

      expect(officialResult.isPublished, isTrue);
      expect(officialResult.rankings[0].bibNumber, equals('101'));
      expect(officialResult.rankings[0].points, equals(10));
      expect(officialResult.rankings[1].bibNumber, equals('102'));
      expect(officialResult.rankings[1].points, equals(7));
      expect(officialResult.rankings[2].bibNumber, equals('103'));
      expect(officialResult.rankings[2].points, equals(5));
    });
  });
}
