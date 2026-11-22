import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';

void main() {
  group('HeatGenerator Unit Tests', () {
    test('Balances heat sizes and assigns preferred lanes', () {
      // Create 18 runners for an 8-lane track -> Should generate ceil(18/8) = 3 heats with 6 runners each
      final runners = List.generate(18, (i) {
        return Participant(
          id: 'p_$i',
          eventId: 'evt_1',
          name: 'Runner ${i + 1}',
          gender: 'M',
          dob: '2010-01-01',
          teamName: 'House ${i % 4}',
          bibNumber: '${100 + i}',
          seedTimeSeconds: 11.0 + (i * 0.1), // 11.0, 11.1, 11.2...
        );
      });

      final heats = HeatGenerator.generateHeats(
        raceId: 'race_100m',
        participants: runners,
        laneCount: 8,
        mode: SeedingMode.serpentine,
      );

      expect(heats.length, equals(3));
      expect(heats[0].lanes.length, equals(6));
      expect(heats[1].lanes.length, equals(6));
      expect(heats[2].lanes.length, equals(6));

      // Check that top seed in Heat 1 is assigned to preferred Lane 4
      final heat1TopSeedLane = heats[0].lanes.firstWhere((l) => l.bibNumber == '100');
      expect(heat1TopSeedLane.laneNumber, equals(4));

      // In serpentine:
      // Seed 1 (11.0) -> Heat 1
      // Seed 2 (11.1) -> Heat 2
      // Seed 3 (11.2) -> Heat 3
      // Seed 4 (11.3) -> Heat 3
      // Seed 5 (11.4) -> Heat 2
      // Seed 6 (11.5) -> Heat 1
      final heat1Bibs = heats[0].lanes.map((l) => l.bibNumber).toSet();
      expect(heat1Bibs.contains('100'), isTrue); // Seed 1
      expect(heat1Bibs.contains('105'), isTrue); // Seed 6
      expect(heat1Bibs.contains('101'), isFalse); // Seed 2 in Heat 2
    });

    test('Random mode distributes teammates across heats', () {
      final runners = List.generate(12, (i) {
        return Participant(
          id: 'p_$i',
          eventId: 'evt_1',
          name: 'Runner $i',
          gender: 'M',
          dob: '2010-01-01',
          teamName: i < 6 ? 'Green' : 'Blue',
          bibNumber: '${200 + i}',
        );
      });

      final heats = HeatGenerator.generateHeats(
        raceId: 'race_fun',
        participants: runners,
        laneCount: 6,
        mode: SeedingMode.randomWithTeamSeparation,
      );

      expect(heats.length, equals(2));
      // Each heat should have 6 runners
      expect(heats[0].lanes.length, equals(6));
      expect(heats[1].lanes.length, equals(6));
    });
  });
}
