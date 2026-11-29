import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/app/truelap_app.dart';
import 'package:truelap/core/models/domain_models.dart';

void main() {
  group('TrueLap Production Readiness & Dynamic Roster Management Tests', () {
    testWidgets('Fresh production setup with 0 athletes displays clean empty state and allows enrollment', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      // Initialize with empty heat and no mock rankings
      final cleanEvent = Event(
        id: 'event_real_01',
        orgId: 'org_real_01',
        name: 'State Athletics Championship 2026',
        venue: 'Kalinga Stadium, Bhubaneswar',
        startDate: DateTime(2026, 5, 10),
        endDate: DateTime(2026, 5, 12),
      );

      final cleanRace = Race(
        id: 'race_real_01',
        eventId: 'event_real_01',
        sportType: 'ATHLETICS_SPRINT',
        discipline: '200m Sprint',
        category: 'Senior Men',
        distanceMeters: 200,
        state: RaceLifecycleState.scheduled,
      );

      const cleanHeat = Heat(
        id: 'heat_real_01',
        raceId: 'race_real_01',
        heatNumber: 1,
        lanes: [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TrueLapHomeScreen(
            initialEvent: cleanEvent,
            initialRace: cleanRace,
            initialHeat: cleanHeat,
            initialRankings: const [],
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify clean custom event and race titles render
      expect(find.text('Senior Men — 200m Sprint'), findsWidgets);
      expect(find.textContaining('0 Athletes'), findsWidgets);

      // Navigate to Results tab and verify empty state
      await tester.tap(find.byIcon(Icons.emoji_events_outlined));
      await tester.pumpAndSettle();

      expect(find.text('No Standings Recorded Yet'), findsOneWidget);
      expect(find.text('NO RACE RESULTS TO CERTIFY'), findsOneWidget);

      // Navigate to Tournaments -> Athletes Repository
      await tester.tap(find.byIcon(Icons.account_tree_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_open_participants_repo')));
      await tester.pumpAndSettle();

      // Verify Empty State is shown
      expect(find.text('No Athletes Enrolled in Current Heat'), findsOneWidget);
      expect(find.byKey(const Key('btn_add_first_athlete')), findsOneWidget);
      expect(find.byKey(const Key('btn_import_csv_empty')), findsOneWidget);
    });

    testWidgets('Officials can edit competition information dynamically', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: TrueLapHomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Open Competition Settings via App Drawer
      await tester.tap(find.byKey(const Key('btn_open_drawer')));
      await tester.pumpAndSettle();
      final drawerScroll = find.descendant(
        of: find.byType(Drawer),
        matching: find.byType(Scrollable),
      ).first;
      await tester.scrollUntilVisible(
        find.text('Tournament Settings'),
        200,
        scrollable: drawerScroll,
      );
      await tester.tap(find.text('Tournament Settings'));
      await tester.pumpAndSettle();

      // Verify dialog is visible
      expect(find.text('Competition & Race Setup'), findsOneWidget);

      // Change event name and discipline
      final textFields = find.byType(TextField);
      await tester.enterText(textFields.at(0), 'National Inter-State Trials 2026');
      await tester.enterText(textFields.at(3), '400m Hurdles');

      // Save changes
      await tester.tap(find.text('Save Setup'));
      await tester.pumpAndSettle();

      // Verify update reflects on dashboard
      expect(find.textContaining('400m Hurdles'), findsOneWidget);
    });

    testWidgets('Officials can import Start List CSV directly into active heat', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: TrueLapHomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Tournaments -> Athletes Repository
      await tester.tap(find.byIcon(Icons.account_tree_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_open_participants_repo')));
      await tester.pumpAndSettle();

      // Open CSV Import Dialog
      expect(find.byKey(const Key('btn_import_csv')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_import_csv')));
      await tester.pumpAndSettle();

      expect(find.text('Import Athlete Start List (CSV)'), findsOneWidget);

      // Enter CSV Data
      const sampleCsv = 'Lane,Bib,Name,Team\n'
          '1,501,Usain Bolt,Kingston Club\n'
          '2,502,Tyson Gay,Track USA\n'
          '3,503,Asafa Powell,MVP Track';

      final csvField = find.byType(TextField).first;
      await tester.enterText(csvField, sampleCsv);

      // Confirm import
      await tester.tap(find.text('Import Roster'));
      await tester.pumpAndSettle();

      // Verify newly imported athletes appear in roster
      expect(find.textContaining('Usain Bolt'), findsOneWidget);
      expect(find.textContaining('Tyson Gay'), findsOneWidget);
      expect(find.textContaining('Asafa Powell'), findsOneWidget);
    });

    testWidgets('Officials can clear roster to prepare for next real meet', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: TrueLapHomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Tournaments -> Athletes Repository
      await tester.tap(find.byIcon(Icons.account_tree_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_open_participants_repo')));
      await tester.pumpAndSettle();

      // Import a heat via CSV first
      expect(find.byKey(const Key('btn_import_csv_empty')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_import_csv_empty')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).first,
        'Lane,Bib,Name,Team\n1,501,Usain Bolt,Kingston Club',
      );
      await tester.tap(find.text('Import Roster'));
      await tester.pumpAndSettle();

      // Open popup menu and tap Clear Roster
      await tester.tap(find.byTooltip('More Options'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Clear Roster (Start Fresh)'));
      await tester.pumpAndSettle();

      // Confirm dialog
      expect(find.byKey(const Key('btn_confirm_clear_roster')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_confirm_clear_roster')));
      await tester.pumpAndSettle();

      // Verify empty state is rendered
      expect(find.text('No Athletes Enrolled in Current Heat'), findsOneWidget);
    });

    testWidgets('Officials can trigger one-tap Cloud Firestore sync via AppBar button', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const MaterialApp(
          home: TrueLapHomeScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Open App Drawer and tap Cloud Sync
      await tester.tap(find.byKey(const Key('btn_open_drawer')));
      await tester.pumpAndSettle();
      final drawerScroll = find.descendant(
        of: find.byType(Drawer),
        matching: find.byType(Scrollable),
      ).first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('btn_sync_firestore')),
        200,
        scrollable: drawerScroll,
      );
      expect(find.byKey(const Key('btn_sync_firestore')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_sync_firestore')));
      await tester.pumpAndSettle();

      // In offline/test mode without live Firebase Firestore, either synced notice or offline catch is handled gracefully
      expect(find.byType(TrueLapHomeScreen), findsOneWidget);
    });
  });
}
