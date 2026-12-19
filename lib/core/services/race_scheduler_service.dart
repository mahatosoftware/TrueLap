import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_models.dart';

class RaceQueueItem {
  final String raceCode; // R001, R002...
  final String trackLabel; // e.g., Track A, Field Pit
  final TournamentEvent event;
  final TournamentRound round;
  final Heat heat;
  final RaceQueueStatus queueStatus;
  final DateTime? scheduledTime;

  const RaceQueueItem({
    required this.raceCode,
    required this.trackLabel,
    required this.event,
    required this.round,
    required this.heat,
    required this.queueStatus,
    this.scheduledTime,
  });

  RaceQueueItem copyWith({
    String? trackLabel,
    RaceQueueStatus? queueStatus,
    DateTime? scheduledTime,
  }) =>
      RaceQueueItem(
        raceCode: raceCode,
        trackLabel: trackLabel ?? this.trackLabel,
        event: event,
        round: round,
        heat: heat,
        queueStatus: queueStatus ?? this.queueStatus,
        scheduledTime: scheduledTime ?? this.scheduledTime,
      );
}

class RaceSchedulerService {
  /// Builds an ordered race programme queue across all events, rounds, and heats.
  static List<RaceQueueItem> buildRaceQueue(Tournament tournament) {
    final items = <RaceQueueItem>[];
    int counter = 1;
    for (final ev in tournament.events) {
      final trackLabel = ev.isFieldEvent ? 'Field Area' : 'Track A';
      for (final rd in ev.rounds) {
        for (final h in rd.heats) {
          final rec = tournament.reviewRecords[h.id];
          final wf = rec?.status ?? MeetRaceStatus.fromString(h.workflowStatus);
          final qStatus = switch (h.status) {
            'COMPLETED' => RaceQueueStatus.completed,
            'IN_PROGRESS' => RaceQueueStatus.inProgress,
            'DELAYED' => RaceQueueStatus.delayed,
            'POSTPONED' => RaceQueueStatus.postponed,
            'CANCELLED' => RaceQueueStatus.cancelled,
            _ => wf == MeetRaceStatus.called
                ? RaceQueueStatus.called
                : (h.lanes.isNotEmpty ? RaceQueueStatus.ready : RaceQueueStatus.scheduled),
          };
          items.add(
            RaceQueueItem(
              raceCode: 'R${counter.toString().padLeft(3, '0')}',
              trackLabel: trackLabel,
              event: ev,
              round: rd,
              heat: h,
              queueStatus: qStatus,
              scheduledTime: h.scheduledStartTime ?? ev.scheduledTime,
            ),
          );
          counter++;
        }
      }
    }
    return items;
  }

  /// Automatically selects the next ready (or scheduled) race in the queue.
  static RaceQueueItem? nextReadyRace(List<RaceQueueItem> queue, {String? afterHeatId}) {
    bool passed = afterHeatId == null;
    for (final item in queue) {
      if (!passed) {
        if (item.heat.id == afterHeatId) passed = true;
        continue;
      }
      if (item.queueStatus == RaceQueueStatus.ready ||
          item.queueStatus == RaceQueueStatus.called ||
          item.queueStatus == RaceQueueStatus.scheduled) {
        return item;
      }
    }
    return null;
  }

  /// Validates pre-start readiness before allowing a race to start.
  static RaceReadinessReport validateRaceReadiness({
    required Tournament tournament,
    required TournamentEvent event,
    required TournamentRound round,
    required Heat heat,
    required List<DeviceRegistration> registeredDevices,
    String? currentOfficialId,
    bool requireStarterDevice = false,
    bool requireFinishDevice = false,
  }) {
    final checks = <RaceReadinessCheck>[];

    // 1. Athletes assigned
    checks.add(
      RaceReadinessCheck(
        label: 'Athletes Assigned',
        passed: heat.lanes.isNotEmpty,
        detail: heat.lanes.isNotEmpty
            ? '${heat.lanes.length} athletes assigned'
            : 'No athletes assigned to this heat',
      ),
    );

    // 2. Lane assignments valid (no duplicate lanes for lane-based track events)
    bool lanesValid = true;
    String laneDetail = 'Valid';
    if (event.laneBased && !event.isFieldEvent) {
      final used = <int>{};
      for (final l in heat.lanes) {
        if (!used.add(l.laneNumber)) {
          lanesValid = false;
          laneDetail = 'Duplicate lane ${l.laneNumber}';
          break;
        }
      }
    } else {
      laneDetail = event.isFieldEvent ? 'Field order' : 'Waterfall / group start';
    }
    checks.add(RaceReadinessCheck(label: 'Lane Assignments', passed: lanesValid, detail: laneDetail));

    // 3. Concurrency lock check
    final rec = tournament.reviewRecords[heat.id];
    final lockedByOther = rec?.lockedByOfficialId != null &&
        currentOfficialId != null &&
        rec!.lockedByOfficialId != currentOfficialId;
    checks.add(
      RaceReadinessCheck(
        label: 'Concurrency Lock',
        passed: !lockedByOther,
        detail: lockedByOther
            ? 'Locked by ${rec.lockedByOfficialName ?? rec.lockedByOfficialId}'
            : 'Unlocked / owned by you',
      ),
    );

    // 4. Previous round completed (for semi-finals / finals)
    bool prevRoundOk = true;
    String prevDetail = 'First round';
    if (round.roundNumber > 1) {
      final prevRound = event.rounds
          .where((r) => r.roundNumber == round.roundNumber - 1)
          .firstOrNull;
      if (prevRound != null && !prevRound.isCompleted) {
        prevRoundOk = false;
        prevDetail = '${prevRound.displayName} results not yet approved';
      } else {
        prevDetail = 'Previous round approved';
      }
    }
    checks.add(RaceReadinessCheck(label: 'Previous Round', passed: prevRoundOk, detail: prevDetail));

    // 5. Starter & Finish-line device readiness
    final hasStarter = registeredDevices.any(
      (d) => d.status == DeviceRegistrationStatus.active && d.role == TrackDeviceRole.starterDevice,
    );
    checks.add(
      RaceReadinessCheck(
        label: 'Starter Device',
        passed: !requireStarterDevice || hasStarter,
        detail: hasStarter ? 'Connected' : (requireStarterDevice ? 'Starter device required' : 'Optional / Manual'),
      ),
    );

    final hasFinish = registeredDevices.any(
      (d) =>
          d.status == DeviceRegistrationStatus.active &&
          d.role == TrackDeviceRole.finishLineCamera,
    );
    checks.add(
      RaceReadinessCheck(
        label: 'Finish-Line Device',
        passed: !requireFinishDevice || event.isFieldEvent || hasFinish,
        detail: event.isFieldEvent
            ? 'Not required for field event'
            : (hasFinish ? 'Connected' : (requireFinishDevice ? 'Finish camera required' : 'Optional / Manual')),
      ),
    );

    return RaceReadinessReport(checks: checks);
  }

  /// Detects athletes scheduled in multiple events with less than [minimumRestMinutes] recovery time.
  static List<ScheduleConflictWarning> detectAthleteRestConflicts(
    Tournament tournament, {
    int minimumRestMinutes = 30,
  }) {
    final athleteAppearances = <String, List<({String name, String label, DateTime time})>>{};

    for (final ev in tournament.events) {
      for (final rd in ev.rounds) {
        for (final h in rd.heats) {
          final time = h.scheduledStartTime ?? ev.scheduledTime;
          if (time == null) continue;
          final label = '${ev.categoryName} ${ev.discipline} (H${h.heatNumber})';
          for (final l in h.lanes) {
            athleteAppearances.putIfAbsent(l.participantId, () => []).add((
              name: l.participantName,
              label: label,
              time: time,
            ));
          }
        }
      }
    }

    final warnings = <ScheduleConflictWarning>[];
    for (final entry in athleteAppearances.entries) {
      final list = entry.value..sort((a, b) => a.time.compareTo(b.time));
      for (int i = 0; i < list.length - 1; i++) {
        final a = list[i];
        final b = list[i + 1];
        final gap = b.time.difference(a.time).inMinutes;
        if (gap < minimumRestMinutes) {
          warnings.add(
            ScheduleConflictWarning(
              participantId: entry.key,
              participantName: a.name,
              firstEventLabel: a.label,
              secondEventLabel: b.label,
              gapMinutes: gap,
              requiredMinutes: minimumRestMinutes,
            ),
          );
        }
      }
    }
    return warnings;
  }
}
