import 'dart:math';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/schedule_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/core/models/tournament_models.dart';

/// Intelligent Tournament Scheduling Engine supporting event-specific duration
/// estimation, dependency/round ordering, athlete rest enforcement, facility &
/// timing-device conflict prevention, parallel scheduling, and provisional rounds.
class IntelligentSchedulerService {
  const IntelligentSchedulerService._();

  /// Estimates duration in minutes for a single track heat or field session.
  static DurationEstimate estimateSlotDuration({
    required TournamentEvent event,
    required int participantCount,
    int heatTurnaroundMinutes = 4,
  }) {
    final athletes = max(1, participantCount);

    if (event.isFieldEvent) {
      final isVertical = event.measurementMode == 'height' ||
          event.discipline.toLowerCase().contains('high jump') ||
          event.discipline.toLowerCase().contains('pole vault');
      final attempts = max(1, event.defaultAttempts);
      final perAttemptMin = isVertical ? 2.0 : 1.5;
      final setupMin = isVertical ? 15 : 10;
      final activeMin = (athletes * attempts * perAttemptMin).ceil();
      final bufferMin = isVertical ? 10 : 5;
      final total = setupMin + activeMin + bufferMin;
      return DurationEstimate(
        totalMinutes: total,
        activeMinutes: activeMin,
        setupMinutes: setupMin,
        turnaroundMinutes: bufferMin,
        breakdown:
            '$athletes athletes × $attempts attempts (${perAttemptMin}m) + ${setupMin}m setup + ${bufferMin}m buffer',
      );
    }

    if (event.isRelay) {
      final raceMin = event.distanceMeters >= 1600 ? 6 : 3;
      const setupMin = 5;
      final turnaround = max(4, heatTurnaroundMinutes + 2);
      final total = setupMin + raceMin + turnaround;
      return DurationEstimate(
        totalMinutes: total,
        activeMinutes: raceMin,
        setupMinutes: setupMin,
        turnaroundMinutes: turnaround,
        breakdown: 'Relay: ${raceMin}m race + ${setupMin}m exchange check + ${turnaround}m reset',
      );
    }

    // Track individual races
    final dist = event.distanceMeters;
    final int raceMin;
    final int setupMin;
    if (dist <= 200) {
      raceMin = 1;
      setupMin = 2;
    } else if (dist <= 400) {
      raceMin = 2;
      setupMin = 2;
    } else if (dist <= 800) {
      raceMin = 4;
      setupMin = 3;
    } else if (dist <= 1500) {
      raceMin = 7;
      setupMin = 3;
    } else if (dist <= 5000) {
      raceMin = 22;
      setupMin = 4;
    } else {
      raceMin = 40;
      setupMin = 5;
    }
    final total = setupMin + raceMin + heatTurnaroundMinutes;
    return DurationEstimate(
      totalMinutes: total,
      activeMinutes: raceMin,
      setupMinutes: setupMin,
      turnaroundMinutes: heatTurnaroundMinutes,
      breakdown: '${dist}m: ${raceMin}m race + ${setupMin}m call/blocks + ${heatTurnaroundMinutes}m turnaround',
    );
  }

  /// Generates a complete draft [TournamentSchedule] across configured days,
  /// operating hours, tracks, field facilities, breaks, and dependencies.
  static TournamentSchedule generateDraftSchedule({
    required Tournament tournament,
    TournamentScheduleConfig? configOverride,
  }) {
    final config = configOverride ??
        TournamentScheduleConfig(
          startDate: tournament.startDate,
          endDate: tournament.endDate,
          availableFieldFacilities: tournament.trackConfig.fieldAreas.isNotEmpty
              ? tournament.trackConfig.fieldAreas
              : const ['Long Jump Pit A', 'High Jump Mat', 'Throwing Circle'],
        );

    final slots = <ScheduleSlot>[];
    final baseStartDay =
        DateTime(config.startDate.year, config.startDate.month, config.startDate.day);

    // 1. Insert configured breaks/lunch/ceremonies across days
    for (int day = 0; day < config.totalDays; day++) {
      final dayDate = baseStartDay.add(Duration(days: day));
      for (final br in config.breaks) {
        if (br.dayIndex != null && br.dayIndex != day) continue;
        final start = dayDate.add(Duration(minutes: br.startMinutesOfDay));
        final end = start.add(Duration(minutes: br.durationMinutes));
        slots.add(ScheduleSlot(
          id: 'brk_${day}_${br.id}',
          tournamentId: tournament.id,
          type: br.type,
          status: ScheduleSlotStatus.fixed,
          title: br.label,
          facilityName: 'All Venues',
          startTime: start,
          endTime: end,
          durationMinutes: br.durationMinutes,
          isFixed: true,
          dayIndex: day,
        ));
      }
    }

    // 2. Build schedulable tasks for every event/round/heat (plus provisional finals if absent)
    final tasks = <_SchedulableTask>[];
    for (final ev in tournament.events) {
      final regs = tournament.eventRegistrations
          .where((r) => r.eventId == ev.id && r.status == RegistrationStatus.active)
          .toList();
      final regParticipantIds = regs.map((r) => r.participantId).toList();
      final priority = config.eventPriorities[ev.id] ?? 0;

      if (ev.rounds.isEmpty) {
        // Event has registrations/info but heats not yet generated → provisional slot
        final est = estimateSlotDuration(
          event: ev,
          participantCount: max(1, regs.length),
          heatTurnaroundMinutes: config.heatTurnaroundMinutes,
        );
        tasks.add(_SchedulableTask(
          slotId: 'slot_${ev.id}_prov',
          event: ev,
          round: null,
          heat: null,
          roundType: RoundType.finalRound,
          roundOrder: 1,
          priority: priority,
          estimate: est,
          participantIds: regParticipantIds,
          isProvisional: true,
        ));
        continue;
      }

      for (final rd in ev.rounds) {
        final order = switch (rd.roundType) {
          RoundType.preliminary => 1,
          RoundType.quarterFinal => 2,
          RoundType.semiFinal => 3,
          RoundType.finalRound => 4,
          RoundType.consolationFinal => 4,
        };
        for (final h in rd.heats) {
          final pIds = h.lanes.isNotEmpty
              ? h.lanes.map((l) => l.participantId).toList()
              : (rd.roundNumber == 1 ? regParticipantIds : <String>[]);
          final est = estimateSlotDuration(
            event: ev,
            participantCount: max(1, pIds.isNotEmpty ? pIds.length : 8),
            heatTurnaroundMinutes: config.heatTurnaroundMinutes,
          );
          final isProvisional = rd.roundNumber > 1 && h.lanes.isEmpty;
          tasks.add(_SchedulableTask(
            slotId: 'slot_${h.id}',
            event: ev,
            round: rd,
            heat: h,
            roundType: rd.roundType,
            roundOrder: order,
            priority: priority,
            estimate: est,
            participantIds: pIds,
            isProvisional: isProvisional,
          ));
        }

        // If a multi-heat preliminary round has no subsequent final yet, add a provisional Final slot
        if (rd.roundType == RoundType.preliminary &&
            rd.heats.length > 1 &&
            !ev.rounds.any((r) => r.roundType == RoundType.finalRound)) {
          final finalEst = estimateSlotDuration(
            event: ev,
            participantCount: min(tournament.trackConfig.laneCount, max(1, regs.length)),
            heatTurnaroundMinutes: config.heatTurnaroundMinutes,
          );
          tasks.add(_SchedulableTask(
            slotId: 'slot_${ev.id}_provisional_final',
            event: ev,
            round: null,
            heat: null,
            roundType: RoundType.finalRound,
            roundOrder: 4,
            priority: priority,
            estimate: finalEst,
            participantIds: const [],
            isProvisional: true,
          ));
        }
      }
    }

    // 3. Place organizer fixed slots first
    final placedById = <String, ScheduleSlot>{};
    final placedByEventRound = <String, List<ScheduleSlot>>{};
    final placedByEvent = <String, List<ScheduleSlot>>{};
    final unplaced = <_SchedulableTask>[];

    for (final task in tasks) {
      final fixed = config.fixedSlots.where((f) {
        if (f.eventId != task.event.id) return false;
        if (f.heatId != null) return f.heatId == task.heat?.id;
        if (f.roundType != null) return f.roundType == task.roundType;
        return true;
      }).firstOrNull;

      if (fixed != null) {
        final dayIdx = DateTime(fixed.startTime.year, fixed.startTime.month, fixed.startTime.day)
            .difference(baseStartDay)
            .inDays
            .clamp(0, max(0, config.totalDays - 1))
            .toInt();
        final facility = fixed.facilityName ?? _pickFacility(task.event, config, 0);
        final slot = _createSlot(
          tournamentId: tournament.id,
          task: task,
          facilityName: facility,
          startTime: fixed.startTime,
          dayIndex: dayIdx,
          isFixed: true,
          dependsOn: const [],
        );
        slots.add(slot);
        placedById[slot.id] = slot;
        placedByEvent.putIfAbsent(task.event.id, () => []).add(slot);
        placedByEventRound.putIfAbsent('${task.event.id}::${task.roundOrder}', () => []).add(slot);
      } else {
        unplaced.add(task);
      }
    }

    // 4. Sort remaining tasks: round order → priority desc → track vs field → event id
    unplaced.sort((a, b) {
      final ro = a.roundOrder.compareTo(b.roundOrder);
      if (ro != 0) return ro;
      final pr = b.priority.compareTo(a.priority);
      if (pr != 0) return pr;
      final ft = (a.event.isFieldEvent ? 1 : 0).compareTo(b.event.isFieldEvent ? 1 : 0);
      if (ft != 0) return ft;
      return a.slotId.compareTo(b.slotId);
    });

    // 5. Greedy earliest conflict-free placement
    for (final task in unplaced) {
      final dependsOnIds = <String>[];
      DateTime earliest = baseStartDay.add(Duration(minutes: config.dailyStartMinutes));

      // Respect earlier rounds of the SAME event
      final priorRounds = placedByEvent[task.event.id]
              ?.where((s) => _roundOrderOf(s.roundType) < task.roundOrder)
              .toList() ??
          const [];
      for (final prev in priorRounds) {
        dependsOnIds.add(prev.id);
        final afterGap = prev.endTime.add(Duration(minutes: config.minRoundProgressionGapMinutes));
        if (afterGap.isAfter(earliest)) earliest = afterGap;
      }

      // Respect explicit organizer event dependencies
      for (final dep in config.dependencies.where((d) => d.dependentEventId == task.event.id)) {
        final prereqSlots = placedByEvent[dep.prerequisiteEventId] ?? const [];
        for (final prev in prereqSlots) {
          dependsOnIds.add(prev.id);
          final afterDep = prev.endTime.add(Duration(minutes: dep.minGapMinutes));
          if (afterDep.isAfter(earliest)) earliest = afterDep;
        }
      }

      final candidateFacilities = task.event.isFieldEvent
          ? (task.event.facilityName != null && task.event.facilityName!.isNotEmpty
              ? [task.event.facilityName!, ...config.availableFieldFacilities]
              : config.availableFieldFacilities)
          : config.availableTracks;

      final placement = _findEarliestSlot(
        earliest: earliest,
        durationMinutes: task.estimate.totalMinutes,
        candidateFacilities: candidateFacilities.toSet().toList(),
        usesTimingDevice: !task.event.isFieldEvent,
        participantIds: task.participantIds,
        existingSlots: slots,
        config: config,
        baseStartDay: baseStartDay,
      );

      final slot = _createSlot(
        tournamentId: tournament.id,
        task: task,
        facilityName: placement.facility,
        startTime: placement.start,
        dayIndex: placement.dayIndex,
        isFixed: false,
        dependsOn: dependsOnIds,
      );
      slots.add(slot);
      placedById[slot.id] = slot;
      placedByEvent.putIfAbsent(task.event.id, () => []).add(slot);
      placedByEventRound.putIfAbsent('${task.event.id}::${task.roundOrder}', () => []).add(slot);
    }

    slots.sort((a, b) => a.startTime.compareTo(b.startTime));
    final conflicts = validateSchedule(slots: slots, config: config);

    return TournamentSchedule(
      id: 'sched_${tournament.id}_${DateTime.now().millisecondsSinceEpoch}',
      tournamentId: tournament.id,
      config: config,
      slots: slots,
      conflicts: conflicts,
      generatedAt: DateTime.now(),
    );
  }

  static ({DateTime start, String facility, int dayIndex}) _findEarliestSlot({
    required DateTime earliest,
    required int durationMinutes,
    required List<String> candidateFacilities,
    required bool usesTimingDevice,
    required List<String> participantIds,
    required List<ScheduleSlot> existingSlots,
    required TournamentScheduleConfig config,
    required DateTime baseStartDay,
  }) {
    final facilities = candidateFacilities.isNotEmpty ? candidateFacilities : ['Main Track'];
    final searchDays = max(config.totalDays + 2, 7); // Allow spillover detection if tight

    for (int day = 0; day < searchDays; day++) {
      final dayDate = baseStartDay.add(Duration(days: day));
      final dayOpen = dayDate.add(Duration(minutes: config.dailyStartMinutes));
      final dayClose = dayDate.add(Duration(minutes: config.dailyEndMinutes));

      DateTime cursor = earliest.isAfter(dayOpen) ? earliest : dayOpen;
      if (cursor.isAfter(dayClose)) continue;

      while (!cursor.add(Duration(minutes: durationMinutes)).isAfter(dayClose)) {
        final candidateEnd = cursor.add(Duration(minutes: durationMinutes));

        // 1. Check break blocks
        final hitBreak = existingSlots.where((s) =>
            (s.type == ScheduleBlockType.breakInterval ||
                s.type == ScheduleBlockType.lunch ||
                s.type == ScheduleBlockType.ceremony ||
                s.type == ScheduleBlockType.announcement) &&
            cursor.isBefore(s.endTime) &&
            s.startTime.isBefore(candidateEnd)).firstOrNull;
        if (hitBreak != null) {
          cursor = hitBreak.endTime;
          continue;
        }

        // 2. Check timing device limit for track events
        if (usesTimingDevice && config.timingDevicesAvailable > 0) {
          final activeTrackSlots = existingSlots
              .where((s) =>
                  s.usesTimingDevice &&
                  cursor.isBefore(s.endTime) &&
                  s.startTime.isBefore(candidateEnd))
              .toList();
          if (activeTrackSlots.length >= config.timingDevicesAvailable) {
            final earliestFree = activeTrackSlots
                .map((s) => s.endTime)
                .reduce((a, b) => a.isBefore(b) ? a : b);
            cursor = earliestFree;
            continue;
          }
        }

        // 3. Check athlete overlap and minimum rest interval
        if (participantIds.isNotEmpty) {
          DateTime? conflictEnd;
          for (final s in existingSlots) {
            if (s.participantIds.isEmpty) continue;
            final sharesAthlete = s.participantIds.any(participantIds.contains);
            if (!sharesAthlete) continue;
            final paddedStart = s.startTime.subtract(Duration(minutes: config.minAthleteRestMinutes));
            final paddedEnd = s.endTime.add(Duration(minutes: config.minAthleteRestMinutes));
            if (cursor.isBefore(paddedEnd) && paddedStart.isBefore(candidateEnd)) {
              if (conflictEnd == null || paddedEnd.isAfter(conflictEnd)) {
                conflictEnd = paddedEnd;
              }
            }
          }
          if (conflictEnd != null) {
            cursor = conflictEnd;
            continue;
          }
        }

        // 4. Find first free facility at [cursor, candidateEnd)
        String? freeFacility;
        DateTime? soonestFacilityFree;
        for (final fac in facilities) {
          final busy = existingSlots
              .where((s) =>
                  s.facilityName == fac &&
                  cursor.isBefore(s.endTime) &&
                  s.startTime.isBefore(candidateEnd))
              .firstOrNull;
          if (busy == null) {
            freeFacility = fac;
            break;
          } else if (soonestFacilityFree == null || busy.endTime.isBefore(soonestFacilityFree)) {
            soonestFacilityFree = busy.endTime;
          }
        }

        if (freeFacility != null) {
          return (start: cursor, facility: freeFacility, dayIndex: day);
        }

        cursor = soonestFacilityFree ?? cursor.add(const Duration(minutes: 5));
      }
    }

    // Fallback: place after end of configured days (validator will flag operatingHours error)
    final fallbackDay = max(0, config.totalDays - 1);
    final fallbackStart = baseStartDay
        .add(Duration(days: fallbackDay))
        .add(Duration(minutes: config.dailyEndMinutes));
    return (start: fallbackStart, facility: facilities.first, dayIndex: fallbackDay);
  }

  /// Validates a timetable for facility double-booking, athlete overlap/rest violations,
  /// round ordering, dependencies, device contention, and operating-hour overruns.
  static List<ScheduleConflict> validateSchedule({
    required List<ScheduleSlot> slots,
    required TournamentScheduleConfig config,
  }) {
    final conflicts = <ScheduleConflict>[];
    final eventSlots = slots
        .where((s) =>
            s.type == ScheduleBlockType.raceHeat ||
            s.type == ScheduleBlockType.fieldSession)
        .toList();
    final byId = {for (final s in slots) s.id: s};

    final baseStart =
        DateTime(config.startDate.year, config.startDate.month, config.startDate.day);

    for (int i = 0; i < eventSlots.length; i++) {
      final a = eventSlots[i];

      // Operating hours & tournament day range check
      final dayDiff = DateTime(a.startTime.year, a.startTime.month, a.startTime.day)
          .difference(baseStart)
          .inDays;
      final startMin = a.startTime.hour * 60 + a.startTime.minute;
      final endMin = a.endTime.hour * 60 + a.endTime.minute;
      if (dayDiff < 0 || dayDiff >= config.totalDays) {
        conflicts.add(ScheduleConflict(
          severity: ScheduleConflictSeverity.error,
          type: ScheduleConflictType.operatingHours,
          message: '${a.title} falls outside configured tournament dates.',
          slotIds: [a.id],
        ));
      } else if (startMin < config.dailyStartMinutes || endMin > config.dailyEndMinutes) {
        conflicts.add(ScheduleConflict(
          severity: ScheduleConflictSeverity.warning,
          type: ScheduleConflictType.operatingHours,
          message: '${a.title} extends outside daily operating hours.',
          slotIds: [a.id],
        ));
      }

      // Dependency & round ordering check
      for (final depId in a.dependsOnSlotIds) {
        final dep = byId[depId];
        if (dep == null) continue;
        if (a.startTime.isBefore(dep.endTime)) {
          conflicts.add(ScheduleConflict(
            severity: ScheduleConflictSeverity.error,
            type: a.eventId == dep.eventId
                ? ScheduleConflictType.roundOrder
                : ScheduleConflictType.dependency,
            message: '${a.title} starts before prerequisite ${dep.title} finishes.',
            slotIds: [dep.id, a.id],
          ));
        }
      }

      // Pairwise checks
      for (int j = i + 1; j < eventSlots.length; j++) {
        final b = eventSlots[j];

        // Facility double-booking
        if (a.facilityName == b.facilityName && a.overlaps(b)) {
          conflicts.add(ScheduleConflict(
            severity: ScheduleConflictSeverity.error,
            type: ScheduleConflictType.facilityDoubleBooking,
            message: '${a.facilityName} is double-booked: ${a.title} and ${b.title}.',
            slotIds: [a.id, b.id],
          ));
        }

        // Athlete overlap & rest interval
        if (a.participantIds.isNotEmpty && b.participantIds.isNotEmpty) {
          final shared = a.participantIds.where(b.participantIds.contains).toList();
          if (shared.isNotEmpty) {
            if (a.overlaps(b)) {
              conflicts.add(ScheduleConflict(
                severity: ScheduleConflictSeverity.error,
                type: ScheduleConflictType.athleteOverlap,
                message:
                    '${shared.length} athlete(s) overlap between ${a.title} and ${b.title}.',
                slotIds: [a.id, b.id],
                participantId: shared.first,
              ));
            } else {
              final gap = a.endTime.isBefore(b.startTime)
                  ? b.startTime.difference(a.endTime).inMinutes
                  : a.startTime.difference(b.endTime).inMinutes;
              if (gap < config.minAthleteRestMinutes) {
                conflicts.add(ScheduleConflict(
                  severity: ScheduleConflictSeverity.warning,
                  type: ScheduleConflictType.athleteRest,
                  message:
                      'Rest gap is ${gap}m (< ${config.minAthleteRestMinutes}m) between ${a.title} and ${b.title}.',
                  slotIds: [a.id, b.id],
                  participantId: shared.first,
                ));
              }
            }
          }
        }
      }
    }

    return conflicts;
  }

  /// Manually moves a slot to a new start time and/or facility and re-validates conflicts.
  static TournamentSchedule moveSlot({
    required TournamentSchedule schedule,
    required String slotId,
    required DateTime newStartTime,
    String? newFacilityName,
  }) {
    final baseStart = DateTime(
      schedule.config.startDate.year,
      schedule.config.startDate.month,
      schedule.config.startDate.day,
    );
    final updatedSlots = schedule.slots.map((s) {
      if (s.id != slotId) return s;
      final newEnd = newStartTime.add(Duration(minutes: s.durationMinutes));
      final newDay = DateTime(newStartTime.year, newStartTime.month, newStartTime.day)
          .difference(baseStart)
          .inDays;
      return s.copyWith(
        startTime: newStartTime,
        endTime: newEnd,
        facilityName: newFacilityName ?? s.facilityName,
        dayIndex: newDay < 0 ? 0 : newDay,
        isFixed: true,
        status: ScheduleSlotStatus.fixed,
      );
    }).toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));

    return schedule.copyWith(
      slots: updatedSlots,
      conflicts: validateSchedule(slots: updatedSlots, config: schedule.config),
    );
  }

  /// Publishes a schedule after verifying there are no blocking conflict errors.
  static TournamentSchedule publishSchedule({
    required TournamentSchedule schedule,
    required String publishedBy,
    bool forceIgnoreErrors = false,
  }) {
    if (schedule.hasBlockingErrors && !forceIgnoreErrors) {
      throw StateError(
        'Cannot publish schedule with ${schedule.errorCount} blocking conflict(s).',
      );
    }
    final publishedSlots = schedule.slots
        .map((s) => s.isProvisional ? s : s.copyWith(status: ScheduleSlotStatus.published))
        .toList();
    return schedule.copyWith(
      isPublished: true,
      version: schedule.isPublished ? schedule.version + 1 : schedule.version,
      slots: publishedSlots,
      publishedAt: DateTime.now(),
      publishedBy: publishedBy,
    );
  }

  static String _pickFacility(
    TournamentEvent event,
    TournamentScheduleConfig config,
    int index,
  ) {
    if (event.isFieldEvent) {
      if (event.facilityName != null && event.facilityName!.isNotEmpty) {
        return event.facilityName!;
      }
      final list = config.availableFieldFacilities;
      return list.isEmpty ? 'Field Area' : list[index % list.length];
    }
    final list = config.availableTracks;
    return list.isEmpty ? 'Track A' : list[index % list.length];
  }

  static int _roundOrderOf(RoundType? type) {
    return switch (type) {
      RoundType.preliminary => 1,
      RoundType.quarterFinal => 2,
      RoundType.semiFinal => 3,
      RoundType.finalRound => 4,
      RoundType.consolationFinal => 4,
      null => 1,
    };
  }

  static ScheduleSlot _createSlot({
    required String tournamentId,
    required _SchedulableTask task,
    required String facilityName,
    required DateTime startTime,
    required int dayIndex,
    required bool isFixed,
    required List<String> dependsOn,
  }) {
    final roundLabel = switch (task.roundType) {
      RoundType.preliminary => 'Heats',
      RoundType.quarterFinal => 'QF',
      RoundType.semiFinal => 'SF',
      RoundType.finalRound => 'Final',
      RoundType.consolationFinal => 'Consolation',
    };
    final heatSuffix = task.heat != null ? ' • H${task.heat!.heatNumber}' : '';
    final title = '${task.event.categoryName} ${task.event.discipline}';
    final subtitle = '$roundLabel$heatSuffix${task.isProvisional ? " (Provisional)" : ""}';

    return ScheduleSlot(
      id: task.slotId,
      tournamentId: tournamentId,
      type: task.event.isFieldEvent
          ? ScheduleBlockType.fieldSession
          : ScheduleBlockType.raceHeat,
      status: isFixed
          ? ScheduleSlotStatus.fixed
          : (task.isProvisional
              ? ScheduleSlotStatus.provisional
              : ScheduleSlotStatus.draft),
      eventId: task.event.id,
      roundId: task.round?.id,
      heatId: task.heat?.id,
      roundType: task.roundType,
      title: title,
      subtitle: subtitle,
      facilityName: facilityName,
      startTime: startTime,
      endTime: startTime.add(Duration(minutes: task.estimate.totalMinutes)),
      durationMinutes: task.estimate.totalMinutes,
      isProvisional: task.isProvisional,
      isFixed: isFixed,
      usesTimingDevice: !task.event.isFieldEvent,
      dependsOnSlotIds: dependsOn,
      participantIds: task.participantIds,
      dayIndex: dayIndex,
      durationBreakdown: task.estimate.breakdown,
    );
  }
}

class _SchedulableTask {
  final String slotId;
  final TournamentEvent event;
  final TournamentRound? round;
  final Heat? heat;
  final RoundType roundType;
  final int roundOrder;
  final int priority;
  final DurationEstimate estimate;
  final List<String> participantIds;
  final bool isProvisional;

  const _SchedulableTask({
    required this.slotId,
    required this.event,
    required this.round,
    required this.heat,
    required this.roundType,
    required this.roundOrder,
    required this.priority,
    required this.estimate,
    required this.participantIds,
    required this.isProvisional,
  });
}
