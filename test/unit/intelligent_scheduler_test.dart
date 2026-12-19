import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/schedule_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/intelligent_scheduler_service.dart';

void main() {
  final day1 = DateTime(2026, 6, 10);
  final day2 = DateTime(2026, 6, 11);

  group('IntelligentSchedulerService Duration Estimation', () {
    test('scales duration across sprint, distance, relay, and field events', () {
      const sprint = TournamentEvent(
        id: 'ev_100',
        tournamentId: 'T1',
        categoryId: 'c1',
        categoryName: 'Boys U16',
        discipline: '100m Sprint',
        distanceMeters: 100,
      );
      const distance = TournamentEvent(
        id: 'ev_1500',
        tournamentId: 'T1',
        categoryId: 'c1',
        categoryName: 'Boys U16',
        discipline: '1500m Run',
        distanceMeters: 1500,
      );
      const relay = TournamentEvent(
        id: 'ev_4x100',
        tournamentId: 'T1',
        categoryId: 'c1',
        categoryName: 'Boys U16',
        discipline: '4x100m Relay',
        distanceMeters: 400,
        isRelay: true,
      );
      const longJump = TournamentEvent(
        id: 'ev_lj',
        tournamentId: 'T1',
        categoryId: 'c1',
        categoryName: 'Boys U16',
        discipline: 'Long Jump',
        isFieldEvent: true,
        defaultAttempts: 3,
      );

      final est100 = IntelligentSchedulerService.estimateSlotDuration(event: sprint, participantCount: 8);
      final est1500 = IntelligentSchedulerService.estimateSlotDuration(event: distance, participantCount: 12);
      final estRelay = IntelligentSchedulerService.estimateSlotDuration(event: relay, participantCount: 8);
      final estLj = IntelligentSchedulerService.estimateSlotDuration(event: longJump, participantCount: 10);

      expect(est100.totalMinutes, lessThan(est1500.totalMinutes));
      expect(estRelay.totalMinutes, greaterThan(est100.totalMinutes));
      expect(estLj.totalMinutes, greaterThan(est1500.totalMinutes));
      expect(estLj.breakdown, contains('10 athletes'));
    });
  });

  group('IntelligentSchedulerService Draft Generation & Validation', () {
    test('schedules prelims before provisional final with progression gap and runs field in parallel', () {
      const h1 = Heat(
        id: 'h1',
        raceId: 'ev_100',
        heatNumber: 1,
        lanes: [
          Lane(laneNumber: 4, participantId: 'p1', participantName: 'A', bibNumber: '1', teamName: 'Red'),
        ],
      );
      const h2 = Heat(
        id: 'h2',
        raceId: 'ev_100',
        heatNumber: 2,
        lanes: [
          Lane(laneNumber: 4, participantId: 'p2', participantName: 'B', bibNumber: '2', teamName: 'Blue'),
        ],
      );
      const trackEv = TournamentEvent(
        id: 'ev_100',
        tournamentId: 'T1',
        categoryId: 'c1',
        categoryName: 'Boys U16',
        discipline: '100m Sprint',
        distanceMeters: 100,
        rounds: [
          TournamentRound(
            id: 'r1',
            eventId: 'ev_100',
            roundType: RoundType.preliminary,
            roundNumber: 1,
            heats: [h1, h2],
          ),
        ],
      );
      const ljHeat = Heat(
        id: 'lj_h1',
        raceId: 'ev_lj',
        heatNumber: 1,
        lanes: [
          Lane(laneNumber: 1, participantId: 'p3', participantName: 'C', bibNumber: '3', teamName: 'Green'),
        ],
      );
      const fieldEv = TournamentEvent(
        id: 'ev_lj',
        tournamentId: 'T1',
        categoryId: 'c1',
        categoryName: 'Boys U16',
        discipline: 'Long Jump',
        isFieldEvent: true,
        facilityName: 'Long Jump Pit A',
        rounds: [
          TournamentRound(
            id: 'lj_r1',
            eventId: 'ev_lj',
            roundType: RoundType.finalRound,
            roundNumber: 1,
            heats: [ljHeat],
          ),
        ],
      );

      final tournament = Tournament(
        id: 'T1',
        orgId: 'ORG1',
        name: 'Meet',
        venue: 'Stadium',
        startDate: day1,
        endDate: day2,
        events: const [trackEv, fieldEv],
      );

      final schedule = IntelligentSchedulerService.generateDraftSchedule(
        tournament: tournament,
        configOverride: TournamentScheduleConfig(
          startDate: day1,
          endDate: day2,
          minRoundProgressionGapMinutes: 45,
          minAthleteRestMinutes: 30,
        ),
      );

      expect(schedule.hasBlockingErrors, isFalse);

      final sH1 = schedule.slots.firstWhere((s) => s.heatId == 'h1');
      final sH2 = schedule.slots.firstWhere((s) => s.heatId == 'h2');
      final sProvFinal = schedule.slots.firstWhere((s) => s.id == 'slot_ev_100_provisional_final');
      final sField = schedule.slots.firstWhere((s) => s.heatId == 'lj_h1');

      expect(sProvFinal.isProvisional, isTrue);
      expect(sProvFinal.dependsOnSlotIds, containsAll([sH1.id, sH2.id]));
      expect(sProvFinal.startTime.difference(sH2.endTime).inMinutes, greaterThanOrEqualTo(45));
      // Field event runs in parallel with track heats on its own pit
      expect(sField.startTime, sH1.startTime);
    });

    test('enforces athlete minimum rest interval between two different events', () {
      const ev1 = TournamentEvent(
        id: 'ev1',
        tournamentId: 'T1',
        categoryId: 'c1',
        categoryName: 'Boys U16',
        discipline: '100m Sprint',
        distanceMeters: 100,
        rounds: [
          TournamentRound(
            id: 'r1',
            eventId: 'ev1',
            roundType: RoundType.finalRound,
            roundNumber: 1,
            heats: [
              Heat(
                id: 'e1_h1',
                raceId: 'ev1',
                heatNumber: 1,
                lanes: [
                  Lane(laneNumber: 4, participantId: 'ath_shared', participantName: 'Same Athlete', bibNumber: '10', teamName: 'Red'),
                ],
              ),
            ],
          ),
        ],
      );
      const ev2 = TournamentEvent(
        id: 'ev2',
        tournamentId: 'T1',
        categoryId: 'c1',
        categoryName: 'Boys U16',
        discipline: '200m Sprint',
        distanceMeters: 200,
        rounds: [
          TournamentRound(
            id: 'r2',
            eventId: 'ev2',
            roundType: RoundType.finalRound,
            roundNumber: 1,
            heats: [
              Heat(
                id: 'e2_h1',
                raceId: 'ev2',
                heatNumber: 1,
                lanes: [
                  Lane(laneNumber: 4, participantId: 'ath_shared', participantName: 'Same Athlete', bibNumber: '10', teamName: 'Red'),
                ],
              ),
            ],
          ),
        ],
      );

      final tournament = Tournament(
        id: 'T1',
        orgId: 'ORG1',
        name: 'Meet',
        venue: 'Stadium',
        startDate: day1,
        endDate: day1,
        events: const [ev1, ev2],
      );

      final schedule = IntelligentSchedulerService.generateDraftSchedule(
        tournament: tournament,
        configOverride: TournamentScheduleConfig(
          startDate: day1,
          endDate: day1,
          minAthleteRestMinutes: 30,
        ),
      );

      final s1 = schedule.slots.firstWhere((s) => s.heatId == 'e1_h1');
      final s2 = schedule.slots.firstWhere((s) => s.heatId == 'e2_h1');
      expect(s2.startTime.difference(s1.endTime).inMinutes, greaterThanOrEqualTo(30));
      expect(schedule.conflicts, isEmpty);
    });

    test('detects facility double-booking conflict after manual move and blocks publish', () {
      const ev1 = TournamentEvent(
        id: 'ev1',
        tournamentId: 'T1',
        categoryId: 'c1',
        categoryName: 'Boys U16',
        discipline: '100m Sprint',
        rounds: [
          TournamentRound(
            id: 'r1',
            eventId: 'ev1',
            roundType: RoundType.finalRound,
            roundNumber: 1,
            heats: [
              Heat(id: 'e1_h1', raceId: 'ev1', heatNumber: 1, lanes: []),
            ],
          ),
        ],
      );
      const ev2 = TournamentEvent(
        id: 'ev2',
        tournamentId: 'T1',
        categoryId: 'c1',
        categoryName: 'Girls U16',
        discipline: '100m Sprint',
        rounds: [
          TournamentRound(
            id: 'r2',
            eventId: 'ev2',
            roundType: RoundType.finalRound,
            roundNumber: 1,
            heats: [
              Heat(id: 'e2_h1', raceId: 'ev2', heatNumber: 1, lanes: []),
            ],
          ),
        ],
      );

      final tournament = Tournament(
        id: 'T1',
        orgId: 'ORG1',
        name: 'Meet',
        venue: 'Stadium',
        startDate: day1,
        endDate: day1,
        events: const [ev1, ev2],
      );

      final draft = IntelligentSchedulerService.generateDraftSchedule(tournament: tournament);
      final s1 = draft.slots.firstWhere((s) => s.heatId == 'e1_h1');
      final s2 = draft.slots.firstWhere((s) => s.heatId == 'e2_h1');

      final conflicted = IntelligentSchedulerService.moveSlot(
        schedule: draft,
        slotId: s2.id,
        newStartTime: s1.startTime,
      );
      expect(conflicted.hasBlockingErrors, isTrue);
      expect(
        conflicted.conflicts.any((c) => c.type == ScheduleConflictType.facilityDoubleBooking),
        isTrue,
      );
      expect(
        () => IntelligentSchedulerService.publishSchedule(
          schedule: conflicted,
          publishedBy: 'Organizer',
        ),
        throwsStateError,
      );
    });
  });
}
