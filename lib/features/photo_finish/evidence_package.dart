import 'dart:convert';
import 'package:crypto/crypto.dart';

enum AdjudicationOutcome {
  clearWinner,
  closeFinishResolved,
  deadHeatTie, // Absolute dead heat tie per WA Rule 167
  insufficientEvidence, // Camera occluded or failed
  cameraFailure,
  manualRefereeDecision,
}

enum SportFinishReferenceRule {
  athleticsTorsoPlane, // WA Rule 164.2 (Torso reaching vertical plane)
  cyclingFrontWheelLeadingEdge, // UCI front tire leading edge
  skatingBladeTip, // ISU tip of skate blade
  swimmingTouchPad, // FINA hand/body touchpad touch
}

class AthleteCrossingAnnotation {
  final int laneNumber;
  final String bibNumber;
  final String athleteName;
  final String teamName;
  final int crossingFrame;
  final int elapsedMillis;
  final int deltaFromLeaderMillis;
  final bool isTorsoAligned;
  final int recommendedRank;
  final String? note;

  const AthleteCrossingAnnotation({
    required this.laneNumber,
    required this.bibNumber,
    required this.athleteName,
    required this.teamName,
    required this.crossingFrame,
    required this.elapsedMillis,
    required this.deltaFromLeaderMillis,
    required this.isTorsoAligned,
    required this.recommendedRank,
    this.note,
  });

  Map<String, dynamic> toJson() => {
    'laneNumber': laneNumber,
    'bibNumber': bibNumber,
    'athleteName': athleteName,
    'teamName': teamName,
    'crossingFrame': crossingFrame,
    'elapsedMillis': elapsedMillis,
    'deltaFromLeaderMillis': deltaFromLeaderMillis,
    'isTorsoAligned': isTorsoAligned,
    'recommendedRank': recommendedRank,
    'note': note,
  };
}

class EvidencePackage {
  final String evidenceId;
  final String raceId;
  final String heatId;
  final String cameraId;
  final String originalVideoHash;
  final int selectedFrameNumber;
  final int videoTimestampMillis;
  final String formattedTimecode;
  final double finishLineReferenceX;
  final SportFinishReferenceRule finishRule;
  final List<AthleteCrossingAnnotation> annotatedCrossings;
  final AdjudicationOutcome adjudicationOutcome;
  final String judgeComments;
  final String judgeUserId;
  final DateTime sealedAt;
  final double? windSpeedMps;
  final String evidencePackageHash;

  const EvidencePackage({
    required this.evidenceId,
    required this.raceId,
    required this.heatId,
    required this.cameraId,
    required this.originalVideoHash,
    required this.selectedFrameNumber,
    required this.videoTimestampMillis,
    required this.formattedTimecode,
    required this.finishLineReferenceX,
    required this.finishRule,
    required this.annotatedCrossings,
    required this.adjudicationOutcome,
    required this.judgeComments,
    required this.judgeUserId,
    required this.sealedAt,
    this.windSpeedMps,
    required this.evidencePackageHash,
  });

  /// Creates a sealed Evidence Package with cryptographic SHA-256 seal
  factory EvidencePackage.createAndSeal({
    required String evidenceId,
    required String raceId,
    required String heatId,
    required String cameraId,
    required String originalVideoHash,
    required int selectedFrameNumber,
    required int videoTimestampMillis,
    required String formattedTimecode,
    required double finishLineReferenceX,
    SportFinishReferenceRule finishRule = SportFinishReferenceRule.athleticsTorsoPlane,
    required List<AthleteCrossingAnnotation> annotatedCrossings,
    required AdjudicationOutcome adjudicationOutcome,
    required String judgeComments,
    required String judgeUserId,
    required DateTime sealedAt,
    double? windSpeedMps,
  }) {
    final payload = {
      'evidenceId': evidenceId,
      'raceId': raceId,
      'heatId': heatId,
      'cameraId': cameraId,
      'originalVideoHash': originalVideoHash,
      'selectedFrameNumber': selectedFrameNumber,
      'videoTimestampMillis': videoTimestampMillis,
      'formattedTimecode': formattedTimecode,
      'finishLineReferenceX': finishLineReferenceX,
      'finishRule': finishRule.name,
      'crossings': annotatedCrossings.map((c) => c.toJson()).toList(),
      'outcome': adjudicationOutcome.name,
      'judgeComments': judgeComments,
      'judgeUserId': judgeUserId,
      'sealedAt': sealedAt.toIso8601String(),
      if (windSpeedMps != null) 'windSpeedMps': windSpeedMps,
    };

    final hash = sha256.convert(utf8.encode(jsonEncode(payload))).toString();

    return EvidencePackage(
      evidenceId: evidenceId,
      raceId: raceId,
      heatId: heatId,
      cameraId: cameraId,
      originalVideoHash: originalVideoHash,
      selectedFrameNumber: selectedFrameNumber,
      videoTimestampMillis: videoTimestampMillis,
      formattedTimecode: formattedTimecode,
      finishLineReferenceX: finishLineReferenceX,
      finishRule: finishRule,
      annotatedCrossings: annotatedCrossings,
      adjudicationOutcome: adjudicationOutcome,
      judgeComments: judgeComments,
      judgeUserId: judgeUserId,
      sealedAt: sealedAt,
      windSpeedMps: windSpeedMps,
      evidencePackageHash: hash,
    );
  }
}
