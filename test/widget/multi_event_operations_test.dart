import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/features/events/event_setup_wizard_screen.dart';
import 'package:truelap/features/participants/central_participant_registry_screen.dart';
import 'package:truelap/features/scoreboard/display_operator_controller.dart';
import 'package:truelap/features/scoreboard/display_operator_screen.dart';
import 'package:truelap/features/scoreboard/scoreboard_tv_screen.dart';

void main() {
  group('TrueLap Multi-Event, Multi-Race, Registry & Display Operator Tests', () {
    final testEvent = Event(
      id: 'evt_olympic_2026',
      orgId: 'org_athletics_fed',
      name: 'National Junior Athletics Meet 2026',
      venue: 'Olympic Stadium',
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 3)),
    );

    const testRace = Race(
      id: 'race_100m_u16',
      eventId: 'evt_olympic_2026',
      sportType: 'ATHLETICS',
      category: 'Boys U16',
      discipline: '100m Sprint',
      distanceMeters: 100,
    );

    const testHeat = Heat(
      id: 'heat_1',
      raceId: 'race_100m_u16',
      heatNumber: 1,
      lanes: [
        Lane(laneNumber: 4, participantId: 'p1', bibNumber: '101', participantName: 'Arjun Sharma', teamName: 'Red House'),
        Lane(laneNumber: 5, participantId: 'p2', bibNumber: '102', participantName: 'Rahul Verma', teamName: 'Blue House'),
      ],
    );

    final testRankings = [
      const RankedAthlete(rank: 1, laneNumber: 4, bibNumber: '101', participantName: 'Arjun Sharma', teamName: 'Red House', elapsedMillis: 11450, formattedTime: '11.45s', points: 10, qualificationMark: 'Q'),
      const RankedAthlete(rank: 2, laneNumber: 5, bibNumber: '102', participantName: 'Rahul Verma', teamName: 'Blue House', elapsedMillis: 11800, formattedTime: '11.80s', points: 7, qualificationMark: 'Q'),
    ];

    final testTeams = [
      const Team(id: 't1', eventId: 'evt_olympic_2026', name: 'Red House', colorHex: '#EF4444', totalPoints: 24, goldCount: 2, silverCount: 1),
      const Team(id: 't2', eventId: 'evt_olympic_2026', name: 'Blue House', colorHex: '#2563EB', totalPoints: 18, goldCount: 1, silverCount: 2),
    ];

    testWidgets('CentralParticipantRegistryScreen displays participants and allows search and filtering', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final firestoreService = FirestoreService();

      await tester.pumpWidget(
        MaterialApp(
          home: CentralParticipantRegistryScreen(
            organizationId: 'org_athletics_fed',
            organizationName: 'Athletics Federation',
            firestoreService: firestoreService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Athletics Federation — Participant Registry'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.byIcon(Icons.upload_file), findsWidgets);
      expect(find.byIcon(Icons.person_add), findsOneWidget);
    });

    testWidgets('EventSetupWizardScreen navigates steps, configures tracks, and generates heats preview', (tester) async {
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final firestoreService = FirestoreService();

      await tester.pumpWidget(
        MaterialApp(
          home: EventSetupWizardScreen(
            organizationId: 'org_athletics_fed',
            organizationName: 'Athletics Federation',
            firestoreService: firestoreService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 0: Details
      expect(find.text('Event Setup Wizard'), findsOneWidget);
      expect(find.text('Event Name'), findsOneWidget);
      expect(find.text('Inter-School Athletics Championship'), findsOneWidget);

      // Tap Continue -> Step 1: Tracks
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Track & Lane Availability'), findsOneWidget);
      expect(find.text('Lane 1'), findsOneWidget);
      expect(find.text('Lane 8'), findsOneWidget);

      // Disable Lane 8 (mark as offline)
      await tester.tap(find.text('Lane 8'));
      await tester.pumpAndSettle();
      expect(find.text('OFFLINE'), findsOneWidget);

      // Tap Continue -> Step 2: Categories
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Configured Categories & Races'), findsOneWidget);
      expect(find.text('Boys U16 — 100m Sprint'), findsOneWidget);

      // Tap Continue -> Step 3: Athletes
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Central Repository Allocation'), findsOneWidget);
      expect(find.text('10 Runners'), findsOneWidget);

      // Tap Continue -> Step 4: Heats
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Automated Heat Seeding Preview'), findsOneWidget);
      expect(find.textContaining('Boys U16 - 100m Sprint'), findsOneWidget);
      expect(find.textContaining('Heat 1'), findsWidgets);
    });

    testWidgets('DisplayOperatorScreen controls broadcast modes and launches TV view', (tester) async {
      tester.view.physicalSize = const Size(1200, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final firestoreService = FirestoreService();

      await tester.pumpWidget(
        MaterialApp(
          home: DisplayOperatorScreen(
            event: testEvent,
            races: [testRace],
            heats: [testHeat],
            currentRankings: testRankings,
            teams: testTeams,
            firestoreService: firestoreService,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Display Operator Console'), findsOneWidget);
      expect(find.text('National Junior Athletics Meet 2026'), findsOneWidget);
      expect(find.text('REMOTE SCREEN BROADCAST MODES'), findsOneWidget);
      expect(find.text('Heat Results'), findsOneWidget);
      expect(find.text('Finalists'), findsOneWidget);
      expect(find.text('Live Clock'), findsOneWidget);

      // Tap Finalists mode
      await tester.tap(find.text('Finalists'));
      await tester.pumpAndSettle();

      // Open TV Screen via top action button
      await tester.tap(find.byIcon(Icons.tv));
      await tester.pumpAndSettle();

      expect(find.byType(ScoreboardTvScreen), findsOneWidget);
      expect(find.text('QUALIFIED FINALISTS'), findsOneWidget);
      expect(find.text('Arjun Sharma'), findsOneWidget);
      expect(find.text('Q'), findsWidgets);
    });

    test('DisplayOperatorController cycles playlist when auto-rotation is active', () async {
      final firestoreService = FirestoreService();
      final controller = DisplayOperatorController(
        firestore: firestoreService,
        initialEvent: testEvent,
      );

      expect(controller.screenMode, equals(DisplayScreenMode.heatResults));
      expect(controller.autoRotate, isFalse);

      controller.toggleAutoRotate(true);
      expect(controller.autoRotate, isTrue);

      await controller.setScreenMode(DisplayScreenMode.runningClock);
      expect(controller.screenMode, equals(DisplayScreenMode.runningClock));

      controller.dispose();
    });
  });
}
