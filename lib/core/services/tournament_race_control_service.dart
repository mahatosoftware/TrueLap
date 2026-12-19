import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/age_eligibility_service.dart';
import 'package:truelap/core/services/medal_tally_service.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';
import 'package:truelap/features/fixtures/qualification_engine.dart';

class ActiveTimingSessionException implements Exception {
  final String message;
  const ActiveTimingSessionException(this.message);
  @override
  String toString() => message;
}

class MedalTallyEntry {
  final String teamName;
  final int gold;
  final int silver;
  final int bronze;
  final int points;

  const MedalTallyEntry({
    required this.teamName,
    this.gold = 0,
    this.silver = 0,
    this.bronze = 0,
    this.points = 0,
  });
}

class HeatProgressionResult {
  final Tournament updatedTournament;
  final bool roundCompleted;
  final bool nextRoundGenerated;
  final TournamentRound? generatedNextRound;
  final String? nextHeatId;
  final String? nextRoundId;
  final List<QualifiedAthlete> qualifiers;

  const HeatProgressionResult({
    required this.updatedTournament,
    this.roundCompleted = false,
    this.nextRoundGenerated = false,
    this.generatedNextRound,
    this.nextHeatId,
    this.nextRoundId,
    this.qualifiers = const [],
  });
}

/// Centralized, non-global controller for Tournament hierarchy, Race Session Context,
/// persistence, and automatic heat/round progression.
class TournamentRaceControlController extends ChangeNotifier {
  Directory? storageDirectoryOverride;
  TournamentRaceControlController({this.storageDirectoryOverride});

  void setStorageDirectory(Directory dir) {
    storageDirectoryOverride = dir;
  }

  final List<Tournament> _tournaments = [];
  RaceSessionContext? _activeSession;

  List<Tournament> get tournaments => List.unmodifiable(_tournaments);
  RaceSessionContext? get activeSession => _activeSession;

  Tournament? get activeTournament {
    if (_activeSession == null) return _tournaments.isEmpty ? null : _tournaments.first;
    final idx = _tournaments.indexWhere((t) => t.id == _activeSession!.tournamentId);
    return idx == -1 ? (_tournaments.isEmpty ? null : _tournaments.first) : _tournaments[idx];
  }

  TournamentEvent? get activeEvent {
    final t = activeTournament;
    if (t == null || _activeSession == null) return t?.events.isNotEmpty == true ? t!.events.first : null;
    final idx = t.events.indexWhere((e) => e.id == _activeSession!.eventId);
    return idx == -1 ? (t.events.isNotEmpty ? t.events.first : null) : t.events[idx];
  }

  TournamentRound? get activeRound {
    final ev = activeEvent;
    if (ev == null || _activeSession == null) return ev?.rounds.isNotEmpty == true ? ev!.rounds.first : null;
    final idx = ev.rounds.indexWhere((r) => r.id == _activeSession!.roundId);
    return idx == -1 ? (ev.rounds.isNotEmpty ? ev.rounds.first : null) : ev.rounds[idx];
  }

  Heat? get activeHeat {
    final rd = activeRound;
    if (rd == null || _activeSession == null) return rd?.heats.isNotEmpty == true ? rd!.heats.first : null;
    final idx = rd.heats.indexWhere((h) => h.id == _activeSession!.heatId);
    return idx == -1 ? (rd.heats.isNotEmpty ? rd.heats.first : null) : rd.heats[idx];
  }

  File get _stateFile {
    final dir = storageDirectoryOverride ?? Directory.systemTemp;
    return File('${dir.path}/truelap_tournament_state_v1.json');
  }

  static Map<String, dynamic> _decodeRaceControlState(String raw) =>
      jsonDecode(raw) as Map<String, dynamic>;

  /// Clears all locally cached tournaments, active session, and persisted state file.
  Future<void> clearAllState() async {
    _tournaments.clear();
    _activeSession = null;
    try {
      final file = _stateFile;
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
    notifyListeners();
  }

  /// Removes locally cached tournaments for [orgId] that no longer exist in Firestore
  /// (e.g. after a database drop or remote deletion).
  Future<void> pruneOrgTournaments(String orgId, Set<String> activeRemoteIds) async {
    if (orgId.isEmpty) return;
    final beforeCount = _tournaments.length;
    _tournaments.removeWhere(
      (t) => t.orgId == orgId && !activeRemoteIds.contains(t.id),
    );
    if (_activeSession != null &&
        !_tournaments.any((t) => t.id == _activeSession!.tournamentId)) {
      _activeSession = null;
    }
    if (_tournaments.length != beforeCount) {
      notifyListeners();
      await _persistState();
    }
  }

  /// Restores persisted tournaments and active race session from local storage.
  Future<void> restoreState() async {
    try {
      final file = _stateFile;
      if (!await file.exists()) return;
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return;
      final decoded = raw.length > 4096
          ? await compute(_decodeRaceControlState, raw)
          : _decodeRaceControlState(raw);
      final list = decoded['tournaments'] as List<dynamic>? ?? const [];
      _tournaments
        ..clear()
        ..addAll(list.map((e) => Tournament.fromJson(e as Map<String, dynamic>)));
      if (decoded['activeSession'] != null) {
        _activeSession = RaceSessionContext.fromJson(decoded['activeSession'] as Map<String, dynamic>);
      }
      notifyListeners();
    } catch (_) {
      // Safe fallback if storage is unavailable or corrupted
    }
  }

  Future<void> _persistState() async {
    try {
      final file = _stateFile;
      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }
      await file.writeAsString(jsonEncode({
        'tournaments': _tournaments.map((t) => t.toJson()).toList(),
        'activeSession': _activeSession?.toJson(),
      }));
    } catch (_) {}
  }

  /// Registers or updates a tournament in the controller and persists it.
  Future<void> upsertTournament(Tournament tournament, {bool activateFirstHeat = false}) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournament.id);
    if (idx >= 0) {
      _tournaments[idx] = tournament;
    } else {
      _tournaments.add(tournament);
    }

    if (activateFirstHeat || _activeSession == null) {
      _activateFirstAvailableHeat(tournament, forceSwitch: true);
    }
    notifyListeners();
    await _persistState();
  }

  /// Duplicates an existing tournament configuration as a new independent tournament template.
  Future<Tournament> duplicateTournament({
    required String sourceTournamentId,
    required String newName,
    String? newVenue,
    String? newSessionPin,
  }) async {
    final source = _tournaments.firstWhere((t) => t.id == sourceTournamentId);
    final newId = 'trn_${DateTime.now().millisecondsSinceEpoch}';
    final clonedEvents = <TournamentEvent>[];

    for (int i = 0; i < source.events.length; i++) {
      final ev = source.events[i];
      final newEvId = '${newId}_ev_$i';
      final newRoundId = '${newEvId}_r1';
      final catParticipants = source.participants.where((p) => p.category == ev.categoryName).toList();
      final heats = HeatGenerator.generateHeats(
        raceId: newEvId,
        participants: catParticipants,
        laneCount: source.laneCount,
        mode: ev.seedingMode,
      ).map((h) => h.copyWith(roundId: newRoundId, roundType: RoundType.preliminary)).toList();

      clonedEvents.add(TournamentEvent(
        id: newEvId,
        tournamentId: newId,
        categoryId: ev.categoryId,
        categoryName: ev.categoryName,
        discipline: ev.discipline,
        distanceMeters: ev.distanceMeters,
        sportType: ev.sportType,
        qualificationRule: ev.qualificationRule,
        seedingMode: ev.seedingMode,
        rounds: [
          TournamentRound(
            id: newRoundId,
            eventId: newEvId,
            roundType: heats.length <= 1 ? RoundType.finalRound : RoundType.preliminary,
            roundNumber: 1,
            heats: heats,
            qualificationRule: ev.qualificationRule,
          ),
        ],
      ));
    }

    final duplicated = Tournament(
      id: newId,
      orgId: source.orgId,
      name: newName,
      venue: newVenue ?? source.venue,
      laneCount: source.laneCount,
      startDate: DateTime.now(),
      endDate: DateTime.now().add(const Duration(days: 2)),
      sessionPin: newSessionPin ?? source.sessionPin,
      categories: source.categories
          .map((c) => EventCategory(
                id: '${newId}_${c.id}',
                eventId: newId,
                name: c.name,
                sportType: c.sportType,
                genderEligibility: c.genderEligibility,
              ))
          .toList(),
      events: clonedEvents,
      participants: source.participants.map((p) => p.copyWith()).toList(),
      scoringRules: Map<int, int>.from(source.scoringRules),
    );

    await upsertTournament(duplicated, activateFirstHeat: true);
    return duplicated;
  }

  void _activateFirstAvailableHeat(Tournament tournament, {bool forceSwitch = false}) {
    for (final ev in tournament.events) {
      for (final rd in ev.rounds) {
        if (rd.heats.isNotEmpty) {
          final targetHeat = rd.heats.firstWhere(
            (h) => h.status != 'COMPLETED',
            orElse: () => rd.heats.first,
          );
          _activeSession = RaceSessionContext(
            tournamentId: tournament.id,
            categoryId: ev.categoryId,
            eventId: ev.id,
            roundId: rd.id,
            heatId: targetHeat.id,
            isTimingActive: false,
            updatedAt: DateTime.now(),
          );
          return;
        }
      }
    }
    if (forceSwitch || _activeSession == null) {
      _activeSession = RaceSessionContext(
        tournamentId: tournament.id,
        categoryId: '',
        eventId: '',
        roundId: '',
        heatId: '',
        isTimingActive: false,
        updatedAt: DateTime.now(),
      );
    }
  }

  /// Marks whether timing is currently active on the active race session.
  Future<void> setTimingActive(bool isActive) async {
    if (_activeSession == null) return;
    _activeSession = _activeSession!.copyWith(
      isTimingActive: isActive,
      updatedAt: DateTime.now(),
    );
    await _persistState();
    notifyListeners();
  }

  /// Switches the active Race Session Context. Throws [ActiveTimingSessionException]
  /// if timing is currently active and [forceSwitch] is false.
  Future<void> selectRaceSession({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    bool forceSwitch = false,
  }) async {
    if (_activeSession != null && _activeSession!.isTimingActive && !forceSwitch) {
      throw const ActiveTimingSessionException(
        'Timing session is currently active. Stop or confirm before switching races.',
      );
    }

    final t = _tournaments.firstWhere((item) => item.id == tournamentId);
    final ev = t.events.firstWhere((item) => item.id == eventId);
    ev.rounds.firstWhere((item) => item.id == roundId).heats.firstWhere((item) => item.id == heatId);

    _activeSession = RaceSessionContext(
      tournamentId: tournamentId,
      categoryId: ev.categoryId,
      eventId: eventId,
      roundId: roundId,
      heatId: heatId,
      isTimingActive: false,
      updatedAt: DateTime.now(),
    );
    notifyListeners();
    await _persistState();
  }

  /// Switches tournament without mixing race data from any other tournament.
  Future<void> switchTournament(String tournamentId, {bool forceSwitch = false}) async {
    if (_activeSession != null && _activeSession!.isTimingActive && !forceSwitch) {
      throw const ActiveTimingSessionException(
        'Timing session is currently active. Stop or confirm before switching tournaments.',
      );
    }
    final t = _tournaments.firstWhere((item) => item.id == tournamentId);
    _activateFirstAvailableHeat(t, forceSwitch: true);
    notifyListeners();
    await _persistState();
  }

  /// Closes / archives a tournament so it is marked as completed.
  Future<void> closeTournament(String tournamentId) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    _tournaments[idx] = _tournaments[idx].copyWith(
      isClosed: true,
      closedAt: DateTime.now(),
    );
    notifyListeners();
    await _persistState();
  }

  /// Reopens a previously closed tournament.
  Future<void> reopenTournament(String tournamentId) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    _tournaments[idx] = _tournaments[idx].copyWith(
      isClosed: false,
      clearClosedAt: true,
    );
    notifyListeners();
    await _persistState();
  }

  /// Finds an existing tournament by 7-char ID + PIN, or registers a remote
  /// tournament shell locally when joining via QR code from another device.
  Future<Tournament?> joinTournamentByCode({
    required String tournamentId,
    required String pin,
    String? tournamentName,
  }) async {
    final normId = tournamentId.trim().toUpperCase();
    final normPin = pin.trim();
    final existingIdx = _tournaments.indexWhere((t) => t.id.toUpperCase() == normId);
    if (existingIdx >= 0) {
      final existing = _tournaments[existingIdx];
      if (existing.sessionPin.trim() != normPin && normPin.isNotEmpty) {
        return null;
      }
      _activateFirstAvailableHeat(existing, forceSwitch: true);
      notifyListeners();
      await _persistState();
      return existing;
    }

    // Remote tournament scanned via QR: create local synced shell so user can join & await role assignment
    if (normId.length != 7 || normPin.isEmpty) return null;
    final now = DateTime.now();
    final joined = Tournament(
      id: normId,
      orgId: 'org_joined',
      ownerId: 'remote_owner',
      name: (tournamentName != null && tournamentName.trim().isNotEmpty)
          ? tournamentName.trim()
          : 'Tournament $normId',
      venue: 'Synced Session',
      startDate: now,
      endDate: now.add(const Duration(days: 1)),
      sessionPin: normPin,
    );
    _tournaments.add(joined);
    notifyListeners();
    await _persistState();
    return joined;
  }

  /// Updates lane assignments for a heat before the race starts.
  Future<void> updateHeatLanes({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    required List<Lane> updatedLanes,
  }) async {
    final tIdx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (tIdx < 0) return;
    final t = _tournaments[tIdx];

    final updatedEvents = t.events.map((ev) {
      if (ev.id != eventId) return ev;
      final updatedRounds = ev.rounds.map((rd) {
        if (rd.id != roundId) return rd;
        final updatedHeats = rd.heats.map((h) {
          if (h.id != heatId) return h;
          return h.copyWith(lanes: updatedLanes);
        }).toList();
        return rd.copyWith(heats: updatedHeats);
      }).toList();
      return ev.copyWith(rounds: updatedRounds);
    }).toList();

    _tournaments[tIdx] = t.copyWith(events: updatedEvents);
    await _persistState();
    notifyListeners();
  }

  /// Approves a heat's official results, marks the heat COMPLETED, and automatically
  /// evaluates qualifiers + generates the next round (e.g. Final) when all heats in
  /// the current round are approved.
  ///
  /// Will NOT progress if result status is pending or disputed.
  /// Will NOT generate duplicate rounds or duplicate qualification records.
  Future<HeatProgressionResult> approveHeatAndProgress({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    required OfficialResult result,
    bool isDisputed = false,
  }) async {
    final tIdx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (tIdx < 0) {
      throw StateError('Tournament $tournamentId not found');
    }
    final t = _tournaments[tIdx];

    // Guard: do not progress pending or disputed results
    if (isDisputed || result.rankings.isEmpty) {
      final updatedResults = Map<String, OfficialResult>.from(t.heatResults)..[heatId] = result;
      _tournaments[tIdx] = t.copyWith(heatResults: updatedResults);
      await _persistState();
      notifyListeners();
      return HeatProgressionResult(updatedTournament: _tournaments[tIdx]);
    }

    final evIdx = t.events.indexWhere((e) => e.id == eventId);
    if (evIdx < 0) throw StateError('Event $eventId not found');
    final ev = t.events[evIdx];

    final rdIdx = ev.rounds.indexWhere((r) => r.id == roundId);
    if (rdIdx < 0) throw StateError('Round $roundId not found');
    final rd = ev.rounds[rdIdx];

    // Mark heat completed and store official result
    final updatedHeats = rd.heats.map((h) {
      if (h.id == heatId) {
        return h.copyWith(status: 'COMPLETED');
      }
      return h;
    }).toList();

    final updatedHeatResults = Map<String, OfficialResult>.from(t.heatResults)..[heatId] = result;

    final allHeatsCompleted = updatedHeats.isNotEmpty && updatedHeats.every((h) => h.status == 'COMPLETED');
    var updatedRound = rd.copyWith(
      heats: updatedHeats,
      isCompleted: allHeatsCompleted,
    );

    TournamentRound? generatedNextRound;
    bool nextRoundGenerated = false;
    List<QualifiedAthlete> qualifiers = updatedRound.qualifiers;

    final updatedRounds = List<TournamentRound>.from(ev.rounds);
    updatedRounds[rdIdx] = updatedRound;

    // Check if we should evaluate qualification and generate next round
    final hasNextRoundAlready = rdIdx + 1 < updatedRounds.length;
    if (allHeatsCompleted && rd.roundType != RoundType.finalRound && !hasNextRoundAlready) {
      final completedResults = updatedHeats
          .map((h) => updatedHeatResults[h.id])
          .whereType<OfficialResult>()
          .toList();

      final outcome = QualificationEngine.evaluateQualification(
        heatsInRound: updatedHeats,
        completedResults: completedResults,
        rule: rd.qualificationRule,
        isFieldEvent: ev.isFieldEvent,
      );

      if (outcome.isReady && outcome.allQualifiers.isNotEmpty) {
        qualifiers = outcome.allQualifiers;
        updatedRound = updatedRound.copyWith(qualifiers: qualifiers);
        updatedRounds[rdIdx] = updatedRound;

        final cap = ev.maxAthletesPerHeat ?? t.trackConfig.maxAthletesPerHeat;
        final needsSemi = rd.roundType == RoundType.preliminary &&
            qualifiers.length > cap &&
            cap > 0;
        final targetRoundType = rd.roundType == RoundType.quarterFinal
            ? RoundType.semiFinal
            : (needsSemi ? RoundType.semiFinal : RoundType.finalRound);
        final nextRoundId = '${ev.id}_r${rd.roundNumber + 1}_${targetRoundType.name}';

        final nextHeats = QualificationEngine.generateNextRoundHeats(
          raceId: ev.id,
          targetRoundId: nextRoundId,
          targetRoundType: targetRoundType,
          outcome: outcome,
          originalParticipants: t.participants,
          laneCount: t.laneCount,
          seedingMode: ev.seedingMode,
        );

        if (nextHeats.isNotEmpty) {
          generatedNextRound = TournamentRound(
            id: nextRoundId,
            eventId: ev.id,
            roundType: targetRoundType,
            roundNumber: rd.roundNumber + 1,
            heats: nextHeats,
            qualificationRule: ev.qualificationRule,
          );
          updatedRounds.add(generatedNextRound);
          nextRoundGenerated = true;
        }
      }
    }

    final updatedEvents = List<TournamentEvent>.from(t.events);
    updatedEvents[evIdx] = ev.copyWith(rounds: updatedRounds);

    // Record persistent QualificationRecord entries (deduplicated by targetRoundId + bib)
    final updatedQualRecords = List<QualificationRecord>.from(t.qualificationRecords);
    if (generatedNextRound != null && qualifiers.isNotEmpty) {
      final existingKeys = updatedQualRecords
          .map((q) => '${q.targetRoundId}::${q.bibNumber}')
          .toSet();
      final pByBib = {for (final p in t.participants) p.bibNumber: p};
      for (final q in qualifiers) {
        final key = '${generatedNextRound.id}::${q.athlete.bibNumber}';
        if (!existingKeys.add(key)) continue;
        final p = pByBib[q.athlete.bibNumber];
        updatedQualRecords.add(QualificationRecord(
          id: 'qual_${generatedNextRound.id}_${q.athlete.bibNumber}',
          tournamentId: t.id,
          eventId: ev.id,
          sourceRoundId: rd.id,
          sourceHeatId: q.sourceHeatId,
          targetRoundId: generatedNextRound.id,
          participantId: p?.id ?? 'p_${q.athlete.bibNumber}',
          bibNumber: q.athlete.bibNumber,
          participantName: q.athlete.participantName,
          teamName: q.athlete.teamName,
          qualificationMark: q.qualificationMark,
          sourceRank: q.heatRank,
          markMillis: q.totalTimeMillis,
          qualifiedAt: DateTime.now(),
        ));
      }
    }

    var updatedTournament = t.copyWith(
      events: updatedEvents,
      heatResults: updatedHeatResults,
      qualificationRecords: updatedQualRecords,
    );
    // Keep normalized MedalAward records synchronized with approved finals
    updatedTournament = updatedTournament.copyWith(
      medalAwards: MedalTallyService.computeAwards(updatedTournament),
    );
    _tournaments[tIdx] = updatedTournament;

    // Determine next uncompleted heat in this event
    String? nextHeatId;
    String? nextRoundId;
    for (final r in updatedRounds) {
      for (final h in r.heats) {
        if (h.status != 'COMPLETED') {
          nextHeatId = h.id;
          nextRoundId = r.id;
          break;
        }
      }
      if (nextHeatId != null) break;
    }

    // Clear active timing flag after approval
    if (_activeSession != null && _activeSession!.heatId == heatId) {
      _activeSession = _activeSession!.copyWith(isTimingActive: false, updatedAt: DateTime.now());
    }

    await _persistState();
    notifyListeners();

    return HeatProgressionResult(
      updatedTournament: updatedTournament,
      roundCompleted: allHeatsCompleted,
      nextRoundGenerated: nextRoundGenerated,
      generatedNextRound: generatedNextRound,
      nextHeatId: nextHeatId,
      nextRoundId: nextRoundId,
      qualifiers: qualifiers,
    );
  }

  /// Advances Race Control to the next uncompleted heat in the active event (or next event).
  /// Returns true if a next heat was found and loaded.
  Future<bool> advanceToNextHeat() async {
    final t = activeTournament;
    final ev = activeEvent;
    if (t == null || ev == null) return false;

    for (final rd in ev.rounds) {
      for (final h in rd.heats) {
        if (h.status != 'COMPLETED') {
          await selectRaceSession(
            tournamentId: t.id,
            eventId: ev.id,
            roundId: rd.id,
            heatId: h.id,
            forceSwitch: true,
          );
          return true;
        }
      }
    }

    // Otherwise check subsequent events in the same tournament
    for (final otherEv in t.events) {
      for (final rd in otherEv.rounds) {
        for (final h in rd.heats) {
          if (h.status != 'COMPLETED') {
            await selectRaceSession(
              tournamentId: t.id,
              eventId: otherEv.id,
              roundId: rd.id,
              heatId: h.id,
              forceSwitch: true,
            );
            return true;
          }
        }
      }
    }
    return false;
  }

  /// Returns combined rankings across all heats of an event, sorted by fastest time.
  List<RankedAthlete> combinedEventRankings(String tournamentId, String eventId) {
    final t = _tournaments.firstWhere((item) => item.id == tournamentId);
    final ev = t.events.firstWhere((item) => item.id == eventId);
    final all = <RankedAthlete>[];
    for (final rd in ev.rounds) {
      for (final h in rd.heats) {
        final res = t.heatResults[h.id];
        if (res != null) {
          all.addAll(res.rankings);
        }
      }
    }
    all.sort((a, b) {
      if (a.elapsedMillis <= 0 && b.elapsedMillis <= 0) return a.rank.compareTo(b.rank);
      if (a.elapsedMillis <= 0) return 1;
      if (b.elapsedMillis <= 0) return -1;
      return a.elapsedMillis.compareTo(b.elapsedMillis);
    });
    return [
      for (int i = 0; i < all.length; i++) all[i].copyWith(rank: i + 1),
    ];
  }

  /// Returns medal tally strictly from approved/announced final results in a tournament.
  List<MedalTallyEntry> medalTally(String tournamentId) {
    final t = _tournaments.firstWhere((item) => item.id == tournamentId);
    final report = MedalTallyService.buildReport(t);
    return report.teamStandings
        .map((s) => MedalTallyEntry(
              teamName: s.teamName,
              gold: s.gold,
              silver: s.silver,
              bronze: s.bronze,
              points: s.points,
            ))
        .toList();
  }

  /// Returns full tournament medal report (team, athlete, event podium, gender, category).
  TournamentMedalReport getMedalReport(String tournamentId) {
    final t = _tournaments.firstWhere((item) => item.id == tournamentId);
    return MedalTallyService.buildReport(t);
  }

  /// Computes overall progress metrics for a Meet / Organizer Dashboard.
  MeetProgressSummary getMeetProgress(String tournamentId) {
    final t = _tournaments.firstWhere((item) => item.id == tournamentId);
    int totalRaces = 0;
    int heatsCompleted = 0;
    int finalsPending = 0;
    int awaitingReview = 0;
    int approvedCount = 0;
    int announcedCount = 0;
    int eventsAwaitingHeats = 0;
    int eventsReady = 0;

    final teamNames = <String>{
      for (final p in t.participants)
        if (p.teamName.trim().isNotEmpty) p.teamName.trim(),
      for (final team in t.teams)
        if (team.name.trim().isNotEmpty) team.name.trim(),
    };

    for (final ev in t.events) {
      final hasHeats = ev.rounds.any((r) => r.heats.isNotEmpty);
      if (!hasHeats) {
        eventsAwaitingHeats++;
      } else {
        final evDone = ev.rounds.every((r) => r.heats.every((h) {
              final rec = t.reviewRecords[h.id];
              final status = rec?.status ?? MeetRaceStatus.fromString(h.workflowStatus);
              return status == MeetRaceStatus.approved || status == MeetRaceStatus.announced;
            }));
        if (!evDone) eventsReady++;
      }

      for (final rd in ev.rounds) {
        for (final h in rd.heats) {
          totalRaces++;
          final rec = t.reviewRecords[h.id];
          final status = rec?.status ?? MeetRaceStatus.fromString(h.workflowStatus);
          if (h.status == 'COMPLETED' ||
              status == MeetRaceStatus.completed ||
              status == MeetRaceStatus.approved ||
              status == MeetRaceStatus.announced) {
            heatsCompleted++;
          }
          if (rd.roundType == RoundType.finalRound &&
              status != MeetRaceStatus.approved &&
              status != MeetRaceStatus.announced) {
            finalsPending++;
          }
          if (status == MeetRaceStatus.awaitingReview) awaitingReview++;
          if (status == MeetRaceStatus.approved) approvedCount++;
          if (status == MeetRaceStatus.announced || t.announcements.containsKey(h.id)) {
            announcedCount++;
          }
        }
      }
    }

    return MeetProgressSummary(
      totalEvents: t.events.length,
      totalAthletes: t.participants.length,
      totalTeams: teamNames.length,
      totalEventRegistrations: t.eventRegistrations.length,
      eventsAwaitingHeatGeneration: eventsAwaitingHeats,
      eventsReadyForCompetition: eventsReady,
      totalRacesGenerated: totalRaces,
      heatsCompleted: heatsCompleted,
      finalsPending: finalsPending,
      awaitingReview: awaitingReview,
      approvedResults: approvedCount,
      announcedWinners: announcedCount,
    );
  }

  Tournament _updateHeatInTournament(
    Tournament t,
    String eventId,
    String roundId,
    String heatId,
    Heat Function(Heat h) transform,
  ) {
    final events = t.events.map((ev) {
      if (ev.id != eventId) return ev;
      final rounds = ev.rounds.map((rd) {
        if (rd.id != roundId) return rd;
        final heats = rd.heats.map((h) => h.id == heatId ? transform(h) : h).toList();
        return rd.copyWith(heats: heats);
      }).toList();
      return ev.copyWith(rounds: rounds);
    }).toList();
    return t.copyWith(events: events);
  }

  ResultAuditEntry _newAudit({
    required String action,
    required String actorUserId,
    required String actorName,
    String? reason,
    String? originalValue,
    String? revisedValue,
  }) =>
      ResultAuditEntry(
        id: 'audit_${DateTime.now().microsecondsSinceEpoch}',
        timestamp: DateTime.now(),
        actorUserId: actorUserId,
        actorName: actorName,
        action: action,
        reason: reason,
        originalValue: originalValue,
        revisedValue: revisedValue,
      );

  /// Updates the workflow status of a heat (Called, In Progress, Completed, etc.) and records audit history.
  Future<void> updateHeatWorkflowStatus({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    required MeetRaceStatus status,
    required String actorUserId,
    required String actorName,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    var t = _tournaments[idx];
    final prevRecord = t.reviewRecords[heatId] ?? ResultReviewRecord(heatId: heatId, eventId: eventId);
    if (prevRecord.status == MeetRaceStatus.approved || prevRecord.status == MeetRaceStatus.announced) {
      throw StateError('Approved or announced results cannot be reverted directly.');
    }

    final legacyStatus = switch (status) {
      MeetRaceStatus.inProgress => 'IN_PROGRESS',
      MeetRaceStatus.completed ||
      MeetRaceStatus.awaitingReview ||
      MeetRaceStatus.approved ||
      MeetRaceStatus.announced =>
        'COMPLETED',
      _ => 'SCHEDULED',
    };

    t = _updateHeatInTournament(
      t,
      eventId,
      roundId,
      heatId,
      (h) => h.copyWith(status: legacyStatus, workflowStatus: status.name),
    );
    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[heatId] = prevRecord.copyWith(
      status: status,
      auditLog: [
        ...prevRecord.auditLog,
        _newAudit(
          action: 'status_${status.name}',
          actorUserId: actorUserId,
          actorName: actorName,
          originalValue: prevRecord.status.label,
          revisedValue: status.label,
        ),
      ],
    );
    _tournaments[idx] = t.copyWith(reviewRecords: updatedRecords);
    notifyListeners();
    await _persistState();
  }

  /// Locks or unlocks heat lane assignments once confirmed.
  Future<void> setHeatLock({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    required bool locked,
    required String actorUserId,
    required String actorName,
    String? reason,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    var t = _tournaments[idx];
    t = _updateHeatInTournament(t, eventId, roundId, heatId, (h) => h.copyWith(isLocked: locked));
    final prev = t.reviewRecords[heatId] ?? ResultReviewRecord(heatId: heatId, eventId: eventId);
    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[heatId] = prev.copyWith(
      auditLog: [
        ...prev.auditLog,
        _newAudit(
          action: locked ? 'heatLocked' : 'heatUnlocked',
          actorUserId: actorUserId,
          actorName: actorName,
          reason: reason,
        ),
      ],
    );
    final updatedAuditLogs = [
      ...t.auditLogs,
      TournamentAuditLog(
        id: 'tlog_${DateTime.now().microsecondsSinceEpoch}',
        tournamentId: tournamentId,
        userId: actorUserId,
        actorName: actorName,
        action: locked ? 'HEAT_LOCKED' : 'HEAT_UNLOCKED',
        entityType: 'heat',
        entityId: heatId,
        reason: reason,
        createdAt: DateTime.now(),
      ),
    ];
    _tournaments[idx] = t.copyWith(reviewRecords: updatedRecords, auditLogs: updatedAuditLogs);
    notifyListeners();
    await _persistState();
  }

  /// Moves an athlete between two heats in the same round and records an audit entry.
  Future<void> moveAthleteBetweenHeats({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String participantId,
    required String fromHeatId,
    required String toHeatId,
    required String actorUserId,
    required String actorName,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    final t = _tournaments[idx];
    final ev = t.events.firstWhere((e) => e.id == eventId);
    final rd = ev.rounds.firstWhere((r) => r.id == roundId);
    final updatedHeats = HeatGenerator.moveAthleteBetweenHeats(
      heats: rd.heats,
      participantId: participantId,
      fromHeatId: fromHeatId,
      toHeatId: toHeatId,
      maxPerHeat: t.trackConfig.maxAthletesPerHeat,
    );
    final events = t.events.map((e) {
      if (e.id != eventId) return e;
      return e.copyWith(
        rounds: e.rounds.map((r) => r.id == roundId ? r.copyWith(heats: updatedHeats) : r).toList(),
      );
    }).toList();
    final prev = t.reviewRecords[toHeatId] ?? ResultReviewRecord(heatId: toHeatId, eventId: eventId);
    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[toHeatId] = prev.copyWith(
      auditLog: [
        ...prev.auditLog,
        _newAudit(
          action: 'laneChanged',
          actorUserId: actorUserId,
          actorName: actorName,
          reason: 'Moved athlete $participantId from $fromHeatId to $toHeatId',
        ),
      ],
    );
    _tournaments[idx] = t.copyWith(events: events, reviewRecords: updatedRecords);
    notifyListeners();
    await _persistState();
  }

  /// Reassigns an athlete's lane within a heat and logs the change.
  Future<void> reassignAthleteLane({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    required String participantId,
    required int newLaneNumber,
    required String actorUserId,
    required String actorName,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    var t = _tournaments[idx];
    t = _updateHeatInTournament(
      t,
      eventId,
      roundId,
      heatId,
      (h) => HeatGenerator.reassignLane(
        heat: h,
        participantId: participantId,
        newLaneNumber: newLaneNumber,
      ),
    );
    final prev = t.reviewRecords[heatId] ?? ResultReviewRecord(heatId: heatId, eventId: eventId);
    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[heatId] = prev.copyWith(
      auditLog: [
        ...prev.auditLog,
        _newAudit(
          action: 'laneChanged',
          actorUserId: actorUserId,
          actorName: actorName,
          revisedValue: 'Lane $newLaneNumber for $participantId',
        ),
      ],
    );
    _tournaments[idx] = t.copyWith(reviewRecords: updatedRecords);
    notifyListeners();
    await _persistState();
  }

  /// Converts Field Event entries into a ranked [OfficialResult] preserving best/tie-break marks.
  static OfficialResult buildFieldEventOfficialResult({
    required String raceId,
    required String heatId,
    required List<FieldResultEntry> entries,
  }) {
    final sorted = List<FieldResultEntry>.from(entries)
      ..sort((a, b) {
        if (a.status != AthleteStatus.finished && b.status == AthleteStatus.finished) return 1;
        if (a.status == AthleteStatus.finished && b.status != AthleteStatus.finished) return -1;
        final bestCmp = b.bestMarkMeters.compareTo(a.bestMarkMeters);
        if (bestCmp != 0) return bestCmp;
        return b.secondBestMarkMeters.compareTo(a.secondBestMarkMeters);
      });

    final rankings = <RankedAthlete>[];
    for (int i = 0; i < sorted.length; i++) {
      final e = sorted[i];
      // Store best mark in millimeters inside elapsedMillis so standard ranking structures retain precision
      final markMillis = (e.bestMarkMeters * 1000).round();
      rankings.add(
        RankedAthlete(
          rank: i + 1,
          laneNumber: i + 1,
          bibNumber: e.bibNumber,
          participantName: e.participantName,
          teamName: e.teamName,
          elapsedMillis: markMillis,
          formattedTime: '${e.bestMarkMeters.toStringAsFixed(2)}m',
          status: e.status,
          remark: e.remarks,
        ),
      );
    }

    return OfficialResult(
      id: 'res_field_$heatId',
      raceId: raceId,
      heatId: heatId,
      version: 1,
      rankings: rankings,
      refereeUserId: 'field_official',
      refereeSignature: 'PENDING_REVIEW',
      signedAt: DateTime.now(),
      isPublished: false,
    );
  }

  /// Submits recorded race or field results for Reviewer / Chief Judge approval.
  Future<void> submitResultsForReview({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    required OfficialResult result,
    List<FieldResultEntry> fieldEntries = const [],
    required String actorUserId,
    required String actorName,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    var t = _tournaments[idx];
    final prev = t.reviewRecords[heatId] ?? ResultReviewRecord(heatId: heatId, eventId: eventId);
    if (prev.status == MeetRaceStatus.approved || prev.status == MeetRaceStatus.announced) {
      throw StateError('Approved results cannot be overwritten without unlocking/rejecting.');
    }

    final isResubmit = prev.status == MeetRaceStatus.correctionRequested;
    t = _updateHeatInTournament(
      t,
      eventId,
      roundId,
      heatId,
      (h) => h.copyWith(status: 'COMPLETED', workflowStatus: MeetRaceStatus.awaitingReview.name),
    );
    final updatedResults = Map<String, OfficialResult>.from(t.heatResults);
    updatedResults[heatId] = result.copyWith(isPublished: false);

    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    final preservedOriginal = prev.originalCapturedMillis.isNotEmpty
        ? prev.originalCapturedMillis
        : {
            for (final r in result.rankings) r.bibNumber: r.elapsedMillis,
          };
    updatedRecords[heatId] = prev.copyWith(
      status: MeetRaceStatus.awaitingReview,
      submittedBy: actorName,
      submittedAt: DateTime.now(),
      fieldEntries: fieldEntries.isNotEmpty ? fieldEntries : prev.fieldEntries,
      originalCapturedMillis: preservedOriginal,
      clearOfficialLock: true,
      auditLog: [
        ...prev.auditLog,
        _newAudit(
          action: isResubmit ? 'resubmitted' : 'submitted',
          actorUserId: actorUserId,
          actorName: actorName,
          revisedValue: '${result.rankings.length} athletes submitted',
        ),
      ],
    );
    _tournaments[idx] = t.copyWith(
      heatResults: updatedResults,
      reviewRecords: updatedRecords,
    );
    notifyListeners();
    await _persistState();
  }

  /// Reviewer requests a correction with reason, original & revised values, returning result to official.
  Future<void> requestCorrection({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    required String reason,
    String? originalValue,
    String? revisedValue,
    required String reviewerId,
    required String reviewerName,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    var t = _tournaments[idx];
    final prev = t.reviewRecords[heatId] ?? ResultReviewRecord(heatId: heatId, eventId: eventId);
    t = _updateHeatInTournament(
      t,
      eventId,
      roundId,
      heatId,
      (h) => h.copyWith(status: 'COMPLETED', workflowStatus: MeetRaceStatus.correctionRequested.name),
    );
    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[heatId] = prev.copyWith(
      status: MeetRaceStatus.correctionRequested,
      reviewerId: reviewerId,
      reviewerName: reviewerName,
      reviewedAt: DateTime.now(),
      reviewReason: reason,
      auditLog: [
        ...prev.auditLog,
        _newAudit(
          action: 'correctionRequested',
          actorUserId: reviewerId,
          actorName: reviewerName,
          reason: reason,
          originalValue: originalValue,
          revisedValue: revisedValue,
        ),
      ],
    );
    _tournaments[idx] = t.copyWith(reviewRecords: updatedRecords);
    notifyListeners();
    await _persistState();
  }

  /// Reviewer disqualifies an athlete with a reason prior to approval.
  Future<void> disqualifyAthleteInReview({
    required String tournamentId,
    required String eventId,
    required String heatId,
    required String bibNumber,
    required String reason,
    required String reviewerId,
    required String reviewerName,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    final t = _tournaments[idx];
    final res = t.heatResults[heatId];
    if (res == null) return;

    final updatedRankings = res.rankings.map((r) {
      if (r.bibNumber == bibNumber) {
        return r.copyWith(status: AthleteStatus.dsq, remark: reason);
      }
      return r;
    }).toList()
      ..sort((a, b) {
        if (a.status != AthleteStatus.finished && b.status == AthleteStatus.finished) return 1;
        if (a.status == AthleteStatus.finished && b.status != AthleteStatus.finished) return -1;
        return a.elapsedMillis.compareTo(b.elapsedMillis);
      });

    final reranked = [
      for (int i = 0; i < updatedRankings.length; i++) updatedRankings[i].copyWith(rank: i + 1),
    ];

    final updatedResults = Map<String, OfficialResult>.from(t.heatResults);
    updatedResults[heatId] = res.copyWith(rankings: reranked);

    final prev = t.reviewRecords[heatId] ?? ResultReviewRecord(heatId: heatId, eventId: eventId);
    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[heatId] = prev.copyWith(
      auditLog: [
        ...prev.auditLog,
        _newAudit(
          action: 'dqApplied',
          actorUserId: reviewerId,
          actorName: reviewerName,
          reason: reason,
          originalValue: 'Bib #$bibNumber: Finished',
          revisedValue: 'Bib #$bibNumber: DQ ($reason)',
        ),
      ],
    );
    _tournaments[idx] = t.copyWith(heatResults: updatedResults, reviewRecords: updatedRecords);
    notifyListeners();
    await _persistState();
  }

  /// Reviewer approves official results, unlocking Winner Announcement and next-round qualification.
  Future<HeatProgressionResult> approveResults({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    required String reviewerId,
    required String reviewerName,
    List<RankedAthlete>? confirmedRankings,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) {
      throw StateError('Tournament not found: $tournamentId');
    }
    var t = _tournaments[idx];
    final existingRes = t.heatResults[heatId];
    if (existingRes == null) {
      throw StateError('No submitted results found for heat $heatId.');
    }

    final approvedRes = existingRes.copyWith(
      rankings: confirmedRankings ?? existingRes.rankings,
      isPublished: true,
      refereeUserId: reviewerId,
      refereeSignature: reviewerName,
      signedAt: DateTime.now(),
    );

    t = _updateHeatInTournament(
      t,
      eventId,
      roundId,
      heatId,
      (h) => h.copyWith(status: 'COMPLETED', workflowStatus: MeetRaceStatus.approved.name),
    );
    final prev = t.reviewRecords[heatId] ?? ResultReviewRecord(heatId: heatId, eventId: eventId);
    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[heatId] = prev.copyWith(
      status: MeetRaceStatus.approved,
      reviewerId: reviewerId,
      reviewerName: reviewerName,
      reviewedAt: DateTime.now(),
      auditLog: [
        ...prev.auditLog,
        _newAudit(
          action: 'approved',
          actorUserId: reviewerId,
          actorName: reviewerName,
          revisedValue: 'Official ranking approved',
        ),
      ],
    );
    _tournaments[idx] = t.copyWith(reviewRecords: updatedRecords);

    // Delegate heat completion + auto-final qualification to existing logic
    return approveHeatAndProgress(
      tournamentId: tournamentId,
      eventId: eventId,
      roundId: roundId,
      heatId: heatId,
      result: approvedRes,
    );
  }

  /// Announces winners ONLY after results are approved by a Reviewer.
  Future<WinnerAnnouncement> announceWinners({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    required String actorUserId,
    required String actorName,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) throw StateError('Tournament not found: $tournamentId');
    var t = _tournaments[idx];
    final rec = t.reviewRecords[heatId];
    if (rec == null ||
        (rec.status != MeetRaceStatus.approved && rec.status != MeetRaceStatus.announced)) {
      throw StateError('Cannot announce winners before Reviewer approval.');
    }

    final res = t.heatResults[heatId];
    if (res == null) throw StateError('Official result missing for heat $heatId.');
    final ev = t.events.firstWhere((e) => e.id == eventId);
    final podium = res.rankings
        .where((r) => r.status == AthleteStatus.finished)
        .take(3)
        .toList();

    final announcement = WinnerAnnouncement(
      id: 'ann_$heatId',
      tournamentId: tournamentId,
      eventId: eventId,
      heatId: heatId,
      meetName: t.name,
      eventName: ev.discipline,
      categoryName: ev.categoryName,
      podium: podium,
      isFieldEvent: ev.isFieldEvent,
      fieldPodium: rec.fieldEntries.take(3).toList(),
      announcedBy: actorName,
      announcedAt: DateTime.now(),
    );

    t = _updateHeatInTournament(
      t,
      eventId,
      roundId,
      heatId,
      (h) => h.copyWith(status: 'COMPLETED', workflowStatus: MeetRaceStatus.announced.name),
    );
    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[heatId] = rec.copyWith(
      status: MeetRaceStatus.announced,
      auditLog: [
        ...rec.auditLog,
        _newAudit(
          action: 'announced',
          actorUserId: actorUserId,
          actorName: actorName,
          revisedValue: podium.map((p) => '${p.rank}. ${p.participantName}').join(', '),
        ),
      ],
    );
    final updatedAnnouncements = Map<String, WinnerAnnouncement>.from(t.announcements);
    updatedAnnouncements[heatId] = announcement;

    _tournaments[idx] = t.copyWith(
      reviewRecords: updatedRecords,
      announcements: updatedAnnouncements,
    );
    notifyListeners();
    await _persistState();
    return announcement;
  }

  /// Converts High Jump / Pole Vault height progression entries into an [OfficialResult]
  /// ranked by highest cleared height, fewer misses at best height, then fewer total misses.
  static OfficialResult buildVerticalEventOfficialResult({
    required String raceId,
    required String heatId,
    required List<VerticalEventEntry> entries,
  }) {
    final sorted = List<VerticalEventEntry>.from(entries)
      ..sort((a, b) {
        if (a.status != AthleteStatus.finished && b.status == AthleteStatus.finished) return 1;
        if (a.status == AthleteStatus.finished && b.status != AthleteStatus.finished) return -1;
        final bestCmp = b.highestClearedMeters.compareTo(a.highestClearedMeters);
        if (bestCmp != 0) return bestCmp;
        final atBestCmp = a.missesAtHighestCleared.compareTo(b.missesAtHighestCleared);
        if (atBestCmp != 0) return atBestCmp;
        return a.totalMisses.compareTo(b.totalMisses);
      });

    final rankings = <RankedAthlete>[];
    for (int i = 0; i < sorted.length; i++) {
      final e = sorted[i];
      final heightMillis = (e.highestClearedMeters * 1000).round();
      rankings.add(
        RankedAthlete(
          rank: i + 1,
          laneNumber: i + 1,
          bibNumber: e.bibNumber,
          participantName: e.participantName,
          teamName: e.teamName,
          elapsedMillis: heightMillis,
          formattedTime: '${e.highestClearedMeters.toStringAsFixed(2)}m',
          status: e.status,
          remark: e.remarks,
        ),
      );
    }

    return OfficialResult(
      id: 'res_vert_$heatId',
      raceId: raceId,
      heatId: heatId,
      version: 1,
      rankings: rankings,
      refereeUserId: 'field_judge',
      refereeSignature: 'PENDING_REVIEW',
      signedAt: DateTime.now(),
      isPublished: false,
    );
  }

  /// Acquires an exclusive editing lock for a race/heat to prevent concurrent edits by two officials.
  Future<void> acquireRaceLock({
    required String tournamentId,
    required String eventId,
    required String heatId,
    required String officialId,
    required String officialName,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    final t = _tournaments[idx];
    final prev = t.reviewRecords[heatId] ?? ResultReviewRecord(heatId: heatId, eventId: eventId);
    if (prev.lockedByOfficialId != null && prev.lockedByOfficialId != officialId) {
      throw StateError('Race is currently locked by ${prev.lockedByOfficialName ?? prev.lockedByOfficialId}.');
    }
    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[heatId] = prev.copyWith(
      lockedByOfficialId: officialId,
      lockedByOfficialName: officialName,
    );
    _tournaments[idx] = t.copyWith(reviewRecords: updatedRecords);
    notifyListeners();
    await _persistState();
  }

  /// Releases the concurrency editing lock on a race/heat.
  Future<void> releaseRaceLock({
    required String tournamentId,
    required String heatId,
    required String officialId,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    final t = _tournaments[idx];
    final prev = t.reviewRecords[heatId];
    if (prev == null) return;
    if (prev.lockedByOfficialId != null && prev.lockedByOfficialId != officialId) return;
    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[heatId] = prev.copyWith(clearOfficialLock: true);
    _tournaments[idx] = t.copyWith(reviewRecords: updatedRecords);
    notifyListeners();
    await _persistState();
  }

  /// Formally amends an approved result with a mandatory reason, stores an immutable
  /// [ResultRevision] snapshot of the previous result, records an immutable audit entry,
  /// recalculates round qualification, and logs any medal tally changes.
  Future<HeatProgressionResult> amendApprovedResultAndRecalculate({
    required String tournamentId,
    required String eventId,
    required String roundId,
    required String heatId,
    required OfficialResult amendedResult,
    required String reason,
    required String reviewerId,
    required String reviewerName,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) throw StateError('Tournament not found: $tournamentId');
    final t = _tournaments[idx];
    final prev = t.reviewRecords[heatId] ?? ResultReviewRecord(heatId: heatId, eventId: eventId);
    final oldRes = t.heatResults[heatId];
    final ev = t.events.where((e) => e.id == eventId).firstOrNull;
    final previousStandings = MedalTallyService.buildReport(t).teamStandings;
    final previousSummary = MedalTallyService.summarizeTopStandings(previousStandings);

    // Preserve immutable snapshot of the previous official result
    final updatedRevisions = List<ResultRevision>.from(t.resultRevisions);
    if (oldRes != null) {
      updatedRevisions.add(ResultRevision(
        id: 'rev_${heatId}_v${oldRes.version}_${DateTime.now().microsecondsSinceEpoch}',
        resultId: oldRes.id,
        heatId: heatId,
        eventId: eventId,
        version: oldRes.version,
        rankings: oldRes.rankings,
        reason: reason,
        amendedBy: reviewerId,
        amendedByName: reviewerName,
        amendedAt: DateTime.now(),
      ));
    }

    final updatedRecords = Map<String, ResultReviewRecord>.from(t.reviewRecords);
    updatedRecords[heatId] = prev.copyWith(
      status: MeetRaceStatus.approved,
      reviewerId: reviewerId,
      reviewerName: reviewerName,
      reviewedAt: DateTime.now(),
      reviewReason: reason,
      auditLog: [
        ...prev.auditLog,
        _newAudit(
          action: 'formalAmendment',
          actorUserId: reviewerId,
          actorName: reviewerName,
          reason: reason,
          originalValue: oldRes?.rankings.map((r) => '${r.bibNumber}:${r.formattedTime}').join(', '),
          revisedValue: amendedResult.rankings.map((r) => '${r.bibNumber}:${r.formattedTime}').join(', '),
        ),
      ],
    );

    _tournaments[idx] = t.copyWith(
      reviewRecords: updatedRecords,
      resultRevisions: updatedRevisions,
    );

    final newVersion = (oldRes?.version ?? 1) + 1;
    final outcome = await approveHeatAndProgress(
      tournamentId: tournamentId,
      eventId: eventId,
      roundId: roundId,
      heatId: heatId,
      result: amendedResult.copyWith(
        version: newVersion,
        isPublished: true,
        refereeUserId: reviewerId,
        refereeSignature: reviewerName,
        signedAt: DateTime.now(),
      ),
    );

    // Log medal tally delta history
    final afterIdx = _tournaments.indexWhere((item) => item.id == tournamentId);
    if (afterIdx >= 0) {
      final afterT = _tournaments[afterIdx];
      final updatedSummary = MedalTallyService.summarizeTopStandings(
        MedalTallyService.buildReport(afterT).teamStandings,
      );
      final updatedHistory = [
        ...afterT.medalTallyHistory,
        MedalTallyChangeEntry(
          id: 'tchange_${DateTime.now().microsecondsSinceEpoch}',
          timestamp: DateTime.now(),
          eventId: eventId,
          eventName: ev != null ? '${ev.categoryName} ${ev.discipline}' : eventId,
          reason: reason,
          resultVersion: newVersion,
          actorName: reviewerName,
          previousSummary: previousSummary,
          updatedSummary: updatedSummary,
        ),
      ];
      _tournaments[afterIdx] = afterT.copyWith(medalTallyHistory: updatedHistory);
      await _persistState();
      notifyListeners();
      return HeatProgressionResult(
        updatedTournament: _tournaments[afterIdx],
        roundCompleted: outcome.roundCompleted,
        nextRoundGenerated: outcome.nextRoundGenerated,
        generatedNextRound: outcome.generatedNextRound,
        nextHeatId: outcome.nextHeatId,
        nextRoundId: outcome.nextRoundId,
        qualifiers: outcome.qualifiers,
      );
    }
    return outcome;
  }

  // -------------------------------------------------------------
  // PARTICIPANT REGISTRY, EVENT REGISTRATION & HEAT MANAGEMENT
  // -------------------------------------------------------------

  /// Adds or updates a participant in the tournament's central registry.
  /// Throws [StateError] on duplicate Athlete ID or Bib number.
  Future<Participant> saveParticipant({
    required String tournamentId,
    required Participant participant,
    bool isEdit = false,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) throw StateError('Tournament $tournamentId not found.');
    final t = _tournaments[idx];

    final dup = AgeEligibilityService.checkDuplicateParticipant(
      candidate: participant,
      existing: t.participants,
      ignoreParticipantId: isEdit ? participant.id : null,
    );
    if (dup.isHardDuplicate) {
      throw StateError(dup.hardReason ?? 'Duplicate participant detected.');
    }

    final updated = List<Participant>.from(t.participants);
    final existingIdx = updated.indexWhere((p) => p.id == participant.id);
    if (existingIdx >= 0) {
      updated[existingIdx] = participant;
    } else {
      updated.add(participant);
    }

    // Ensure team exists in normalized team list
    final updatedTeams = List<TournamentTeam>.from(t.teams);
    if (participant.teamName.trim().isNotEmpty &&
        !updatedTeams.any((tm) => tm.name.toLowerCase() == participant.teamName.trim().toLowerCase())) {
      updatedTeams.add(TournamentTeam(
        id: 'team_${t.id}_${participant.teamName.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}',
        tournamentId: t.id,
        name: participant.teamName.trim(),
        colorHex: participant.teamColorHex ?? '#1E88E5',
      ));
    }

    _tournaments[idx] = t.copyWith(participants: updated, teams: updatedTeams);
    notifyListeners();
    await _persistState();
    return participant;
  }

  /// Assigns one or more central participants to an event via normalized [EventRegistration] records.
  /// Prevents duplicate registrations for the same participant+event pair.
  Future<({int addedCount, int skippedDuplicates, List<String> warnings})> assignParticipantsToEvent({
    required String tournamentId,
    required String eventId,
    required List<Participant> participants,
    NominationSource source = NominationSource.manual,
    String? registeredBy,
    bool allowIneligibleOverride = false,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) throw StateError('Tournament $tournamentId not found.');
    final t = _tournaments[idx];
    final ev = t.events.firstWhere((e) => e.id == eventId);

    final updatedRegs = List<EventRegistration>.from(t.eventRegistrations);
    final existingKeys = updatedRegs
        .map((r) => EventRegistration.compositeId(r.tournamentId, r.eventId, r.participantId))
        .toSet();

    int added = 0;
    int skipped = 0;
    final warnings = <String>[];

    for (final p in participants) {
      final key = EventRegistration.compositeId(t.id, ev.id, p.id);
      if (!existingKeys.add(key)) {
        skipped++;
        continue;
      }

      final elig = AgeEligibilityService.validateParticipantForEvent(
        participant: p,
        event: ev,
        ageReferenceDate: t.effectiveAgeReferenceDate,
        ageCategories: t.effectiveAgeCategories,
      );
      if (!elig.isEligible && !allowIneligibleOverride) {
        warnings.add('${p.name}: ${elig.errors.join(' ')}');
        continue;
      }
      warnings.addAll(elig.warnings.map((w) => '${p.name}: $w'));

      updatedRegs.add(EventRegistration(
        id: key,
        tournamentId: t.id,
        eventId: ev.id,
        participantId: p.id,
        athleteId: p.athleteId,
        participantName: p.name,
        bibNumber: p.bibNumber,
        teamName: p.teamName,
        gender: p.gender,
        seedMark: p.seedTimeSeconds,
        nominationSource: source,
        status: RegistrationStatus.active,
        registeredAt: DateTime.now(),
        eligibilityWarnings: [...elig.errors, ...elig.warnings],
        registeredBy: registeredBy,
      ));
      added++;
    }

    _tournaments[idx] = t.copyWith(eventRegistrations: updatedRegs);
    notifyListeners();
    await _persistState();
    return (addedCount: added, skippedDuplicates: skipped, warnings: warnings);
  }

  /// Removes an event registration without deleting the athlete from the central registry.
  Future<void> removeEventRegistration({
    required String tournamentId,
    required String registrationId,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) return;
    final t = _tournaments[idx];
    final updated = t.eventRegistrations.where((r) => r.id != registrationId).toList();
    _tournaments[idx] = t.copyWith(eventRegistrations: updated);
    notifyListeners();
    await _persistState();
  }

  /// Generates or regenerates balanced heats for an event using its [EventRegistration] entries.
  /// Refuses to overwrite heats if any heat in the first round is already locked.
  Future<List<Heat>> generateHeatsForEvent({
    required String tournamentId,
    required String eventId,
    SeedingMode? seedingModeOverride,
    int? maxPerHeatOverride,
    int? randomSeed,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) throw StateError('Tournament $tournamentId not found.');
    final t = _tournaments[idx];
    final evIdx = t.events.indexWhere((e) => e.id == eventId);
    if (evIdx < 0) throw StateError('Event $eventId not found.');
    final ev = t.events[evIdx];

    if (ev.rounds.isNotEmpty && ev.rounds.first.heats.any((h) => h.isLocked)) {
      throw StateError('Cannot regenerate heats while one or more heats are locked.');
    }

    final regs = t.eventRegistrations
        .where((r) => r.eventId == ev.id && r.status == RegistrationStatus.active)
        .toList();
    final participantById = {for (final p in t.participants) p.id: p};
    final athletes = regs.isNotEmpty
        ? regs
            .map((r) => participantById[r.participantId])
            .whereType<Participant>()
            .toList()
        : t.participants.where((p) => p.category == ev.categoryName).toList();

    final maxCap = maxPerHeatOverride ?? ev.maxAthletesPerHeat ?? t.trackConfig.maxAthletesPerHeat;
    final plan = HeatGenerator.planHeats(
      participantCount: athletes.length,
      laneCount: t.trackConfig.laneCount,
      maxAthletesPerHeat: maxCap,
      laneBased: ev.laneBased,
    );
    final roundId = '${ev.id}_r1_${plan.initialRoundType.name}';
    final heats = HeatGenerator.generateHeats(
      raceId: ev.id,
      participants: athletes,
      laneCount: t.trackConfig.laneCount,
      maxAthletesPerHeat: maxCap,
      laneBased: ev.laneBased,
      laneNumbers: t.trackConfig.laneNumbers,
      mode: seedingModeOverride ?? ev.seedingMode,
      randomSeed: randomSeed,
    )
        .map((h) => h.copyWith(
              id: '${ev.id}_${roundId}_heat_${h.heatNumber}',
              roundId: roundId,
              roundType: plan.initialRoundType,
              totalHeats: plan.heatsCount,
            ))
        .toList();

    final updatedEvents = List<TournamentEvent>.from(t.events);
    updatedEvents[evIdx] = ev.copyWith(
      eventStatus: heats.isEmpty ? EventStatus.openForRegistration : EventStatus.heatsGenerated,
      rounds: [
        TournamentRound(
          id: roundId,
          eventId: ev.id,
          roundType: plan.initialRoundType,
          roundNumber: 1,
          heats: heats,
          qualificationRule: ev.qualificationRule,
        ),
      ],
    );

    _tournaments[idx] = t.copyWith(events: updatedEvents);
    notifyListeners();
    await _persistState();
    return heats;
  }

  /// Appends an empty manual heat to an existing round.
  Future<Heat> addManualHeatToRound({
    required String tournamentId,
    required String eventId,
    required String roundId,
  }) async {
    final idx = _tournaments.indexWhere((t) => t.id == tournamentId);
    if (idx < 0) throw StateError('Tournament $tournamentId not found.');
    final t = _tournaments[idx];
    late Heat created;

    final updatedEvents = t.events.map((ev) {
      if (ev.id != eventId) return ev;
      final updatedRounds = ev.rounds.map((rd) {
        if (rd.id != roundId) return rd;
        final nextNum = rd.heats.length + 1;
        created = HeatGenerator.createEmptyHeat(
          raceId: ev.id,
          roundId: rd.id,
          roundType: rd.roundType,
          heatNumber: nextNum,
          totalHeats: nextNum,
        );
        final updatedHeats = [
          ...rd.heats.map((h) => h.copyWith(totalHeats: nextNum)),
          created,
        ];
        return rd.copyWith(heats: updatedHeats);
      }).toList();
      return ev.copyWith(rounds: updatedRounds);
    }).toList();

    _tournaments[idx] = t.copyWith(events: updatedEvents);
    notifyListeners();
    await _persistState();
    return created;
  }
}

class MeetProgressSummary {
  final int totalEvents;
  final int totalAthletes;
  final int totalTeams;
  final int totalEventRegistrations;
  final int eventsAwaitingHeatGeneration;
  final int eventsReadyForCompetition;
  final int totalRacesGenerated;
  final int heatsCompleted;
  final int finalsPending;
  final int awaitingReview;
  final int approvedResults;
  final int announcedWinners;

  const MeetProgressSummary({
    this.totalEvents = 0,
    this.totalAthletes = 0,
    this.totalTeams = 0,
    this.totalEventRegistrations = 0,
    this.eventsAwaitingHeatGeneration = 0,
    this.eventsReadyForCompetition = 0,
    this.totalRacesGenerated = 0,
    this.heatsCompleted = 0,
    this.finalsPending = 0,
    this.awaitingReview = 0,
    this.approvedResults = 0,
    this.announcedWinners = 0,
  });

  double get completionRatio =>
      totalRacesGenerated == 0 ? 0.0 : (heatsCompleted / totalRacesGenerated).clamp(0.0, 1.0);
}
