import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/app/truelap_app.dart';
import 'package:truelap/core/models/domain_models.dart';

void main() {
  final testEvent = Event(
    id: 'evt_test_01',
    orgId: 'org_primary',
    name: 'Test Invitational Meet',
    venue: 'Synthetic Track A',
    startDate: DateTime(2026, 1, 1),
    endDate: DateTime(2026, 1, 3),
    sessionPin: '482910',
  );

  final testRaces = [
    const Race(
      id: 'race_100m_01',
      eventId: 'evt_test_01',
      sportType: 'ATHLETICS',
      category: 'Open Category',
      discipline: '100m Sprint',
      distanceMeters: 100,
      state: RaceLifecycleState.ready,
    ),
    const Race(
      id: 'race_200m_01',
      eventId: 'evt_test_01',
      sportType: 'ATHLETICS',
      category: 'Girls U-16',
      discipline: '200m Sprint',
      distanceMeters: 200,
      state: RaceLifecycleState.scheduled,
    ),
    const Race(
      id: 'race_400m_01',
      eventId: 'evt_test_01',
      sportType: 'ATHLETICS',
      category: 'Senior Men',
      discipline: '400m Sprint',
      distanceMeters: 400,
      state: RaceLifecycleState.scheduled,
    ),
  ];

  group('TrueLap Event Setup, Multi-Race Categories & Player Repository Tests', () {
    testWidgets('Officials can switch races and add new race categories on the fly', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: TrueLapHomeScreen(
            initialEvent: testEvent,
            initialRaces: testRaces,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify initial active race
      expect(find.text('Open Category — 100m Sprint'), findsWidgets);

      // Open switch heat/event menu in TournamentContextHeader
      expect(find.byKey(const Key('btn_switch_heat_context')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_switch_heat_context')));
      await tester.pumpAndSettle();

      // Verify available pre-configured categories
      expect(find.textContaining('Girls U-16 • 200m Sprint'), findsOneWidget);
      expect(find.textContaining('Senior Men • 400m Sprint'), findsOneWidget);

      // Switch to Girls U-16 200m
      await tester.tap(find.textContaining('Girls U-16 • 200m Sprint'));
      await tester.pumpAndSettle();

      // Verify active race switched
      expect(find.text('Girls U-16 — 200m Sprint'), findsWidgets);
    });

    testWidgets('Officials can manage Event Player Repository and register participants', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: TrueLapHomeScreen(
            initialEvent: testEvent,
            initialRaces: testRaces,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Tournaments -> Athletes Repository
      await tester.tap(find.byIcon(Icons.account_tree_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_open_participants_repo')));
      await tester.pumpAndSettle();

      // Switch sub-tab to Player Repository
      await tester.tap(find.textContaining('Player Repo'));
      await tester.pumpAndSettle();

      // Verify Repository empty state
      expect(find.text('Event Player Repository is Empty'), findsOneWidget);

      // Register new participant in repository
      expect(find.byKey(const Key('btn_register_first_participant')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_register_first_participant')));
      await tester.pumpAndSettle();

      expect(find.text('Register Athlete in Repository'), findsOneWidget);

      final bibField = find.widgetWithText(TextField, 'Bib Number (e.g. 101)');
      await tester.enterText(bibField, '777');

      final nameField = find.widgetWithText(TextField, 'Athlete Full Name');
      await tester.enterText(nameField, 'Kylian Mbappe');

      final teamField = find.widgetWithText(TextField, 'Team / Club / House');
      await tester.enterText(teamField, 'Blue House');

      // Submit registration
      expect(find.byKey(const Key('btn_confirm_register_participant')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_confirm_register_participant')));
      await tester.pumpAndSettle();

      // Verify athlete appears in repository
      expect(find.text('Kylian Mbappe'), findsOneWidget);
      expect(find.text('#777'), findsOneWidget);
    });

    testWidgets('Officials can load sample repository and allocate athletes to active race with auto-seeding', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: TrueLapHomeScreen(
            initialEvent: testEvent,
            initialRaces: testRaces,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Tournaments -> Athletes Repository
      await tester.tap(find.byIcon(Icons.account_tree_outlined));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('btn_open_participants_repo')));
      await tester.pumpAndSettle();

      // Switch to Player Repository
      await tester.tap(find.textContaining('Player Repo'));
      await tester.pumpAndSettle();

      // Open CSV Template and import athletes into repository
      expect(find.byKey(const Key('btn_repo_csv_template_empty')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_repo_csv_template_empty')));
      await tester.pumpAndSettle();

      expect(find.text('Master Roster CSV Template'), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_template_open_import')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).last,
        'Bib,Name,Team,Gender,Category,SeedTime\n'
        '101,Aryan Sharma,Green House,Male,Boys U-16,11.41\n'
        '102,Dev Patel,Blue House,Male,Boys U-16,11.45',
      );
      await tester.tap(find.byKey(const Key('btn_confirm_import_repo_csv')));
      await tester.pumpAndSettle();

      // Verify imported athletes loaded
      expect(find.textContaining('Aryan Sharma'), findsOneWidget);
      expect(find.textContaining('Dev Patel'), findsOneWidget);

      // Switch back to Race Lanes sub-tab
      await tester.tap(find.textContaining('Race Lanes'));
      await tester.pumpAndSettle();

      // Open Allocation Dialog from Repository
      expect(find.byKey(const Key('btn_allocate_from_repo_empty')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_allocate_from_repo_empty')));
      await tester.pumpAndSettle();

      // Verify dialog is open
      expect(find.textContaining('Allocate Athletes to'), findsOneWidget);

      // Select All athletes
      await tester.tap(find.text('Select All'));
      await tester.pumpAndSettle();

      // Auto-Seed into preferred lanes
      expect(find.byKey(const Key('btn_auto_seed_allocate')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_auto_seed_allocate')));
      await tester.pumpAndSettle();

      // Verify athletes are now allocated into race lanes
      expect(find.textContaining('#101'), findsOneWidget);
      expect(find.textContaining('Aryan Sharma'), findsOneWidget);
      expect(find.text('CHECKED-IN'), findsWidgets);
    });

    testWidgets('Officials can add categories, events, and players after completing wizard', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: TrueLapHomeScreen(
            initialEvent: testEvent,
            initialRaces: testRaces,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Tournaments tab
      await tester.tap(find.byIcon(Icons.account_tree_outlined));
      await tester.pumpAndSettle();

      // 1. Add Category post-wizard
      await tester.tap(find.byKey(Key('btn_add_category_${testEvent.id}')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('field_post_wizard_category')), 'Senior Women');
      await tester.tap(find.byKey(const Key('btn_confirm_add_category')));
      await tester.pumpAndSettle();
      expect(find.text('Senior Women'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 2. Add Event post-wizard
      await tester.tap(find.byKey(Key('btn_add_event_${testEvent.id}')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('field_post_wizard_event_discipline')), '400m Sprint');
      await tester.tap(find.byKey(const Key('btn_confirm_add_event')));
      await tester.pumpAndSettle();
      expect(find.textContaining('400m Sprint'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // 3. Open Add Players -> Participant Repository
      await tester.tap(find.byKey(Key('btn_add_players_${testEvent.id}')));
      await tester.pumpAndSettle();
      expect(find.text('Participant Repository'), findsOneWidget);
    });
  });
}
