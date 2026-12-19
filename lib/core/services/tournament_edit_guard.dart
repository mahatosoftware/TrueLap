import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_models.dart';

/// Describes the impact of editing an existing tournament's configuration
/// on locked heats, started/completed races, approved results, and entries.
class TournamentEditImpactReport {
  final List<String> warnings;
  final List<String> blockingErrors;
  final int preservedLockedHeats;
  final int preservedStartedOrCompletedHeats;
  final int addedParticipantsCount;
  final int preservedParticipantsCount;
  final int addedEventsCount;
  final int preservedEventsCount;

  const TournamentEditImpactReport({
    this.warnings = const [],
    this.blockingErrors = const [],
    this.preservedLockedHeats = 0,
    this.preservedStartedOrCompletedHeats = 0,
    this.addedParticipantsCount = 0,
    this.preservedParticipantsCount = 0,
    this.addedEventsCount = 0,
    this.preservedEventsCount = 0,
  });

  bool get hasWarnings => warnings.isNotEmpty;
  bool get hasBlockingErrors => blockingErrors.isNotEmpty;
}

/// Centralized competition data protection rules for Tournament Edit Mode.
class TournamentEditGuard {
  const TournamentEditGuard._();

  static bool isHeatProtected(Tournament tournament, Heat heat) {
    if (heat.isLocked) return true;
    if (heat.status == 'IN_PROGRESS' || heat.status == 'COMPLETED') return true;
    final rec = tournament.reviewRecords[heat.id];
    if (rec != null &&
        (rec.status == MeetRaceStatus.inProgress ||
            rec.status == MeetRaceStatus.completed ||
            rec.status == MeetRaceStatus.awaitingReview ||
            rec.status == MeetRaceStatus.correctionRequested ||
            rec.status == MeetRaceStatus.approved ||
            rec.status == MeetRaceStatus.announced)) {
      return true;
    }
    if (tournament.heatResults[heat.id]?.isPublished == true) return true;
    return false;
  }

  static bool isEventProtected(Tournament tournament, TournamentEvent event) {
    if (tournament.eventRegistrations.any((r) => r.eventId == event.id)) {
      return true;
    }
    for (final rd in event.rounds) {
      if (rd.heats.any((h) => isHeatProtected(tournament, h))) {
        return true;
      }
      if (rd.qualifiers.isNotEmpty || rd.isCompleted) return true;
    }
    return false;
  }

  static Set<String> protectedParticipantIds(Tournament tournament) {
    final protectedIds = <String>{};
    for (final ev in tournament.events) {
      for (final rd in ev.rounds) {
        for (final h in rd.heats) {
          if (isHeatProtected(tournament, h)) {
            for (final l in h.lanes) {
              if (l.participantId.isNotEmpty) protectedIds.add(l.participantId);
            }
          }
        }
      }
    }
    return protectedIds;
  }

  /// Evaluates the impact of proposed edits against the baseline tournament snapshot.
  static TournamentEditImpactReport evaluateImpact({
    required Tournament baseline,
    required int newLaneCount,
    required int newMaxPerHeat,
    required List<Participant> editedParticipants,
    required Set<String> remainingEventIds,
  }) {
    final warnings = <String>[];
    final blockingErrors = <String>[];
    int lockedCount = 0;
    int startedOrDoneCount = 0;

    for (final ev in baseline.events) {
      for (final rd in ev.rounds) {
        for (final h in rd.heats) {
          if (h.isLocked) lockedCount++;
          if (h.status == 'IN_PROGRESS' || h.status == 'COMPLETED') {
            startedOrDoneCount++;
          }
        }
      }
    }

    // Track lane count reduction check
    if (newLaneCount < baseline.laneCount && (lockedCount > 0 || startedOrDoneCount > 0)) {
      warnings.add(
        'Track lanes reduced from ${baseline.laneCount} to $newLaneCount. '
        '$lockedCount locked heat(s) and $startedOrDoneCount started/completed race(s) will NOT be rebuilt or modified.',
      );
    }

    if (newMaxPerHeat < baseline.trackConfig.maxAthletesPerHeat && lockedCount > 0) {
      warnings.add(
        'Max athletes per heat reduced from ${baseline.trackConfig.maxAthletesPerHeat} to $newMaxPerHeat. '
        'Existing locked heats keep their current assignments.',
      );
    }

    // Check protected events removal
    for (final ev in baseline.events) {
      if (!remainingEventIds.contains(ev.id) && isEventProtected(baseline, ev)) {
        blockingErrors.add(
          'Cannot delete "${ev.categoryName} — ${ev.discipline}" because it has registrations, locked heats, or results.',
        );
      }
    }

    // Check protected participants removal
    final editedIds = editedParticipants.map((p) => p.id).toSet();
    final protectedPIds = protectedParticipantIds(baseline);
    for (final p in baseline.participants) {
      if (!editedIds.contains(p.id) && protectedPIds.contains(p.id)) {
        blockingErrors.add(
          'Cannot remove "${p.name} (#${p.bibNumber})" because they are assigned to a locked, started, or completed heat.',
        );
      }
    }

    final baselinePIds = baseline.participants.map((p) => p.id).toSet();
    final addedP = editedParticipants.where((p) => !baselinePIds.contains(p.id)).length;
    final baselineEIds = baseline.events.map((e) => e.id).toSet();
    final preservedE = remainingEventIds.where(baselineEIds.contains).length;

    return TournamentEditImpactReport(
      warnings: warnings,
      blockingErrors: blockingErrors,
      preservedLockedHeats: lockedCount,
      preservedStartedOrCompletedHeats: startedOrDoneCount,
      addedParticipantsCount: addedP,
      preservedParticipantsCount:
          editedParticipants.where((p) => baselinePIds.contains(p.id)).length,
      addedEventsCount: remainingEventIds.where((id) => !baselineEIds.contains(id)).length,
      preservedEventsCount: preservedE,
    );
  }
}
