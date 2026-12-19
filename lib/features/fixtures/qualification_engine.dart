import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';

/// Represents an athlete with qualification evaluation details.
class QualifiedAthlete {
  final RankedAthlete athlete;
  final String sourceHeatId;
  final int heatRank;
  final String qualificationMark; // 'Q' for place qualifier, 'q' for time qualifier
  final int totalTimeMillis;

  const QualifiedAthlete({
    required this.athlete,
    required this.sourceHeatId,
    required this.heatRank,
    required this.qualificationMark,
    required this.totalTimeMillis,
  });
}

/// Result of evaluating qualification for a round.
class QualificationOutcome {
  final bool isReady;
  final List<String> missingHeatIds;
  final List<QualifiedAthlete> directQualifiers; // Q
  final List<QualifiedAthlete> timeQualifiers; // q
  final List<QualifiedAthlete> allQualifiers;
  final List<RankedAthlete> nonQualifiers;

  const QualificationOutcome({
    required this.isReady,
    this.missingHeatIds = const [],
    this.directQualifiers = const [],
    this.timeQualifiers = const [],
    this.allQualifiers = const [],
    this.nonQualifiers = const [],
  });
}

class QualificationEngine {
  /// Evaluates official results across all heats in a round and determines qualifiers according to [rule].
  ///
  /// When [isFieldEvent] is true, higher marks (distance/height stored in millimeters inside `elapsedMillis`)
  /// are ranked better than lower marks.
  /// When [requirePublishedResults] is true, unpublished/unapproved results are treated as missing.
  static QualificationOutcome evaluateQualification({
    required List<Heat> heatsInRound,
    required List<OfficialResult> completedResults,
    required QualificationRule rule,
    Set<String> manualSelectedBibs = const {},
    bool isFieldEvent = false,
    bool requirePublishedResults = false,
  }) {
    final Map<String, OfficialResult> resultMap = {
      for (final res in completedResults)
        if (!requirePublishedResults || res.isPublished) res.heatId: res,
    };

    // 1. Verify all heats in the round have official (and approved when required) results
    final List<String> missingHeats = [];
    for (final heat in heatsInRound) {
      if (!resultMap.containsKey(heat.id)) {
        missingHeats.add(heat.id);
      }
    }

    if (missingHeats.isNotEmpty) {
      return QualificationOutcome(
        isReady: false,
        missingHeatIds: missingHeats,
      );
    }

    int compareMarks(int a, int b) =>
        isFieldEvent ? b.compareTo(a) : a.compareTo(b);

    final List<QualifiedAthlete> directQualifiers = [];
    final List<QualifiedAthlete> candidatesForTime = [];
    final List<RankedAthlete> nonQualifiers = [];

    // 2. Partition finishers based on qualification rule type
    for (final heat in heatsInRound) {
      final result = resultMap[heat.id]!;
      final finishers = result.rankings
          .where((r) => r.status == AthleteStatus.finished && r.elapsedMillis > 0)
          .toList()
        ..sort((a, b) => compareMarks(a.elapsedMillis, b.elapsedMillis));

      for (int i = 0; i < finishers.length; i++) {
        final athlete = finishers[i];
        final isDirectQ = switch (rule.type) {
          QualificationType.topNPerHeat || QualificationType.topNPlusFastestRemaining =>
            i < rule.qualifiersPerHeat,
          QualificationType.directFinal => true,
          QualificationType.manualJudge => manualSelectedBibs.contains(athlete.bibNumber),
          QualificationType.fastestOverall => false,
        };

        if (isDirectQ) {
          directQualifiers.add(QualifiedAthlete(
            athlete: athlete.copyWith(qualificationMark: 'Q'),
            sourceHeatId: heat.id,
            heatRank: i + 1,
            qualificationMark: 'Q',
            totalTimeMillis: athlete.elapsedMillis,
          ));
        } else {
          candidatesForTime.add(QualifiedAthlete(
            athlete: athlete,
            sourceHeatId: heat.id,
            heatRank: i + 1,
            qualificationMark: '',
            totalTimeMillis: athlete.elapsedMillis,
          ));
        }
      }

      // Record DNF, DNS, DQ as non-qualifiers
      final nonFinishers = result.rankings.where((r) => r.status != AthleteStatus.finished || r.elapsedMillis <= 0);
      nonQualifiers.addAll(nonFinishers);
    }

    // 3. Select best q qualifiers from remaining candidates across all heats
    candidatesForTime.sort((a, b) => compareMarks(a.totalTimeMillis, b.totalTimeMillis));

    final int timeQuota = switch (rule.type) {
      QualificationType.topNPerHeat => 0,
      QualificationType.fastestOverall => rule.totalTargetFinalists,
      QualificationType.topNPlusFastestRemaining => rule.fastestAdditionalCount,
      QualificationType.directFinal || QualificationType.manualJudge => 0,
    };

    final List<QualifiedAthlete> timeQualifiers = [];
    for (int i = 0; i < candidatesForTime.length; i++) {
      final candidate = candidatesForTime[i];
      if (i < timeQuota) {
        timeQualifiers.add(QualifiedAthlete(
          athlete: candidate.athlete.copyWith(qualificationMark: 'q'),
          sourceHeatId: candidate.sourceHeatId,
          heatRank: candidate.heatRank,
          qualificationMark: 'q',
          totalTimeMillis: candidate.totalTimeMillis,
        ));
      } else {
        nonQualifiers.add(candidate.athlete);
      }
    }

    final seenBibs = <String>{};
    final allQualifiers = <QualifiedAthlete>[];
    for (final q in [...directQualifiers, ...timeQualifiers]) {
      if (seenBibs.add(q.athlete.bibNumber)) {
        allQualifiers.add(q);
      }
    }

    return QualificationOutcome(
      isReady: true,
      directQualifiers: directQualifiers,
      timeQualifiers: timeQualifiers,
      allQualifiers: allQualifiers,
      nonQualifiers: nonQualifiers,
    );
  }

  /// Automatically generates the heats and lane assignments for the next round based on qualifiers.
  static List<Heat> generateNextRoundHeats({
    required String raceId,
    required String targetRoundId,
    required RoundType targetRoundType,
    required QualificationOutcome outcome,
    required List<Participant> originalParticipants,
    int laneCount = 8,
    SeedingMode seedingMode = SeedingMode.serpentine,
  }) {
    if (!outcome.isReady || outcome.allQualifiers.isEmpty) {
      return [];
    }

    final Map<String, Participant> participantLookup = {
      for (final p in originalParticipants) p.bibNumber: p,
      for (final p in originalParticipants) p.id: p,
    };

    // Build participant list for the next round, setting their seed time to their qualification time
    final List<Participant> nextRoundParticipants = [];
    for (final qualified in outcome.allQualifiers) {
      final bib = qualified.athlete.bibNumber;
      final original = participantLookup[bib];

      final nextRoundParticipant = Participant(
        id: original?.id ?? 'p_${qualified.athlete.bibNumber}',
        eventId: original?.eventId ?? '',
        organizationId: original?.organizationId,
        name: qualified.athlete.participantName,
        bibNumber: qualified.athlete.bibNumber,
        teamName: qualified.athlete.teamName,
        teamColorHex: original?.teamColorHex ?? '#1E88E5',
        category: original?.category ?? '',
        dob: original?.dob ?? '',
        gender: original?.gender ?? 'M',
        status: AthleteStatus.checkedIn,
        seedTimeSeconds: qualified.totalTimeMillis / 1000.0,
      );

      nextRoundParticipants.add(nextRoundParticipant);
    }

    // Generate heats using HeatGenerator with serpentine or team-separated seeding
    final heats = HeatGenerator.generateHeats(
      raceId: raceId,
      participants: nextRoundParticipants,
      laneCount: laneCount,
      mode: seedingMode,
    );

    // Annotate generated heats with round metadata
    return heats.map((h) => h.copyWith(
      id: '${raceId}_${targetRoundId}_heat_${h.heatNumber}',
      roundId: targetRoundId,
      roundType: targetRoundType,
      totalHeats: heats.length,
    )).toList();
  }
}
