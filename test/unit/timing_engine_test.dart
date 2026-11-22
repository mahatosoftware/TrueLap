import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/timing/timing_engine.dart';

void main() {
  group('TimingEngine Unit Tests', () {
    test('Formats elapsed milliseconds to track standards accurately', () {
      expect(TimingEngine.formatElapsed(11428), equals('11.428'));
      expect(TimingEngine.formatElapsed(65120), equals('01:05.120'));
      expect(TimingEngine.formatElapsed(0), equals('00.000'));
      expect(TimingEngine.formatElapsed(-50), equals('00:00.000'));
    });

    test('Calculates rankings, points, and detects close finish requiring review', () {
      final lanes = [
        const Lane(
          laneNumber: 3,
          participantId: 'p_1',
          participantName: 'Runner A',
          bibNumber: '101',
          teamName: 'Green House',
        ),
        const Lane(
          laneNumber: 4,
          participantId: 'p_2',
          participantName: 'Runner B',
          bibNumber: '102',
          teamName: 'Blue House',
        ),
        const Lane(
          laneNumber: 2,
          participantId: 'p_3',
          participantName: 'Runner C',
          bibNumber: '103',
          teamName: 'Red House',
        ),
      ];

      // Runner A: 11.420s with +/- 15ms uncertainty
      // Runner B: 11.430s with +/- 15ms uncertainty -> Overlap with Runner A!
      // Runner C: 11.600s with +/- 10ms uncertainty -> Clear 3rd
      final now = DateTime.now();
      final observations = [
        TimingObservation(
          id: 'o_1',
          raceId: 'race_1',
          heatId: 'heat_1',
          laneNumber: 3,
          bibNumber: '101',
          source: TimingSourceType.manualJudgeTap,
          elapsedMillis: 11420,
          uncertaintyMillis: 15.0,
          recordedAt: now,
        ),
        TimingObservation(
          id: 'o_2',
          raceId: 'race_1',
          heatId: 'heat_1',
          laneNumber: 4,
          bibNumber: '102',
          source: TimingSourceType.manualJudgeTap,
          elapsedMillis: 11430,
          uncertaintyMillis: 15.0,
          recordedAt: now,
        ),
        TimingObservation(
          id: 'o_3',
          raceId: 'race_1',
          heatId: 'heat_1',
          laneNumber: 2,
          bibNumber: '103',
          source: TimingSourceType.infraredPhotocell,
          elapsedMillis: 11600,
          uncertaintyMillis: 10.0,
          recordedAt: now,
        ),
      ];

      final result = TimingEngine.calculateRankings(
        lanes: lanes,
        observations: observations,
      );

      // Verify close finish detected for Lane 3 and Lane 4
      expect(result.hasCloseFinishReviewRequired, isTrue);
      expect(result.lanesRequiringReview, equals([3, 4]));

      // Verify points allocation (1st: 10pts, 2nd: 7pts, 3rd: 5pts)
      expect(result.rankings[0].rank, equals(1));
      expect(result.rankings[0].bibNumber, equals('101'));
      expect(result.rankings[0].points, equals(10));

      expect(result.rankings[1].rank, equals(2));
      expect(result.rankings[1].bibNumber, equals('102'));
      expect(result.rankings[1].points, equals(7));

      expect(result.rankings[2].rank, equals(3));
      expect(result.rankings[2].bibNumber, equals('103'));
      expect(result.rankings[2].points, equals(5));
    });

    test('Generates deterministic SHA-256 referee signature', () {
      final now = DateTime.utc(2026, 11, 22, 12, 0, 0);
      final rankings = [
        const RankedAthlete(
          rank: 1,
          laneNumber: 3,
          bibNumber: '101',
          participantName: 'Runner A',
          teamName: 'Green House',
          elapsedMillis: 11420,
          formattedTime: '11.420',
          points: 10,
        ),
      ];

      final sig1 = TimingEngine.generateRefereeSignature(
        raceId: 'race_1',
        heatId: 'heat_1',
        refereeUserId: 'ref_007',
        refereePin: '1234',
        rankings: rankings,
        signedAt: now,
      );

      final sig2 = TimingEngine.generateRefereeSignature(
        raceId: 'race_1',
        heatId: 'heat_1',
        refereeUserId: 'ref_007',
        refereePin: '1234',
        rankings: rankings,
        signedAt: now,
      );

      expect(sig1, isNotEmpty);
      expect(sig1, equals(sig2)); // Deterministic!
    });
  });
}
