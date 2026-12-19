import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/core/models/tournament_models.dart';

class TeamMedalStanding {
  final int rank;
  final String teamName;
  final int gold;
  final int silver;
  final int bronze;
  final int points;

  const TeamMedalStanding({
    this.rank = 1,
    required this.teamName,
    this.gold = 0,
    this.silver = 0,
    this.bronze = 0,
    this.points = 0,
  });

  int get totalMedals => gold + silver + bronze;

  TeamMedalStanding copyWith({int? rank}) => TeamMedalStanding(
        rank: rank ?? this.rank,
        teamName: teamName,
        gold: gold,
        silver: silver,
        bronze: bronze,
        points: points,
      );
}

class AthleteMedalStanding {
  final int rank;
  final String participantId;
  final String participantName;
  final String bibNumber;
  final String teamName;
  final int gold;
  final int silver;
  final int bronze;
  final int points;

  const AthleteMedalStanding({
    this.rank = 1,
    required this.participantId,
    required this.participantName,
    required this.bibNumber,
    required this.teamName,
    this.gold = 0,
    this.silver = 0,
    this.bronze = 0,
    this.points = 0,
  });

  int get totalMedals => gold + silver + bronze;

  AthleteMedalStanding copyWith({int? rank}) => AthleteMedalStanding(
        rank: rank ?? this.rank,
        participantId: participantId,
        participantName: participantName,
        bibNumber: bibNumber,
        teamName: teamName,
        gold: gold,
        silver: silver,
        bronze: bronze,
        points: points,
      );
}

class EventPodiumSummary {
  final String eventId;
  final String eventName;
  final String categoryName;
  final String gender;
  final bool isFieldEvent;
  final List<MedalAward> medals;

  const EventPodiumSummary({
    required this.eventId,
    required this.eventName,
    required this.categoryName,
    required this.gender,
    required this.isFieldEvent,
    required this.medals,
  });
}

class TournamentMedalReport {
  final List<MedalAward> awards;
  final List<TeamMedalStanding> teamStandings;
  final List<AthleteMedalStanding> athleteStandings;
  final List<EventPodiumSummary> eventPodiums;
  final Map<String, List<TeamMedalStanding>> byGender;
  final Map<String, List<TeamMedalStanding>> byCategory;

  const TournamentMedalReport({
    this.awards = const [],
    this.teamStandings = const [],
    this.athleteStandings = const [],
    this.eventPodiums = const [],
    this.byGender = const {},
    this.byCategory = const {},
  });
}

/// Computes official tournament medal awards, team rankings, individual athlete
/// standings, event podiums, and gender/category breakdowns strictly from
/// approved/announced final results.
class MedalTallyService {
  const MedalTallyService._();

  static String _inferGender(TournamentEvent ev) {
    final g = ev.genderEligibility.trim();
    if (g.isNotEmpty && g.toLowerCase() != 'open') return g;
    final lower = ev.categoryName.toLowerCase();
    if (lower.contains('girl') || lower.contains('women') || lower.contains('female')) {
      return 'Female';
    }
    if (lower.contains('boy') || lower.contains('men') || lower.contains('male')) {
      return 'Male';
    }
    return 'Open';
  }

  /// True only if [heat] belongs to the official medal-deciding round (Final or single-round direct final).
  static bool isMedalEligibleRound(TournamentEvent event, TournamentRound round) {
    if (round.roundType == RoundType.finalRound) return true;
    // Never award medals from preliminary heats, quarterfinals, or semifinals when multiple rounds exist
    if (round.roundType == RoundType.preliminary ||
        round.roundType == RoundType.quarterFinal ||
        round.roundType == RoundType.semiFinal) {
      return event.rounds.length == 1 &&
          round.qualificationRule.type == QualificationType.directFinal;
    }
    return false;
  }

  /// Extracts normalized [MedalAward] records strictly from approved/announced final results.
  static List<MedalAward> computeAwards(Tournament tournament) {
    final participantByBib = <String, Participant>{
      for (final p in tournament.participants) p.bibNumber: p,
    };
    final awards = <MedalAward>[];
    final seenIds = <String>{};

    for (final ev in tournament.events) {
      if (ev.rounds.isEmpty) continue;
      for (final rd in ev.rounds) {
        if (!isMedalEligibleRound(ev, rd)) continue;
        for (final h in rd.heats) {
          final res = tournament.heatResults[h.id];
          if (res == null) continue;

          // Strict approval check: must be approved/announced OR explicitly published official result
          final rec = tournament.reviewRecords[h.id];
          final isApproved = rec != null
              ? (rec.status == MeetRaceStatus.approved || rec.status == MeetRaceStatus.announced)
              : res.isPublished;
          if (!isApproved) continue;

          final finishers = res.rankings
              .where((r) => r.status == AthleteStatus.finished && r.elapsedMillis > 0)
              .toList()
            ..sort((a, b) => a.rank.compareTo(b.rank));

          for (final r in finishers) {
            final medalType = MedalType.fromRank(r.rank);
            if (medalType == null) continue;
            final awardId = MedalAward.deterministicId(tournament.id, ev.id, h.id, r.bibNumber);
            if (!seenIds.add(awardId)) continue;

            final p = participantByBib[r.bibNumber];
            final pts = tournament.scoringRules[r.rank] ?? 0;
            final markDisplay = r.formattedTime.isNotEmpty
                ? r.formattedTime
                : (ev.isFieldEvent
                    ? '${(r.elapsedMillis / 1000.0).toStringAsFixed(2)}m'
                    : '${(r.elapsedMillis / 1000.0).toStringAsFixed(2)}s');

            awards.add(MedalAward(
              id: awardId,
              tournamentId: tournament.id,
              eventId: ev.id,
              eventName: ev.discipline,
              categoryName: ev.categoryName,
              gender: _inferGender(ev),
              ageCategory: ev.categoryName,
              heatId: h.id,
              resultVersion: res.version,
              participantId: p?.id ?? 'p_${r.bibNumber}',
              athleteId: p?.athleteId ?? '',
              participantName: r.participantName,
              bibNumber: r.bibNumber,
              teamName: r.teamName.isNotEmpty ? r.teamName : 'Individual',
              rank: r.rank,
              medalType: medalType,
              points: pts,
              markDisplay: markDisplay,
              awardedAt: res.signedAt,
            ));
          }
        }
      }
    }

    return awards;
  }

  /// Generates a complete tournament medal report including team, athlete, event,
  /// gender, and age-category breakdowns using the tournament's ranking & tie rules.
  static TournamentMedalReport buildReport(Tournament tournament) {
    final awards = computeAwards(tournament);
    final teamStandings = _aggregateTeams(
      tournament,
      awards,
      tournament.medalRankingMode,
      tournament.tieHandlingRule,
    );
    final athleteStandings = _aggregateAthletes(awards, tournament.medalRankingMode);

    // Event podiums
    final podiumMap = <String, List<MedalAward>>{};
    for (final a in awards) {
      podiumMap.putIfAbsent(a.eventId, () => []).add(a);
    }
    final eventPodiums = <EventPodiumSummary>[];
    for (final ev in tournament.events) {
      final evAwards = podiumMap[ev.id];
      if (evAwards == null || evAwards.isEmpty) continue;
      evAwards.sort((a, b) => a.rank.compareTo(b.rank));
      eventPodiums.add(EventPodiumSummary(
        eventId: ev.id,
        eventName: ev.discipline,
        categoryName: ev.categoryName,
        gender: _inferGender(ev),
        isFieldEvent: ev.isFieldEvent,
        medals: evAwards,
      ));
    }

    // By gender
    final genderGroups = <String, List<MedalAward>>{};
    for (final a in awards) {
      genderGroups.putIfAbsent(a.gender, () => []).add(a);
    }
    final byGender = genderGroups.map(
      (k, v) => MapEntry(
        k,
        _aggregateTeams(tournament, v, tournament.medalRankingMode, tournament.tieHandlingRule,
            includeNonMedalPoints: false),
      ),
    );

    // By category
    final catGroups = <String, List<MedalAward>>{};
    for (final a in awards) {
      catGroups.putIfAbsent(a.ageCategory, () => []).add(a);
    }
    final byCategory = catGroups.map(
      (k, v) => MapEntry(
        k,
        _aggregateTeams(tournament, v, tournament.medalRankingMode, tournament.tieHandlingRule,
            includeNonMedalPoints: false),
      ),
    );

    return TournamentMedalReport(
      awards: awards,
      teamStandings: teamStandings,
      athleteStandings: athleteStandings,
      eventPodiums: eventPodiums,
      byGender: byGender,
      byCategory: byCategory,
    );
  }

  static List<TeamMedalStanding> _aggregateTeams(
    Tournament tournament,
    List<MedalAward> awards,
    MedalRankingMode mode,
    TieHandlingRule tieRule, {
    bool includeNonMedalPoints = true,
  }) {
    final map = <String, TeamMedalStanding>{};

    for (final a in awards) {
      final prev = map[a.teamName] ?? TeamMedalStanding(teamName: a.teamName);
      map[a.teamName] = TeamMedalStanding(
        teamName: a.teamName,
        gold: prev.gold + (a.medalType == MedalType.gold ? 1 : 0),
        silver: prev.silver + (a.medalType == MedalType.silver ? 1 : 0),
        bronze: prev.bronze + (a.medalType == MedalType.bronze ? 1 : 0),
        points: prev.points + a.points,
      );
    }

    // Add 4th/5th+ place points from approved final results
    if (includeNonMedalPoints) {
      for (final ev in tournament.events) {
        for (final rd in ev.rounds) {
          if (!isMedalEligibleRound(ev, rd)) continue;
          for (final h in rd.heats) {
            final res = tournament.heatResults[h.id];
            if (res == null) continue;
            final rec = tournament.reviewRecords[h.id];
            final isApproved = rec != null
                ? (rec.status == MeetRaceStatus.approved || rec.status == MeetRaceStatus.announced)
                : res.isPublished;
            if (!isApproved) continue;

            for (final r in res.rankings) {
              if (r.status != AthleteStatus.finished || r.rank <= 3) continue;
              final pts = tournament.scoringRules[r.rank] ?? 0;
              if (pts <= 0) continue;
              final team = r.teamName.isNotEmpty ? r.teamName : 'Individual';
              final prev = map[team] ?? TeamMedalStanding(teamName: team);
              map[team] = TeamMedalStanding(
                teamName: team,
                gold: prev.gold,
                silver: prev.silver,
                bronze: prev.bronze,
                points: prev.points + pts,
              );
            }
          }
        }
      }
    }

    int compareTeams(TeamMedalStanding a, TeamMedalStanding b) {
      switch (mode) {
        case MedalRankingMode.totalMedalsThenGold:
          final t = b.totalMedals.compareTo(a.totalMedals);
          if (t != 0) return t;
          final g = b.gold.compareTo(a.gold);
          if (g != 0) return g;
          final s = b.silver.compareTo(a.silver);
          if (s != 0) return s;
          return b.points.compareTo(a.points);
        case MedalRankingMode.teamPointsFirst:
          final p = b.points.compareTo(a.points);
          if (p != 0) return p;
          final g = b.gold.compareTo(a.gold);
          if (g != 0) return g;
          return b.silver.compareTo(a.silver);
        case MedalRankingMode.goldThenSilverThenBronze:
          final g = b.gold.compareTo(a.gold);
          if (g != 0) return g;
          final s = b.silver.compareTo(a.silver);
          if (s != 0) return s;
          final br = b.bronze.compareTo(a.bronze);
          if (br != 0) return br;
          return b.points.compareTo(a.points);
      }
    }

    final sorted = map.values.toList()..sort(compareTeams);
    final ranked = <TeamMedalStanding>[];
    for (int i = 0; i < sorted.length; i++) {
      int rank;
      if (i > 0 && compareTeams(sorted[i - 1], sorted[i]) == 0) {
        rank = ranked[i - 1].rank;
      } else if (tieRule == TieHandlingRule.denseRank && i > 0) {
        rank = ranked[i - 1].rank + 1;
      } else {
        rank = i + 1;
      }
      ranked.add(sorted[i].copyWith(rank: rank));
    }
    return ranked;
  }

  static List<AthleteMedalStanding> _aggregateAthletes(
    List<MedalAward> awards,
    MedalRankingMode mode,
  ) {
    final map = <String, AthleteMedalStanding>{};
    for (final a in awards) {
      final key = a.participantId.isNotEmpty ? a.participantId : a.bibNumber;
      final prev = map[key] ??
          AthleteMedalStanding(
            participantId: a.participantId,
            participantName: a.participantName,
            bibNumber: a.bibNumber,
            teamName: a.teamName,
          );
      map[key] = AthleteMedalStanding(
        participantId: prev.participantId,
        participantName: prev.participantName,
        bibNumber: prev.bibNumber,
        teamName: prev.teamName,
        gold: prev.gold + (a.medalType == MedalType.gold ? 1 : 0),
        silver: prev.silver + (a.medalType == MedalType.silver ? 1 : 0),
        bronze: prev.bronze + (a.medalType == MedalType.bronze ? 1 : 0),
        points: prev.points + a.points,
      );
    }

    final sorted = map.values.toList()
      ..sort((a, b) {
        if (mode == MedalRankingMode.totalMedalsThenGold) {
          final t = b.totalMedals.compareTo(a.totalMedals);
          if (t != 0) return t;
        } else if (mode == MedalRankingMode.teamPointsFirst) {
          final p = b.points.compareTo(a.points);
          if (p != 0) return p;
        }
        final g = b.gold.compareTo(a.gold);
        if (g != 0) return g;
        final s = b.silver.compareTo(a.silver);
        if (s != 0) return s;
        final br = b.bronze.compareTo(a.bronze);
        if (br != 0) return br;
        return b.points.compareTo(a.points);
      });

    return [
      for (int i = 0; i < sorted.length; i++) sorted[i].copyWith(rank: i + 1),
    ];
  }

  /// Summarizes top 3 standings as a compact string for tally change history logs.
  static String summarizeTopStandings(List<TeamMedalStanding> standings) {
    if (standings.isEmpty) return 'No medals awarded';
    return standings
        .take(3)
        .map((s) => '${s.rank}. ${s.teamName} (${s.gold}G/${s.silver}S/${s.bronze}B, ${s.points}p)')
        .join(' | ');
  }
}
