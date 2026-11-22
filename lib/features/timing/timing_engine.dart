import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:truelap/core/constants/app_constants.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/sync/clock_synchronizer.dart';

class TimingEngineResult {
  final List<RankedAthlete> rankings;
  final bool hasCloseFinishReviewRequired;
  final List<int> lanesRequiringReview;

  const TimingEngineResult({
    required this.rankings,
    required this.hasCloseFinishReviewRequired,
    required this.lanesRequiringReview,
  });
}

class TimingEngine {
  /// Formats elapsed milliseconds into athletic track standard time format (MM:SS.mmm or SS.mmm)
  static String formatElapsed(int millis) {
    if (millis < 0) return '00:00.000';
    final minutes = millis ~/ 60000;
    final remainingMillis = millis % 60000;
    final seconds = remainingMillis ~/ 1000;
    final ms = remainingMillis % 1000;

    final msStr = ms.toString().padLeft(3, '0');
    final secStr = seconds.toString().padLeft(2, '0');

    if (minutes > 0) {
      final minStr = minutes.toString().padLeft(2, '0');
      return '$minStr:$secStr.$msStr';
    } else {
      return '$secStr.$msStr';
    }
  }

  /// Calculates rankings, applies points, and flags close finishes requiring photo-finish evidence review
  static TimingEngineResult calculateRankings({
    required List<Lane> lanes,
    required List<TimingObservation> observations,
    Map<int, int> scoringRules = AppConstants.defaultRankPoints,
  }) {
    // 1. Map observations by lane
    final Map<int, List<TimingObservation>> obsByLane = {};
    for (final obs in observations) {
      obsByLane.putIfAbsent(obs.laneNumber, () => []).add(obs);
    }

    final List<Map<String, dynamic>> finishCandidates = [];
    final List<Lane> unplacedLanes = [];

    for (final lane in lanes) {
      if (lane.status == AthleteStatus.dns ||
          lane.status == AthleteStatus.dnf ||
          lane.status == AthleteStatus.dsq) {
        unplacedLanes.add(lane);
        continue;
      }

      final laneObs = obsByLane[lane.laneNumber];
      if (laneObs == null || laneObs.isEmpty) {
        // Fallback to lane.finishTimeMillis if present
        if (lane.finishTimeMillis != null) {
          finishCandidates.add({
            'lane': lane,
            'elapsedMillis': lane.finishTimeMillis!,
            'uncertaintyMillis': 2.0,
          });
        } else {
          unplacedLanes.add(lane);
        }
      } else {
        // Compute weighted average or use highest confidence observation (photo finish > IR > manual)
        // Sort: Photo finish frame preferred over IR sensor over manual tap
        laneObs.sort((a, b) => b.source.index.compareTo(a.source.index));
        final primaryObs = laneObs.first;

        finishCandidates.add({
          'lane': lane,
          'elapsedMillis': primaryObs.elapsedMillis,
          'uncertaintyMillis': primaryObs.uncertaintyMillis,
        });
      }
    }

    // Sort finish candidates by elapsed time ascending
    finishCandidates.sort((a, b) =>
        (a['elapsedMillis'] as int).compareTo(b['elapsedMillis'] as int));

    // 2. Check for close finishes between consecutive candidates
    final Set<int> closeFinishLanes = {};
    for (int i = 0; i < finishCandidates.length - 1; i++) {
      final a = finishCandidates[i];
      final b = finishCandidates[i + 1];

      final isClose = ClockSynchronizer.hasCloseFinishOverlap(
        timeMillisA: a['elapsedMillis'] as int,
        uncertaintyA: a['uncertaintyMillis'] as double,
        timeMillisB: b['elapsedMillis'] as int,
        uncertaintyB: b['uncertaintyMillis'] as double,
        safetyMultiplier: 1.5,
      );

      if (isClose) {
        closeFinishLanes.add((a['lane'] as Lane).laneNumber);
        closeFinishLanes.add((b['lane'] as Lane).laneNumber);
      }
    }

    // 3. Assign ranks and championship points
    final List<RankedAthlete> rankedAthletes = [];
    int currentRank = 1;

    for (int i = 0; i < finishCandidates.length; i++) {
      final candidate = finishCandidates[i];
      final lane = candidate['lane'] as Lane;
      final elapsed = candidate['elapsedMillis'] as int;
      final points = scoringRules[currentRank] ?? 0;

      rankedAthletes.add(RankedAthlete(
        rank: currentRank,
        laneNumber: lane.laneNumber,
        bibNumber: lane.bibNumber,
        participantName: lane.participantName,
        teamName: lane.teamName,
        elapsedMillis: elapsed,
        formattedTime: formatElapsed(elapsed),
        status: AthleteStatus.finished,
        points: points,
      ));

      currentRank++;
    }

    // Append non-finishers (DNS, DNF, DSQ) at bottom
    for (final unplaced in unplacedLanes) {
      rankedAthletes.add(RankedAthlete(
        rank: 0,
        laneNumber: unplaced.laneNumber,
        bibNumber: unplaced.bibNumber,
        participantName: unplaced.participantName,
        teamName: unplaced.teamName,
        elapsedMillis: 0,
        formattedTime: unplaced.status.name.toUpperCase(),
        status: unplaced.status,
        points: 0,
      ));
    }

    return TimingEngineResult(
      rankings: rankedAthletes,
      hasCloseFinishReviewRequired: closeFinishLanes.isNotEmpty,
      lanesRequiringReview: closeFinishLanes.toList()..sort(),
    );
  }

  /// Generates a tamper-evident cryptographic signature for the referee sign-off
  static String generateRefereeSignature({
    required String raceId,
    required String heatId,
    required String refereeUserId,
    required String refereePin,
    required List<RankedAthlete> rankings,
    required DateTime signedAt,
  }) {
    final payload = {
      'raceId': raceId,
      'heatId': heatId,
      'refereeUserId': refereeUserId,
      'refereePinHash': sha256.convert(utf8.encode(refereePin)).toString(),
      'signedAt': signedAt.toIso8601String(),
      'rankingsHash': sha256.convert(utf8.encode(
        rankings.map((r) => '${r.rank}:${r.bibNumber}:${r.elapsedMillis}').join('|'),
      )).toString(),
    };

    return sha256.convert(utf8.encode(jsonEncode(payload))).toString();
  }
}
