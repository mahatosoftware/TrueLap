import 'dart:math';
import 'package:truelap/core/constants/app_constants.dart';
import 'package:truelap/core/models/domain_models.dart';

enum SeedingMode {
  serpentine, // Seed times sorted zigzag
  randomWithTeamSeparation, // Random draw avoiding teammates in same heat
}

class HeatGenerator {
  /// Generates balanced heats with lane assignments based on chosen seeding mode.
  static List<Heat> generateHeats({
    required String raceId,
    required List<Participant> participants,
    int laneCount = 8,
    SeedingMode mode = SeedingMode.serpentine,
  }) {
    if (participants.isEmpty) return [];

    final activeParticipants = participants
        .where((p) => p.status != AthleteStatus.withdrawn && p.status != AthleteStatus.dns)
        .toList();

    final totalRunners = activeParticipants.length;
    // Calculate balanced number of heats
    final numberOfHeats = (totalRunners / laneCount).ceil();
    if (numberOfHeats == 0) return [];

    // Distribute participants across heats
    final List<List<Participant>> heatBuckets = List.generate(numberOfHeats, (_) => []);

    if (mode == SeedingMode.serpentine) {
      // Sort by seed time (fastest first). If no seed time, random/alphabetical
      final sorted = List<Participant>.from(activeParticipants)
        ..sort((a, b) {
          final timeA = a.seedTimeSeconds ?? 999.0;
          final timeB = b.seedTimeSeconds ?? 999.0;
          return timeA.compareTo(timeB);
        });

      // Zig-zag serpentine distribution
      // Heat 1: 1, 6, 7...
      // Heat 2: 2, 5, 8...
      // Heat 3: 3, 4, 9...
      int bucket = 0;
      bool forward = true;

      for (int i = 0; i < sorted.length; i++) {
        heatBuckets[bucket].add(sorted[i]);

        if (forward) {
          if (bucket == numberOfHeats - 1) {
            forward = false;
          } else {
            bucket++;
          }
        } else {
          if (bucket == 0) {
            forward = true;
          } else {
            bucket--;
          }
        }
      }
    } else {
      // Random draw with team separation
      final shuffled = List<Participant>.from(activeParticipants)..shuffle(Random(42));
      // Group by team
      final Map<String, List<Participant>> teamMap = {};
      for (final p in shuffled) {
        teamMap.putIfAbsent(p.teamName, () => []).add(p);
      }

      int currentHeat = 0;
      for (final teamMembers in teamMap.values) {
        for (final member in teamMembers) {
          heatBuckets[currentHeat % numberOfHeats].add(member);
          currentHeat++;
        }
      }
    }

    // Now assign lanes within each heat according to World Athletics preferred lanes
    // Preferred order: Lane 4, 5, 3, 6, 2, 7, 1, 8
    final lanePriority = AppConstants.preferredLanesPriority.where((l) => l <= laneCount).toList();

    final List<Heat> heats = [];
    for (int h = 0; h < numberOfHeats; h++) {
      final bucket = heatBuckets[h];
      final List<Lane> assignedLanes = [];

      // Sort athletes in bucket by rank/seed within this heat
      bucket.sort((a, b) => (a.seedTimeSeconds ?? 999.0).compareTo(b.seedTimeSeconds ?? 999.0));

      for (int i = 0; i < bucket.length; i++) {
        final assignedLaneNumber = i < lanePriority.length ? lanePriority[i] : (i + 1);
        final participant = bucket[i];

        assignedLanes.add(Lane(
          laneNumber: assignedLaneNumber,
          participantId: participant.id,
          participantName: participant.name,
          bibNumber: participant.bibNumber,
          teamName: participant.teamName,
          teamColorHex: participant.teamColorHex,
          status: AthleteStatus.checkedIn,
        ));
      }

      // Sort lanes sequentially 1..8 for UI consistency
      assignedLanes.sort((a, b) => a.laneNumber.compareTo(b.laneNumber));

      heats.add(Heat(
        id: '${raceId}_heat_${h + 1}',
        raceId: raceId,
        heatNumber: h + 1,
        lanes: assignedLanes,
        status: 'SCHEDULED',
      ));
    }

    return heats;
  }
}
