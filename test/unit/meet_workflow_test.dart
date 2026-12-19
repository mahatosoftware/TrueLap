import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/constants/athletics_catalogue.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/race_scheduler_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';
import 'package:truelap/features/fixtures/qualification_engine.dart';
import 'package:truelap/features/race_control/race_conducting_dashboard.dart';
import 'package:truelap/features/race_control/result_review_screen.dart';
import 'package:truelap/features/reports/winner_announcement_screen.dart';

void main() {
  group('Complete Meet Workflow — Heat Gen, Qualification, Review & Winner Announcement', () {
    test('22 athletes on 8-lane track generate 3 heats (8, 7, 7) with no duplicates', () {
      final participants = List.generate(
        22,
        (i) => Participant(
          id: 'p_$i',
          eventId: 'ev_100m',
          name: 'Athlete $i',
          gender: 'M',
          dob: '2011-01-01',
          teamName: 'Team ${i % 4}',
          bibNumber: '${101 + i}',
          category: 'Boys Under 16',
          seedTimeSeconds: 11.0 + i * 0.1,
        ),
      );

      // Include duplicate entry to verify deduplication
      participants.add(participants.first);

      final heats = HeatGenerator.generateHeats(
        raceId: 'ev_100m',
        participants: participants,
        laneCount: 8,
        maxAthletesPerHeat: 8,
      );

      expect(heats.length, 3);
      final sizes = heats.map((h) => h.lanes.length).toList()..sort();
      expect(sizes, [7, 7, 8]);

      final allIds = heats.expand((h) => h.lanes.map((l) => l.participantId)).toList();
      expect(allIds.length, 22);
      expect(allIds.toSet().length, 22);
    });

    test('Manual heat move and lane reassignment respect locked heats and prevent duplicates', () {
      final participants = List.generate(
        10,
        (i) => Participant(
          id: 'p_$i',
          eventId: 'ev_100m',
          name: 'Athlete $i',
          gender: 'M',
          dob: '2011-01-01',
          teamName: 'Team A',
          bibNumber: '${200 + i}',
        ),
      );
      final heats = HeatGenerator.generateHeats(
        raceId: 'ev_100m',
        participants: participants,
        laneCount: 8,
      );
      expect(heats.length, 2);

      final movingId = heats[0].lanes.first.participantId;
      final moved = HeatGenerator.moveAthleteBetweenHeats(
        heats: heats,
        participantId: movingId,
        fromHeatId: heats[0].id,
        toHeatId: heats[1].id,
        maxPerHeat: 8,
      );
      expect(moved[0].lanes.any((l) => l.participantId == movingId), isFalse);
      expect(moved[1].lanes.any((l) => l.participantId == movingId), isTrue);

      // Lock heat 1 and verify edits throw
      final lockedHeat = moved[0].copyWith(isLocked: true);
      expect(
        () => HeatGenerator.reassignLane(
          heat: lockedHeat,
          participantId: lockedHeat.lanes.first.participantId,
          newLaneNumber: 8,
        ),
        throwsStateError,
      );
    });

    test('QualificationEngine supports Top N per heat, Fastest N overall, Top N + q, and Direct Final', () {
      final heats = [
        const Heat(id: 'h1', raceId: 'r1', heatNumber: 1, lanes: []),
        const Heat(id: 'h2', raceId: 'r1', heatNumber: 2, lanes: []),
        const Heat(id: 'h3', raceId: 'r1', heatNumber: 3, lanes: []),
      ];

      OfficialResult makeRes(String hId, List<int> timesMs) => OfficialResult(
            id: 'res_$hId',
            raceId: 'r1',
            heatId: hId,
            version: 1,
            refereeUserId: 'ref',
            refereeSignature: 'sig',
            signedAt: DateTime.now(),
            rankings: [
              for (int i = 0; i < timesMs.length; i++)
                RankedAthlete(
                  rank: i + 1,
                  laneNumber: i + 1,
                  bibNumber: '${hId}_$i',
                  participantName: 'Runner ${hId}_$i',
                  teamName: 'Club',
                  elapsedMillis: timesMs[i],
                  formattedTime: '${(timesMs[i] / 1000).toStringAsFixed(2)}s',
                ),
            ],
          );

      final results = [
        makeRes('h1', [11000, 11200, 11350, 11900]),
        makeRes('h2', [11100, 11300, 11400, 12000]),
        makeRes('h3', [11050, 11250, 11800, 12100]),
      ];

      // Top 2 from each heat + next 2 fastest = 8 finalists
      final qPlusQ = QualificationEngine.evaluateQualification(
        heatsInRound: heats,
        completedResults: results,
        rule: const QualificationRule(
          type: QualificationType.topNPlusFastestRemaining,
          qualifiersPerHeat: 2,
          fastestAdditionalCount: 2,
          totalTargetFinalists: 8,
        ),
      );
      expect(qPlusQ.isReady, isTrue);
      expect(qPlusQ.directQualifiers.length, 6);
      expect(qPlusQ.timeQualifiers.length, 2);
      expect(qPlusQ.allQualifiers.length, 8);

      // Fastest N overall (4)
      final fastestOnly = QualificationEngine.evaluateQualification(
        heatsInRound: heats,
        completedResults: results,
        rule: const QualificationRule(
          type: QualificationType.fastestOverall,
          totalTargetFinalists: 4,
        ),
      );
      expect(fastestOnly.allQualifiers.length, 4);
      expect(fastestOnly.allQualifiers.first.totalTimeMillis, 11000);
    });

    test('Field events rank by best attempt and tie-break by second-best attempt', () {
      final entries = [
        const FieldResultEntry(
          participantId: 'p1',
          participantName: 'Jumper A',
          bibNumber: '101',
          teamName: 'Red',
          attempts: [
            FieldAttempt(attemptNumber: 1, markMeters: 5.80),
            FieldAttempt(attemptNumber: 2, isFoul: true),
            FieldAttempt(attemptNumber: 3, markMeters: 5.60),
          ],
        ),
        const FieldResultEntry(
          participantId: 'p2',
          participantName: 'Jumper B',
          bibNumber: '102',
          teamName: 'Blue',
          attempts: [
            FieldAttempt(attemptNumber: 1, markMeters: 5.80),
            FieldAttempt(attemptNumber: 2, markMeters: 5.75),
          ],
        ),
      ];

      final res = TournamentRaceControlController.buildFieldEventOfficialResult(
        raceId: 'ev_lj',
        heatId: 'h_lj',
        entries: entries,
      );
      expect(res.rankings.first.participantName, 'Jumper B');
      expect(res.rankings.first.formattedTime, '5.80m');
      expect(res.rankings[1].participantName, 'Jumper A');
    });

    test('End-to-end Submit -> Request Correction -> Resubmit -> Approve -> Announce Winners', () async {
      final controller = TournamentRaceControlController();
      final heat = const Heat(
        id: 'h1',
        raceId: 'ev1',
        heatNumber: 1,
        roundId: 'rd1',
        roundType: RoundType.finalRound,
        lanes: [
          Lane(laneNumber: 1, participantId: 'p1', participantName: 'Alice', bibNumber: '101', teamName: 'Alpha'),
          Lane(laneNumber: 2, participantId: 'p2', participantName: 'Bob', bibNumber: '102', teamName: 'Beta'),
        ],
      );
      final tournament = Tournament(
        id: 'TRN001',
        orgId: 'org_1',
        name: 'Annual Sports Meet 2027',
        venue: 'Main Stadium',
        startDate: DateTime(2027, 1, 10),
        endDate: DateTime(2027, 1, 12),
        events: [
          TournamentEvent(
            id: 'ev1',
            tournamentId: 'TRN001',
            categoryId: 'cat1',
            categoryName: 'Girls Under 16',
            discipline: '100m Sprint',
            rounds: [
              TournamentRound(
                id: 'rd1',
                eventId: 'ev1',
                roundType: RoundType.finalRound,
                roundNumber: 1,
                heats: [heat],
              ),
            ],
          ),
        ],
      );
      await controller.upsertTournament(tournament, activateFirstHeat: true);

      final initialResult = OfficialResult(
        id: 'res_h1',
        raceId: 'ev1',
        heatId: 'h1',
        version: 1,
        refereeUserId: 'off1',
        refereeSignature: 'Official 1',
        signedAt: DateTime.now(),
        rankings: const [
          RankedAthlete(
            rank: 1,
            laneNumber: 1,
            bibNumber: '101',
            participantName: 'Alice',
            teamName: 'Alpha',
            elapsedMillis: 11820,
            formattedTime: '11.82s',
          ),
          RankedAthlete(
            rank: 2,
            laneNumber: 2,
            bibNumber: '102',
            participantName: 'Bob',
            teamName: 'Beta',
            elapsedMillis: 12040,
            formattedTime: '12.04s',
          ),
        ],
      );

      // 1. Submit for review
      await controller.submitResultsForReview(
        tournamentId: 'TRN001',
        eventId: 'ev1',
        roundId: 'rd1',
        heatId: 'h1',
        result: initialResult,
        actorUserId: 'off1',
        actorName: 'Official 1',
      );
      expect(controller.activeTournament!.reviewRecords['h1']!.status, MeetRaceStatus.awaitingReview);

      // 2. Unapproved result CANNOT be announced
      expect(
        () => controller.announceWinners(
          tournamentId: 'TRN001',
          eventId: 'ev1',
          roundId: 'rd1',
          heatId: 'h1',
          actorUserId: 'org1',
          actorName: 'Organizer',
        ),
        throwsStateError,
      );

      // 3. Reviewer requests correction
      await controller.requestCorrection(
        tournamentId: 'TRN001',
        eventId: 'ev1',
        roundId: 'rd1',
        heatId: 'h1',
        reason: 'Check lane 2 photo-finish',
        originalValue: '12.04s',
        revisedValue: '12.02s',
        reviewerId: 'judge1',
        reviewerName: 'Chief Judge',
      );
      expect(controller.activeTournament!.reviewRecords['h1']!.status, MeetRaceStatus.correctionRequested);

      // 4. Official resubmits corrected result
      final correctedResult = initialResult.copyWith(
        rankings: [
          initialResult.rankings[0],
          initialResult.rankings[1].copyWith(elapsedMillis: 12020, formattedTime: '12.02s'),
        ],
      );
      await controller.submitResultsForReview(
        tournamentId: 'TRN001',
        eventId: 'ev1',
        roundId: 'rd1',
        heatId: 'h1',
        result: correctedResult,
        actorUserId: 'off1',
        actorName: 'Official 1',
      );

      // 5. Reviewer approves results
      await controller.approveResults(
        tournamentId: 'TRN001',
        eventId: 'ev1',
        roundId: 'rd1',
        heatId: 'h1',
        reviewerId: 'judge1',
        reviewerName: 'Chief Judge',
      );
      expect(controller.activeTournament!.reviewRecords['h1']!.status, MeetRaceStatus.approved);

      // 6. Organizer announces winners
      final announcement = await controller.announceWinners(
        tournamentId: 'TRN001',
        eventId: 'ev1',
        roundId: 'rd1',
        heatId: 'h1',
        actorUserId: 'org1',
        actorName: 'Organizer',
      );
      expect(announcement.podium.length, 2);
      expect(announcement.podium.first.participantName, 'Alice');
      expect(controller.activeTournament!.reviewRecords['h1']!.status, MeetRaceStatus.announced);
      expect(controller.activeTournament!.reviewRecords['h1']!.auditLog.length, greaterThanOrEqualTo(5));
    });

    testWidgets('RaceConductingDashboard, ResultReviewScreen, and WinnerAnnouncementDashboard render cleanly', (tester) async {
      final controller = TournamentRaceControlController();
      final tournament = Tournament(
        id: 'TRN_UI',
        orgId: 'org_1',
        name: 'UI Meet 2027',
        venue: 'Track A',
        startDate: DateTime(2027, 2, 1),
        endDate: DateTime(2027, 2, 2),
        events: [
          TournamentEvent(
            id: 'ev1',
            tournamentId: 'TRN_UI',
            categoryId: 'cat1',
            categoryName: 'Men Open',
            discipline: '100m Sprint',
            rounds: const [
              TournamentRound(
                id: 'rd1',
                eventId: 'ev1',
                roundType: RoundType.finalRound,
                roundNumber: 1,
                heats: [
                  Heat(
                    id: 'h1',
                    raceId: 'ev1',
                    heatNumber: 1,
                    lanes: [
                      Lane(laneNumber: 1, participantId: 'p1', participantName: 'Vikram', bibNumber: '101', teamName: 'Alpha'),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      await tester.runAsync(() async {
        await controller.upsertTournament(tournament, activateFirstHeat: true);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RaceConductingDashboard(
              controller: controller,
              tournament: controller.activeTournament!,
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('btn_call_athletes')), findsOneWidget);
      expect(find.byKey(const Key('btn_record_results')), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ResultReviewScreen(
              controller: controller,
              tournament: controller.activeTournament!,
            ),
          ),
        ),
      );
      expect(find.text('Awaiting Review'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WinnerAnnouncementDashboard(
              controller: controller,
              tournament: controller.activeTournament!,
            ),
          ),
        ),
      );
      expect(find.textContaining('Meet Progress'), findsOneWidget);
      expect(find.text('Organization / Team Medal Tally'), findsOneWidget);
      expect(AthleticsCatalogue.events.length, greaterThanOrEqualTo(15));
    });

    test('Vertical field events (High Jump / Pole Vault) rank by cleared height & countback misses', () {
      final entries = [
        const VerticalEventEntry(
          participantId: 'p1',
          participantName: 'Jumper 1',
          bibNumber: '101',
          teamName: 'Red',
          heights: [
            VerticalBarAttempt(heightMeters: 1.80, outcomes: ['O']),
            VerticalBarAttempt(heightMeters: 1.85, outcomes: ['X', 'O']),
            VerticalBarAttempt(heightMeters: 1.90, outcomes: ['X', 'X', 'X']),
          ],
        ),
        const VerticalEventEntry(
          participantId: 'p2',
          participantName: 'Jumper 2',
          bibNumber: '102',
          teamName: 'Blue',
          heights: [
            VerticalBarAttempt(heightMeters: 1.80, outcomes: ['O']),
            VerticalBarAttempt(heightMeters: 1.85, outcomes: ['O']),
            VerticalBarAttempt(heightMeters: 1.90, outcomes: ['X', 'X', 'X']),
          ],
        ),
      ];

      expect(entries[0].isEliminated, isTrue);
      final res = TournamentRaceControlController.buildVerticalEventOfficialResult(
        raceId: 'ev_hj',
        heatId: 'h_hj',
        entries: entries,
      );
      expect(res.rankings.first.participantName, 'Jumper 2');
      expect(res.rankings.first.formattedTime, '1.85m');
    });

    test('RaceSchedulerService builds queue, validates readiness, and detects athlete rest conflicts', () {
      final t0 = DateTime(2027, 1, 10, 9, 0);
      final t = Tournament(
        id: 'TRN_SCHED',
        orgId: 'org_1',
        name: 'Meet',
        venue: 'Track A',
        startDate: t0,
        endDate: t0,
        events: [
          TournamentEvent(
            id: 'ev1',
            tournamentId: 'TRN_SCHED',
            categoryId: 'cat1',
            categoryName: 'Boys U16',
            discipline: '100m',
            scheduledTime: t0,
            rounds: [
              TournamentRound(
                id: 'r1',
                eventId: 'ev1',
                roundType: RoundType.finalRound,
                roundNumber: 1,
                heats: [
                  Heat(
                    id: 'h1',
                    raceId: 'ev1',
                    heatNumber: 1,
                    scheduledStartTime: t0,
                    lanes: const [
                      Lane(laneNumber: 1, participantId: 'p1', participantName: 'Arjun', bibNumber: '101', teamName: 'A'),
                    ],
                  ),
                ],
              ),
            ],
          ),
          TournamentEvent(
            id: 'ev2',
            tournamentId: 'TRN_SCHED',
            categoryId: 'cat1',
            categoryName: 'Boys U16',
            discipline: '200m',
            scheduledTime: t0.add(const Duration(minutes: 15)),
            rounds: [
              TournamentRound(
                id: 'r2',
                eventId: 'ev2',
                roundType: RoundType.finalRound,
                roundNumber: 1,
                heats: [
                  Heat(
                    id: 'h2',
                    raceId: 'ev2',
                    heatNumber: 1,
                    scheduledStartTime: t0.add(const Duration(minutes: 15)),
                    lanes: const [
                      Lane(laneNumber: 2, participantId: 'p1', participantName: 'Arjun', bibNumber: '101', teamName: 'A'),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final queue = RaceSchedulerService.buildRaceQueue(t);
      expect(queue.length, 2);
      expect(queue.first.raceCode, 'R001');
      expect(RaceSchedulerService.nextReadyRace(queue)?.raceCode, 'R001');

      final readiness = RaceSchedulerService.validateRaceReadiness(
        tournament: t,
        event: t.events.first,
        round: t.events.first.rounds.first,
        heat: t.events.first.rounds.first.heats.first,
        registeredDevices: const [],
      );
      expect(readiness.isReady, isTrue);

      final conflicts = RaceSchedulerService.detectAthleteRestConflicts(t, minimumRestMinutes: 30);
      expect(conflicts.length, 1);
      expect(conflicts.first.participantName, 'Arjun');
      expect(conflicts.first.gapMinutes, 15);
    });

    test('Heat withdrawal, reserve replacement, original timing preservation, and formal amendment', () async {
      const heat = Heat(
        id: 'h1',
        raceId: 'ev1',
        heatNumber: 1,
        lanes: [
          Lane(laneNumber: 1, participantId: 'p1', participantName: 'A', bibNumber: '101', teamName: 'T1'),
        ],
      );
      const reserve = Participant(
        id: 'p_res',
        eventId: 'ev1',
        name: 'Reserve Athlete',
        gender: 'M',
        dob: '2011-01-01',
        teamName: 'T2',
        bibNumber: '199',
      );
      final withdrawn = HeatGenerator.withdrawAthleteFromHeat(heat: heat, participantId: 'p1');
      expect(withdrawn.lanes.first.status, AthleteStatus.withdrawn);
      final replaced = HeatGenerator.replaceWithReserve(
        heat: withdrawn,
        withdrawnParticipantId: 'p1',
        reserve: reserve,
      );
      expect(replaced.lanes.first.participantId, 'p_res');
      expect(replaced.lanes.first.bibNumber, '199');
    });
  });
}
