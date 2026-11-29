import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/features/events/tournament_setup_wizard_screen.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';

List<Participant> _buildParticipants(String eventId, String category, int count, {int startBib = 101}) {
  final teams = ['Red House', 'Blue House', 'Green House', 'Gold House'];
  return List.generate(count, (i) {
    return Participant(
      id: '${eventId}_p_$i',
      eventId: eventId,
      name: 'Athlete ${startBib + i}',
      gender: 'M',
      dob: '2010-01-01',
      teamName: teams[i % teams.length],
      bibNumber: '${startBib + i}',
      category: category,
      status: AthleteStatus.checkedIn,
      seedTimeSeconds: 11.0 + (i * 0.2),
    );
  });
}

Tournament _buildTournament({
  required String id,
  required String name,
  required String category,
  required String discipline,
  int athleteCount = 10,
  int laneCount = 6,
}) {
  final participants = _buildParticipants(id, category, athleteCount);
  final evId = '${id}_100m';
  final rId = '${evId}_r1';
  const rule = QualificationRule(
    type: QualificationType.topNPlusFastestRemaining,
    qualifiersPerHeat: 2,
    fastestAdditionalCount: 2,
    totalTargetFinalists: 6,
  );
  final heats = HeatGenerator.generateHeats(
    raceId: evId,
    participants: participants,
    laneCount: laneCount,
  ).map((h) => h.copyWith(roundId: rId, roundType: RoundType.preliminary)).toList();

  return Tournament(
    id: id,
    orgId: 'org_1',
    name: name,
    venue: 'Track $id',
    laneCount: laneCount,
    startDate: DateTime(2026, 11, 28),
    endDate: DateTime(2026, 11, 29),
    categories: [EventCategory(id: 'cat_1', eventId: id, name: category)],
    participants: participants,
    events: [
      TournamentEvent(
        id: evId,
        tournamentId: id,
        categoryId: 'cat_1',
        categoryName: category,
        discipline: discipline,
        qualificationRule: rule,
        rounds: [
          TournamentRound(
            id: rId,
            eventId: evId,
            roundType: RoundType.preliminary,
            roundNumber: 1,
            heats: heats,
            qualificationRule: rule,
          ),
        ],
      ),
    ],
  );
}

void main() {
  group('Unified Tournament Management & Race Control Acceptance Tests', () {
    test('Full lifecycle: two independent tournaments, heat progression, auto-qualifiers, final, medal tally, and persistence', () async {
      final tempDir = Directory.systemTemp.createTempSync('truelap_trn_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final controller = TournamentRaceControlController(storageDirectoryOverride: tempDir);

      // 1. Create two independent tournaments
      final t1 = _buildTournament(
        id: 'trn_spring',
        name: 'Spring Meet 2026',
        category: 'Boys U16',
        discipline: '100m Sprint',
        athleteCount: 10,
        laneCount: 6,
      );
      final t2 = _buildTournament(
        id: 'trn_autumn',
        name: 'Autumn Invitational 2026',
        category: 'Girls U18',
        discipline: '200m Dash',
        athleteCount: 6,
        laneCount: 6,
      );

      await controller.upsertTournament(t1, activateFirstHeat: true);
      await controller.upsertTournament(t2);

      expect(controller.tournaments.length, 2);
      expect(controller.activeTournament!.id, 'trn_spring');
      expect(controller.activeHeat!.heatNumber, 1);

      // 2. Approve Heat 1 -> moves to Heat 2, does not generate Final yet
      final heat1 = controller.activeRound!.heats[0];
      final res1 = OfficialResult(
        id: 'res_h1',
        raceId: controller.activeEvent!.id,
        heatId: heat1.id,
        version: 1,
        refereeUserId: 'judge_1',
        refereeSignature: 'SIG_1',
        signedAt: DateTime.now(),
        isPublished: true,
        rankings: [
          for (int i = 0; i < heat1.lanes.length; i++)
            RankedAthlete(
              rank: i + 1,
              laneNumber: heat1.lanes[i].laneNumber,
              bibNumber: heat1.lanes[i].bibNumber,
              participantName: heat1.lanes[i].participantName,
              teamName: heat1.lanes[i].teamName,
              elapsedMillis: 11200 + (i * 150),
              formattedTime: '00:11.${20 + i * 15}',
            ),
        ],
      );

      final prog1 = await controller.approveHeatAndProgress(
        tournamentId: t1.id,
        eventId: controller.activeEvent!.id,
        roundId: controller.activeRound!.id,
        heatId: heat1.id,
        result: res1,
      );
      expect(prog1.roundCompleted, isFalse);
      expect(prog1.nextRoundGenerated, isFalse);
      expect(await controller.advanceToNextHeat(), isTrue);
      expect(controller.activeHeat!.heatNumber, 2);

      // 3. Disputed result must NOT progress or generate Final
      final heat2 = controller.activeHeat!;
      final disputed = OfficialResult(
        id: 'res_h2_disputed',
        raceId: controller.activeEvent!.id,
        heatId: heat2.id,
        version: 1,
        refereeUserId: 'judge_1',
        refereeSignature: 'SIG_1',
        signedAt: DateTime.now(),
        rankings: [
          RankedAthlete(
            rank: 1,
            laneNumber: heat2.lanes.first.laneNumber,
            bibNumber: heat2.lanes.first.bibNumber,
            participantName: heat2.lanes.first.participantName,
            teamName: heat2.lanes.first.teamName,
            elapsedMillis: 11300,
            formattedTime: '00:11.30',
          ),
        ],
      );
      final progDisputed = await controller.approveHeatAndProgress(
        tournamentId: t1.id,
        eventId: controller.activeEvent!.id,
        roundId: controller.activeRound!.id,
        heatId: heat2.id,
        result: disputed,
        isDisputed: true,
      );
      expect(progDisputed.roundCompleted, isFalse);
      expect(progDisputed.nextRoundGenerated, isFalse);

      // 4. Approve Heat 2 officially -> auto-calculates qualifiers (2 Q per heat + 2 q = 6) & generates Final!
      final res2 = OfficialResult(
        id: 'res_h2_ok',
        raceId: controller.activeEvent!.id,
        heatId: heat2.id,
        version: 1,
        refereeUserId: 'judge_1',
        refereeSignature: 'SIG_1',
        signedAt: DateTime.now(),
        isPublished: true,
        rankings: [
          for (int i = 0; i < heat2.lanes.length; i++)
            RankedAthlete(
              rank: i + 1,
              laneNumber: heat2.lanes[i].laneNumber,
              bibNumber: heat2.lanes[i].bibNumber,
              participantName: heat2.lanes[i].participantName,
              teamName: heat2.lanes[i].teamName,
              elapsedMillis: 11250 + (i * 150),
              formattedTime: '00:11.${25 + i * 15}',
            ),
        ],
      );
      final prog2 = await controller.approveHeatAndProgress(
        tournamentId: t1.id,
        eventId: controller.activeEvent!.id,
        roundId: controller.activeRound!.id,
        heatId: heat2.id,
        result: res2,
      );
      expect(prog2.roundCompleted, isTrue);
      expect(prog2.nextRoundGenerated, isTrue);
      expect(prog2.generatedNextRound!.roundType, RoundType.finalRound);
      expect(prog2.qualifiers.length, 6);

      // Advance to generated Final without leaving Race Control
      expect(await controller.advanceToNextHeat(), isTrue);
      expect(controller.activeRound!.roundType, RoundType.finalRound);
      expect(controller.activeHeat!.lanes.length, 6);

      // Conduct and approve Final
      final finalHeat = controller.activeHeat!;
      final finalRes = OfficialResult(
        id: 'res_final',
        raceId: controller.activeEvent!.id,
        heatId: finalHeat.id,
        version: 1,
        refereeUserId: 'judge_1',
        refereeSignature: 'SIG_1',
        signedAt: DateTime.now(),
        isPublished: true,
        rankings: [
          for (int i = 0; i < finalHeat.lanes.length; i++)
            RankedAthlete(
              rank: i + 1,
              laneNumber: finalHeat.lanes[i].laneNumber,
              bibNumber: finalHeat.lanes[i].bibNumber,
              participantName: finalHeat.lanes[i].participantName,
              teamName: finalHeat.lanes[i].teamName,
              elapsedMillis: 10950 + (i * 100),
              formattedTime: '00:10.${95 + i * 10}',
            ),
        ],
      );
      await controller.approveHeatAndProgress(
        tournamentId: t1.id,
        eventId: controller.activeEvent!.id,
        roundId: controller.activeRound!.id,
        heatId: finalHeat.id,
        result: finalRes,
      );

      final tally = controller.medalTally(t1.id);
      expect(tally, isNotEmpty);

      // 5. Block switching during active timing session
      await controller.setTimingActive(true);
      await expectLater(
        () => controller.switchTournament(t2.id),
        throwsA(isA<ActiveTimingSessionException>()),
      );
      await controller.setTimingActive(false);

      // 6. Switch to Tournament 2 without mixing data
      await controller.switchTournament(t2.id);
      expect(controller.activeTournament!.id, t2.id);
      expect(controller.activeEvent!.discipline, '200m Dash');
      expect(controller.medalTally(t2.id), isEmpty);

      // 7. Persistence & restore across restart
      final restored = TournamentRaceControlController(storageDirectoryOverride: tempDir);
      await restored.restoreState();
      expect(restored.tournaments.length, 2);
      expect(restored.activeTournament!.id, t2.id);
    });

    testWidgets('7-step TournamentSetupWizardScreen creates a tournament and returns it', (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      Tournament? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  result = await Navigator.of(ctx).push<Tournament>(
                    MaterialPageRoute(builder: (_) => const TournamentSetupWizardScreen()),
                  );
                },
                child: const Text('Open Wizard'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Wizard'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('wizard_tournament_name')), 'City Championships 2026');
      // Step 0 -> Step 1 (Dates & Track)
      await tester.tap(find.byKey(const Key('btn_wizard_next')));
      await tester.pumpAndSettle();

      // Step 1 -> Step 2 (Categories)
      await tester.tap(find.byKey(const Key('btn_wizard_next')));
      await tester.pumpAndSettle();

      // Step 2: Add category
      await tester.enterText(find.widgetWithText(TextField, 'New Category (e.g. Open Men)'), 'Boys U16');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
      await tester.pumpAndSettle();

      // Step 2 -> Step 3 (Events)
      await tester.tap(find.byKey(const Key('btn_wizard_next')));
      await tester.pumpAndSettle();

      // Step 3: Add event
      await tester.enterText(find.widgetWithText(TextField, 'Event (e.g. 100m Sprint)'), '100m Sprint');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Add'));
      await tester.pumpAndSettle();

      // Step 3 -> Step 4 (Athletes)
      await tester.tap(find.byKey(const Key('btn_wizard_next')));
      await tester.pumpAndSettle();

      // Import athletes via CSV Template on Step 4
      await tester.tap(find.byKey(const Key('btn_wizard_import_csv_template')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('field_wizard_csv_import')),
        'Bib,Name,Team,Gender,Category,SeedTime\n'
        '101,Runner 1,Red House,M,Boys U16,11.2\n'
        '102,Runner 2,Blue House,M,Boys U16,11.5\n',
      );
      await tester.tap(find.byKey(const Key('btn_wizard_confirm_csv_import')));
      await tester.pumpAndSettle();

      // Step 4 -> Step 5 (Scoring Rules)
      await tester.tap(find.byKey(const Key('btn_wizard_next')));
      await tester.pumpAndSettle();

      // Step 5 -> Step 6 (Summary & Launch)
      await tester.tap(find.byKey(const Key('btn_wizard_next')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_wizard_launch_race_control')));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.name, 'City Championships 2026');
      expect(result!.events, isNotEmpty);
      expect(result!.events.first.rounds.first.heats, isNotEmpty);
    });
  });
}
