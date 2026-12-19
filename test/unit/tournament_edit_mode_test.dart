import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/tournament_edit_guard.dart';
import 'package:truelap/features/events/tournament_setup_wizard_screen.dart';

void main() {
  final start = DateTime(2026, 7, 1);

  Tournament makeLockedTournament() {
    const p1 = Participant(
      id: 'p1',
      eventId: 'TRN1234',
      athleteId: 'ATH01',
      name: 'Arjun Sharma',
      gender: 'Male',
      dob: '2011-03-10',
      teamName: 'Red House',
      bibNumber: '101',
      category: 'Boys Under 16',
    );
    const lockedHeat = Heat(
      id: 'h1',
      raceId: 'ev1',
      heatNumber: 1,
      isLocked: true,
      status: 'COMPLETED',
      lanes: [
        Lane(
          laneNumber: 4,
          participantId: 'p1',
          participantName: 'Arjun Sharma',
          bibNumber: '101',
          teamName: 'Red House',
        ),
      ],
    );
    const ev = TournamentEvent(
      id: 'ev1',
      tournamentId: 'TRN1234',
      categoryId: 'cat1',
      categoryName: 'Boys Under 16',
      discipline: '100m Sprint',
      rounds: [
        TournamentRound(
          id: 'r1',
          eventId: 'ev1',
          roundType: RoundType.finalRound,
          roundNumber: 1,
          heats: [lockedHeat],
        ),
      ],
    );
    return Tournament(
      id: 'TRN1234',
      orgId: 'ORG1',
      name: 'Summer Athletics Meet',
      venue: 'City Track',
      laneCount: 8,
      startDate: start,
      endDate: start.add(const Duration(days: 1)),
      categories: const [
        EventCategory(id: 'cat1', eventId: 'TRN1234', name: 'Boys Under 16'),
      ],
      events: const [ev],
      participants: const [p1],
      reviewRecords: const {
        'h1': ResultReviewRecord(
          heatId: 'h1',
          eventId: 'ev1',
          status: MeetRaceStatus.approved,
        ),
      },
      eventRegistrations: [
        EventRegistration(
          id: 'reg1',
          tournamentId: 'TRN1234',
          eventId: 'ev1',
          participantId: 'p1',
          participantName: 'Arjun Sharma',
          bibNumber: '101',
          teamName: 'Red House',
          gender: 'Male',
          registeredAt: start,
        ),
      ],
    );
  }

  group('TournamentEditGuard', () {
    test('warns when reducing lane count on a tournament with locked heats', () {
      final t = makeLockedTournament();
      final report = TournamentEditGuard.evaluateImpact(
        baseline: t,
        newLaneCount: 6,
        newMaxPerHeat: 6,
        editedParticipants: t.participants,
        remainingEventIds: {'ev1'},
      );

      expect(report.hasWarnings, isTrue);
      expect(report.warnings.first, contains('8 to 6'));
      expect(report.hasBlockingErrors, isFalse);
      expect(report.preservedLockedHeats, 1);
      expect(report.preservedStartedOrCompletedHeats, 1);
    });

    test('blocks deleting a protected event and removing a locked-heat athlete', () {
      final t = makeLockedTournament();
      final report = TournamentEditGuard.evaluateImpact(
        baseline: t,
        newLaneCount: 8,
        newMaxPerHeat: 8,
        editedParticipants: const [],
        remainingEventIds: const {},
      );

      expect(report.hasBlockingErrors, isTrue);
      expect(report.blockingErrors.length, 2);
      expect(report.blockingErrors.join(' '), contains('100m Sprint'));
      expect(report.blockingErrors.join(' '), contains('Arjun Sharma'));
    });
  });

  group('TournamentSetupWizardScreen Edit Mode', () {
    testWidgets('prepopulates existing tournament and preserves tournament ID on save',
        (tester) async {
      final existing = makeLockedTournament();
      Tournament? returned;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  returned = await Navigator.of(context).push<Tournament>(
                    MaterialPageRoute(
                      builder: (_) => TournamentSetupWizardScreen(
                        mode: TournamentWizardMode.edit,
                        initialTournament: existing,
                        orgId: existing.orgId,
                      ),
                    ),
                  );
                },
                child: const Text('Open Edit'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Edit'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Tournament Setup'), findsOneWidget);
      expect(find.text('Summer Athletics Meet'), findsOneWidget);

      // Update name and jump to review step 7
      await tester.enterText(
        find.byKey(const Key('wizard_tournament_name')),
        'Summer Athletics Meet (Updated)',
      );
      await tester.ensureVisible(find.text('7. Heats'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('7. Heats'));
      await tester.pumpAndSettle();

      expect(find.text('Save Changes'), findsOneWidget);
      expect(find.textContaining('1 locked heat(s)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_wizard_launch_race_control')));
      await tester.pumpAndSettle();

      expect(returned, isNotNull);
      expect(returned!.id, 'TRN1234'); // Never generates new ID in Edit Mode
      expect(returned!.name, 'Summer Athletics Meet (Updated)');
      expect(returned!.events.first.rounds.first.heats.first.isLocked, isTrue);
      expect(returned!.participants.length, 1);
      expect(returned!.eventRegistrations.length, 1);
    });
  });
}
