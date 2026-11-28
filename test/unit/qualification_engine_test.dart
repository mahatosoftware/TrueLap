import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/fixtures/qualification_engine.dart';

void main() {
  group('QualificationEngine Tests (Q + q progression)', () {
    const String testRaceId = 'race_100m_u16';

    final testHeats = [
      Heat(
        id: 'heat_1',
        raceId: testRaceId,
        heatNumber: 1,
        lanes: const [
          Lane(laneNumber: 1, participantId: 'p1', bibNumber: '101', participantName: 'Runner 1', teamName: 'Alpha'),
          Lane(laneNumber: 2, participantId: 'p2', bibNumber: '102', participantName: 'Runner 2', teamName: 'Beta'),
          Lane(laneNumber: 3, participantId: 'p3', bibNumber: '103', participantName: 'Runner 3', teamName: 'Gamma'),
        ],
      ),
      Heat(
        id: 'heat_2',
        raceId: testRaceId,
        heatNumber: 2,
        lanes: const [
          Lane(laneNumber: 1, participantId: 'p4', bibNumber: '104', participantName: 'Runner 4', teamName: 'Delta'),
          Lane(laneNumber: 2, participantId: 'p5', bibNumber: '105', participantName: 'Runner 5', teamName: 'Alpha'),
          Lane(laneNumber: 3, participantId: 'p6', bibNumber: '106', participantName: 'Runner 6', teamName: 'Beta'),
        ],
      ),
    ];

    final testParticipants = [
      const Participant(id: 'p1', eventId: 'e1', name: 'Runner 1', gender: 'M', dob: '2008-01-01', teamName: 'Alpha', bibNumber: '101'),
      const Participant(id: 'p2', eventId: 'e1', name: 'Runner 2', gender: 'M', dob: '2008-02-01', teamName: 'Beta', bibNumber: '102'),
      const Participant(id: 'p3', eventId: 'e1', name: 'Runner 3', gender: 'M', dob: '2008-03-01', teamName: 'Gamma', bibNumber: '103'),
      const Participant(id: 'p4', eventId: 'e1', name: 'Runner 4', gender: 'M', dob: '2008-04-01', teamName: 'Delta', bibNumber: '104'),
      const Participant(id: 'p5', eventId: 'e1', name: 'Runner 5', gender: 'M', dob: '2008-05-01', teamName: 'Alpha', bibNumber: '105'),
      const Participant(id: 'p6', eventId: 'e1', name: 'Runner 6', gender: 'M', dob: '2008-06-01', teamName: 'Beta', bibNumber: '106'),
    ];

    test('Returns not ready when heats are incomplete', () {
      final partialResults = [
        OfficialResult(
          id: 'res_1',
          raceId: testRaceId,
          heatId: 'heat_1',
          version: 1,
          refereeUserId: 'ref_1',
          refereeSignature: 'sig',
          signedAt: DateTime.now(),
          rankings: const [
            RankedAthlete(rank: 1, laneNumber: 1, bibNumber: '101', participantName: 'Runner 1', teamName: 'Alpha', elapsedMillis: 11200, formattedTime: '11.20s'),
          ],
        ),
      ];

      final outcome = QualificationEngine.evaluateQualification(
        heatsInRound: testHeats,
        completedResults: partialResults,
        rule: const QualificationRule(type: QualificationType.topNPlusFastestRemaining, qualifiersPerHeat: 1, fastestAdditionalCount: 1),
      );

      expect(outcome.isReady, isFalse);
      expect(outcome.missingHeatIds, contains('heat_2'));
    });

    test('Correctly selects Q direct qualifiers and q fastest qualifiers', () {
      final fullResults = [
        // Heat 1: 101 (11.20s - 1st), 102 (11.50s - 2nd), 103 (11.90s - 3rd)
        OfficialResult(
          id: 'res_1',
          raceId: testRaceId,
          heatId: 'heat_1',
          version: 1,
          refereeUserId: 'ref_1',
          refereeSignature: 'sig',
          signedAt: DateTime.now(),
          rankings: const [
            RankedAthlete(rank: 1, laneNumber: 1, bibNumber: '101', participantName: 'Runner 1', teamName: 'Alpha', elapsedMillis: 11200, formattedTime: '11.20s'),
            RankedAthlete(rank: 2, laneNumber: 2, bibNumber: '102', participantName: 'Runner 2', teamName: 'Beta', elapsedMillis: 11500, formattedTime: '11.50s'),
            RankedAthlete(rank: 3, laneNumber: 3, bibNumber: '103', participantName: 'Runner 3', teamName: 'Gamma', elapsedMillis: 11900, formattedTime: '11.90s'),
          ],
        ),
        // Heat 2: 104 (11.10s - 1st), 105 (11.40s - 2nd), 106 (11.80s - 3rd)
        OfficialResult(
          id: 'res_2',
          raceId: testRaceId,
          heatId: 'heat_2',
          version: 1,
          refereeUserId: 'ref_1',
          refereeSignature: 'sig',
          signedAt: DateTime.now(),
          rankings: const [
            RankedAthlete(rank: 1, laneNumber: 1, bibNumber: '104', participantName: 'Runner 4', teamName: 'Delta', elapsedMillis: 11100, formattedTime: '11.10s'),
            RankedAthlete(rank: 2, laneNumber: 2, bibNumber: '105', participantName: 'Runner 5', teamName: 'Alpha', elapsedMillis: 11400, formattedTime: '11.40s'),
            RankedAthlete(rank: 3, laneNumber: 3, bibNumber: '106', participantName: 'Runner 6', teamName: 'Beta', elapsedMillis: 11800, formattedTime: '11.80s'),
          ],
        ),
      ];

      // Rule: Top 1 per heat (Q=1) + Next 2 fastest across heats (q=2) -> Total 4 qualifiers
      final outcome = QualificationEngine.evaluateQualification(
        heatsInRound: testHeats,
        completedResults: fullResults,
        rule: const QualificationRule(
          type: QualificationType.topNPlusFastestRemaining,
          qualifiersPerHeat: 1,
          fastestAdditionalCount: 2,
        ),
      );

      expect(outcome.isReady, isTrue);
      expect(outcome.directQualifiers.length, equals(2));
      expect(outcome.directQualifiers.map((q) => q.athlete.bibNumber), containsAll(['101', '104']));
      expect(outcome.directQualifiers.every((q) => q.qualificationMark == 'Q'), isTrue);

      // Remaining candidates: 105 (11400ms), 102 (11500ms), 106 (11800ms), 103 (11900ms)
      // Top 2 fastest: 105 (11.40s) and 102 (11.50s)
      expect(outcome.timeQualifiers.length, equals(2));
      expect(outcome.timeQualifiers.map((q) => q.athlete.bibNumber), containsAll(['105', '102']));
      expect(outcome.timeQualifiers.every((q) => q.qualificationMark == 'q'), isTrue);

      // Total qualifiers = 4
      expect(outcome.allQualifiers.length, equals(4));

      // Non qualifiers: 106 and 103
      expect(outcome.nonQualifiers.length, equals(2));
      expect(outcome.nonQualifiers.map((nq) => nq.bibNumber), containsAll(['106', '103']));
    });

    test('Generates next round final heat with assigned preferred lanes and seed times', () {
      final fullResults = [
        OfficialResult(
          id: 'res_1',
          raceId: testRaceId,
          heatId: 'heat_1',
          version: 1,
          refereeUserId: 'ref_1',
          refereeSignature: 'sig',
          signedAt: DateTime.now(),
          rankings: const [
            RankedAthlete(rank: 1, laneNumber: 1, bibNumber: '101', participantName: 'Runner 1', teamName: 'Alpha', elapsedMillis: 11200, formattedTime: '11.20s'),
            RankedAthlete(rank: 2, laneNumber: 2, bibNumber: '102', participantName: 'Runner 2', teamName: 'Beta', elapsedMillis: 11500, formattedTime: '11.50s'),
          ],
        ),
        OfficialResult(
          id: 'res_2',
          raceId: testRaceId,
          heatId: 'heat_2',
          version: 1,
          refereeUserId: 'ref_1',
          refereeSignature: 'sig',
          signedAt: DateTime.now(),
          rankings: const [
            RankedAthlete(rank: 1, laneNumber: 1, bibNumber: '104', participantName: 'Runner 4', teamName: 'Delta', elapsedMillis: 11100, formattedTime: '11.10s'),
            RankedAthlete(rank: 2, laneNumber: 2, bibNumber: '105', participantName: 'Runner 5', teamName: 'Alpha', elapsedMillis: 11400, formattedTime: '11.40s'),
          ],
        ),
      ];

      final outcome = QualificationEngine.evaluateQualification(
        heatsInRound: testHeats,
        completedResults: fullResults,
        rule: const QualificationRule(type: QualificationType.topNPlusFastestRemaining, qualifiersPerHeat: 2, fastestAdditionalCount: 0),
      );

      final nextRoundHeats = QualificationEngine.generateNextRoundHeats(
        raceId: testRaceId,
        targetRoundId: 'round_final',
        targetRoundType: RoundType.finalRound,
        outcome: outcome,
        originalParticipants: testParticipants,
        laneCount: 8,
      );

      expect(nextRoundHeats.length, equals(1));
      final finalHeat = nextRoundHeats.first;
      expect(finalHeat.roundId, equals('round_final'));
      expect(finalHeat.roundType, equals(RoundType.finalRound));
      expect(finalHeat.lanes.length, equals(4));

      // Check preferred lanes assigned: 4, 5, 3, 6
      final assignedLanes = finalHeat.lanes.map((l) => l.laneNumber).toList();
      expect(assignedLanes, containsAll([3, 4, 5, 6]));
    });
  });
}
