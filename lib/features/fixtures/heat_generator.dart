import 'dart:math';
import 'package:truelap/core/constants/app_constants.dart';
import 'package:truelap/core/constants/athletics_catalogue.dart';
import 'package:truelap/core/models/domain_models.dart';

enum SeedingMode {
  serpentine, // Performance seeding (zigzag)
  randomWithTeamSeparation, // Team separation draw
  randomDraw, // Pure random draw
}

class HeatGenerator {
  /// Recommends a balanced heat plan for an event based on participant count and track capacity.
  static ({bool requiresHeats, int heatsCount, RoundType initialRoundType}) planHeats({
    required int participantCount,
    int laneCount = 8,
    int? maxAthletesPerHeat,
    bool laneBased = true,
  }) {
    if (participantCount <= 0) {
      return (requiresHeats: false, heatsCount: 0, initialRoundType: RoundType.finalRound);
    }
    final cap = (maxAthletesPerHeat != null && maxAthletesPerHeat > 0)
        ? (laneBased ? min(maxAthletesPerHeat, laneCount) : maxAthletesPerHeat)
        : laneCount;
    if (cap <= 0) {
      return (requiresHeats: false, heatsCount: 1, initialRoundType: RoundType.finalRound);
    }
    final heatsCount = (participantCount / cap).ceil();
    return (
      requiresHeats: heatsCount > 1,
      heatsCount: heatsCount,
      initialRoundType: heatsCount <= 1 ? RoundType.finalRound : RoundType.preliminary,
    );
  }

  /// Creates an empty manual heat shell for organizer customization.
  static Heat createEmptyHeat({
    required String raceId,
    required String roundId,
    required RoundType roundType,
    required int heatNumber,
    required int totalHeats,
  }) {
    return Heat(
      id: '${raceId}_${roundId}_heat_$heatNumber',
      raceId: raceId,
      heatNumber: heatNumber,
      lanes: const [],
      status: 'SCHEDULED',
      roundId: roundId,
      roundType: roundType,
      totalHeats: totalHeats,
    );
  }

  /// Generates balanced heats with lane assignments based on chosen seeding mode.
  static List<Heat> generateHeats({
    required String raceId,
    required List<Participant> participants,
    int laneCount = 8,
    int? maxAthletesPerHeat,
    bool laneBased = true,
    List<int>? laneNumbers,
    LaneAssignmentRule laneRule = LaneAssignmentRule.centerOutward,
    SeedingMode mode = SeedingMode.serpentine,
    int? randomSeed,
  }) {
    if (participants.isEmpty) return [];

    // Deduplicate participants by id so no athlete appears in multiple heats
    final seenIds = <String>{};
    final activeParticipants = participants.where((p) {
      if (p.status == AthleteStatus.withdrawn || p.status == AthleteStatus.dns) {
        return false;
      }
      return seenIds.add(p.id);
    }).toList();

    final effectiveMaxPerHeat = (maxAthletesPerHeat != null && maxAthletesPerHeat > 0)
        ? (laneBased ? min(maxAthletesPerHeat, laneCount) : maxAthletesPerHeat)
        : laneCount;
    if (effectiveMaxPerHeat <= 0) return [];

    final totalRunners = activeParticipants.length;
    // Calculate balanced number of heats
    final numberOfHeats = (totalRunners / effectiveMaxPerHeat).ceil();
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
    } else if (mode == SeedingMode.randomDraw) {
      final shuffled = List<Participant>.from(activeParticipants)
        ..shuffle(randomSeed != null ? Random(randomSeed) : Random(42));
      for (int i = 0; i < shuffled.length; i++) {
        heatBuckets[i % numberOfHeats].add(shuffled[i]);
      }
    } else {
      // Random draw with team separation
      final shuffled = List<Participant>.from(activeParticipants)
        ..shuffle(randomSeed != null ? Random(randomSeed) : Random(42));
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
    final allowedLanes = (laneNumbers != null && laneNumbers.isNotEmpty)
        ? laneNumbers
        : List.generate(laneCount, (i) => i + 1);
    final bool useCenterOutward = laneBased && laneRule == LaneAssignmentRule.centerOutward;
    final lanePriority = useCenterOutward
        ? [
            ...AppConstants.preferredLanesPriority.where((l) => allowedLanes.contains(l)),
            ...allowedLanes.where((l) => !AppConstants.preferredLanesPriority.contains(l)),
          ]
        : allowedLanes;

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

      // Sort lanes sequentially for UI consistency
      assignedLanes.sort((a, b) => a.laneNumber.compareTo(b.laneNumber));

      heats.add(Heat(
        id: '${raceId}_heat_${h + 1}',
        raceId: raceId,
        heatNumber: h + 1,
        lanes: assignedLanes,
        status: 'SCHEDULED',
        totalHeats: numberOfHeats,
      ));
    }

    return heats;
  }

  /// Moves an athlete from one heat to another, preventing duplicates and respecting locked heats.
  static List<Heat> moveAthleteBetweenHeats({
    required List<Heat> heats,
    required String participantId,
    required String fromHeatId,
    required String toHeatId,
    int maxPerHeat = 8,
  }) {
    if (fromHeatId == toHeatId) return heats;
    final fromIdx = heats.indexWhere((h) => h.id == fromHeatId);
    final toIdx = heats.indexWhere((h) => h.id == toHeatId);
    if (fromIdx == -1 || toIdx == -1) return heats;

    final fromHeat = heats[fromIdx];
    final toHeat = heats[toIdx];
    if (fromHeat.isLocked || toHeat.isLocked) {
      throw StateError('Cannot move athletes when a heat assignment is locked.');
    }
    if (toHeat.lanes.length >= maxPerHeat) {
      throw StateError('Target heat ${toHeat.heatNumber} is already at capacity ($maxPerHeat).');
    }
    if (toHeat.lanes.any((l) => l.participantId == participantId)) {
      throw StateError('Athlete is already assigned to Heat ${toHeat.heatNumber}.');
    }

    final laneToMove = fromHeat.lanes.where((l) => l.participantId == participantId).firstOrNull;
    if (laneToMove == null) return heats;

    final updatedFromLanes = fromHeat.lanes.where((l) => l.participantId != participantId).toList();

    // Find first free lane number in target heat
    final usedTargetLanes = toHeat.lanes.map((l) => l.laneNumber).toSet();
    int targetLaneNum = laneToMove.laneNumber;
    if (usedTargetLanes.contains(targetLaneNum)) {
      for (int i = 1; i <= maxPerHeat; i++) {
        if (!usedTargetLanes.contains(i)) {
          targetLaneNum = i;
          break;
        }
      }
    }

    final updatedToLanes = [
      ...toHeat.lanes,
      laneToMove.copyWith(laneNumber: targetLaneNum),
    ]..sort((a, b) => a.laneNumber.compareTo(b.laneNumber));

    final result = List<Heat>.from(heats);
    result[fromIdx] = fromHeat.copyWith(lanes: updatedFromLanes);
    result[toIdx] = toHeat.copyWith(lanes: updatedToLanes);
    return result;
  }

  /// Reassigns an athlete's lane within a heat, preventing duplicate lane numbers.
  static Heat reassignLane({
    required Heat heat,
    required String participantId,
    required int newLaneNumber,
  }) {
    if (heat.isLocked) {
      throw StateError('Heat ${heat.heatNumber} lane assignments are locked.');
    }
    final current = heat.lanes.where((l) => l.participantId == participantId).firstOrNull;
    if (current == null) return heat;
    if (current.laneNumber == newLaneNumber) return heat;

    final occupant = heat.lanes.where((l) => l.laneNumber == newLaneNumber).firstOrNull;
    final updatedLanes = heat.lanes.map((l) {
      if (l.participantId == participantId) {
        return l.copyWith(laneNumber: newLaneNumber);
      }
      if (occupant != null && l.participantId == occupant.participantId) {
        // Swap lanes cleanly to avoid duplicate lane assignments
        return l.copyWith(laneNumber: current.laneNumber);
      }
      return l;
    }).toList()
      ..sort((a, b) => a.laneNumber.compareTo(b.laneNumber));

    return heat.copyWith(lanes: updatedLanes);
  }

  /// Marks an athlete as withdrawn/DNS in an unlocked heat.
  static Heat withdrawAthleteFromHeat({
    required Heat heat,
    required String participantId,
  }) {
    if (heat.isLocked) {
      throw StateError('Heat ${heat.heatNumber} is locked; cannot withdraw athlete.');
    }
    return heat.copyWith(
      lanes: heat.lanes
          .map((l) => l.participantId == participantId ? l.copyWith(status: AthleteStatus.withdrawn) : l)
          .toList(),
    );
  }

  /// Replaces a withdrawn athlete with a reserve athlete in the same lane before heat lock.
  static Heat replaceWithReserve({
    required Heat heat,
    required String withdrawnParticipantId,
    required Participant reserve,
  }) {
    if (heat.isLocked) {
      throw StateError('Heat ${heat.heatNumber} is locked; cannot replace with reserve.');
    }
    if (heat.lanes.any((l) => l.participantId == reserve.id)) {
      throw StateError('Reserve ${reserve.name} is already assigned to Heat ${heat.heatNumber}.');
    }
    final updatedLanes = heat.lanes.map((l) {
      if (l.participantId != withdrawnParticipantId) return l;
      return Lane(
        laneNumber: l.laneNumber,
        participantId: reserve.id,
        participantName: reserve.name,
        bibNumber: reserve.bibNumber,
        teamName: reserve.teamName,
        teamColorHex: reserve.teamColorHex,
        status: AthleteStatus.checkedIn,
      );
    }).toList();
    return heat.copyWith(lanes: updatedLanes);
  }
}
