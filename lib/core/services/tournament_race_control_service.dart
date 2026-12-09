import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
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
  final Directory? storageDirectoryOverride;
  TournamentRaceControlController({this.storageDirectoryOverride});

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
      );

      if (outcome.isReady && outcome.allQualifiers.isNotEmpty) {
        qualifiers = outcome.allQualifiers;
        updatedRound = updatedRound.copyWith(qualifiers: qualifiers);
        updatedRounds[rdIdx] = updatedRound;

        final targetRoundType = rd.roundType == RoundType.quarterFinal
            ? RoundType.semiFinal
            : RoundType.finalRound;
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

    final updatedTournament = t.copyWith(
      events: updatedEvents,
      heatResults: updatedHeatResults,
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

  /// Returns medal tally across all completed Finals (or single-round events) in a tournament.
  List<MedalTallyEntry> medalTally(String tournamentId) {
    final t = _tournaments.firstWhere((item) => item.id == tournamentId);
    final map = <String, MedalTallyEntry>{};

    for (final ev in t.events) {
      if (ev.rounds.isEmpty) continue;
      // Use the final round if completed, or single round if completed
      final targetRound = ev.rounds.last;
      if (targetRound.roundType != RoundType.finalRound && ev.rounds.length > 1) continue;
      for (final h in targetRound.heats) {
        final res = t.heatResults[h.id];
        if (res == null || h.status != 'COMPLETED') continue;
        for (final r in res.rankings) {
          if (r.status != AthleteStatus.finished) continue;
          final prev = map[r.teamName] ?? MedalTallyEntry(teamName: r.teamName);
          final pts = t.scoringRules[r.rank] ?? 0;
          map[r.teamName] = MedalTallyEntry(
            teamName: r.teamName,
            gold: prev.gold + (r.rank == 1 ? 1 : 0),
            silver: prev.silver + (r.rank == 2 ? 1 : 0),
            bronze: prev.bronze + (r.rank == 3 ? 1 : 0),
            points: prev.points + pts,
          );
        }
      }
    }

    final list = map.values.toList()
      ..sort((a, b) {
        final g = b.gold.compareTo(a.gold);
        if (g != 0) return g;
        final s = b.silver.compareTo(a.silver);
        if (s != 0) return s;
        final br = b.bronze.compareTo(a.bronze);
        if (br != 0) return br;
        return b.points.compareTo(a.points);
      });
    return list;
  }
}
