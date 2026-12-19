import 'package:truelap/core/models/domain_models.dart';

/// Complete 8-stage competition workflow status for a race/heat.
enum MeetRaceStatus {
  draft('Draft'),
  ready('Ready'),
  called('Called'),
  inProgress('In Progress'),
  completed('Completed'),
  awaitingReview('Awaiting Review'),
  correctionRequested('Correction Requested'),
  approved('Approved'),
  announced('Announced');

  final String label;
  const MeetRaceStatus(this.label);

  static MeetRaceStatus fromString(String? raw) {
    if (raw == null || raw.isEmpty) return MeetRaceStatus.ready;
    return MeetRaceStatus.values.where((s) => s.name == raw).firstOrNull ?? MeetRaceStatus.ready;
  }
}

/// Venue and track geometry configuration for an Athletics Meet.
class MeetTrackConfig {
  final String trackType; // '400m' | '200m' | 'custom'
  final int trackLengthMeters;
  final int laneCount;
  final List<int> laneNumbers;
  final double laneWidthMeters;
  final int maxAthletesPerHeat;
  final bool staggeredStartSupported;
  final List<String> fieldAreas;

  const MeetTrackConfig({
    this.trackType = '400m',
    this.trackLengthMeters = 400,
    this.laneCount = 8,
    this.laneNumbers = const [1, 2, 3, 4, 5, 6, 7, 8],
    this.laneWidthMeters = 1.22,
    this.maxAthletesPerHeat = 8,
    this.staggeredStartSupported = true,
    this.fieldAreas = const ['Long Jump Pit A', 'High Jump Mat', 'Throwing Circle'],
  });

  MeetTrackConfig copyWith({
    String? trackType,
    int? trackLengthMeters,
    int? laneCount,
    List<int>? laneNumbers,
    double? laneWidthMeters,
    int? maxAthletesPerHeat,
    bool? staggeredStartSupported,
    List<String>? fieldAreas,
  }) =>
      MeetTrackConfig(
        trackType: trackType ?? this.trackType,
        trackLengthMeters: trackLengthMeters ?? this.trackLengthMeters,
        laneCount: laneCount ?? this.laneCount,
        laneNumbers: laneNumbers ?? this.laneNumbers,
        laneWidthMeters: laneWidthMeters ?? this.laneWidthMeters,
        maxAthletesPerHeat: maxAthletesPerHeat ?? this.maxAthletesPerHeat,
        staggeredStartSupported: staggeredStartSupported ?? this.staggeredStartSupported,
        fieldAreas: fieldAreas ?? this.fieldAreas,
      );

  Map<String, dynamic> toJson() => {
        'trackType': trackType,
        'trackLengthMeters': trackLengthMeters,
        'laneCount': laneCount,
        'laneNumbers': laneNumbers,
        'laneWidthMeters': laneWidthMeters,
        'maxAthletesPerHeat': maxAthletesPerHeat,
        'staggeredStartSupported': staggeredStartSupported,
        'fieldAreas': fieldAreas,
      };

  factory MeetTrackConfig.fromJson(Map<String, dynamic> json) => MeetTrackConfig(
        trackType: json['trackType'] as String? ?? '400m',
        trackLengthMeters: (json['trackLengthMeters'] as num?)?.toInt() ?? 400,
        laneCount: (json['laneCount'] as num?)?.toInt() ?? 8,
        laneNumbers: (json['laneNumbers'] as List<dynamic>?)
                ?.map((e) => (e as num).toInt())
                .toList() ??
            List.generate((json['laneCount'] as num?)?.toInt() ?? 8, (i) => i + 1),
        laneWidthMeters: (json['laneWidthMeters'] as num?)?.toDouble() ?? 1.22,
        maxAthletesPerHeat: (json['maxAthletesPerHeat'] as num?)?.toInt() ?? 8,
        staggeredStartSupported: json['staggeredStartSupported'] as bool? ?? true,
        fieldAreas: (json['fieldAreas'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
            const ['Long Jump Pit A', 'High Jump Mat', 'Throwing Circle'],
      );
}

/// Represents a single attempt in a Field Event (Long Jump, Shot Put, High Jump, etc.).
class FieldAttempt {
  final int attemptNumber;
  final double? markMeters; // Distance or height in meters
  final bool isFoul;
  final bool isPass;

  const FieldAttempt({
    required this.attemptNumber,
    this.markMeters,
    this.isFoul = false,
    this.isPass = false,
  });

  String get displayLabel {
    if (isFoul) return 'X (Foul)';
    if (isPass) return '- (Pass)';
    if (markMeters == null) return '--';
    return '${markMeters!.toStringAsFixed(2)}m';
  }

  Map<String, dynamic> toJson() => {
        'attemptNumber': attemptNumber,
        if (markMeters != null) 'markMeters': markMeters,
        'isFoul': isFoul,
        'isPass': isPass,
      };

  factory FieldAttempt.fromJson(Map<String, dynamic> json) => FieldAttempt(
        attemptNumber: (json['attemptNumber'] as num?)?.toInt() ?? 1,
        markMeters: (json['markMeters'] as num?)?.toDouble(),
        isFoul: json['isFoul'] as bool? ?? false,
        isPass: json['isPass'] as bool? ?? false,
      );
}

/// Aggregated field event result for one athlete across attempts.
class FieldResultEntry {
  final String participantId;
  final String participantName;
  final String bibNumber;
  final String teamName;
  final List<FieldAttempt> attempts;
  final AthleteStatus status;
  final String? remarks;

  const FieldResultEntry({
    required this.participantId,
    required this.participantName,
    required this.bibNumber,
    required this.teamName,
    this.attempts = const [],
    this.status = AthleteStatus.finished,
    this.remarks,
  });

  double get bestMarkMeters {
    double best = 0.0;
    for (final a in attempts) {
      if (!a.isFoul && !a.isPass && a.markMeters != null && a.markMeters! > best) {
        best = a.markMeters!;
      }
    }
    return best;
  }

  /// Second-best mark for World Athletics tie-breaking.
  double get secondBestMarkMeters {
    final valid = attempts
        .where((a) => !a.isFoul && !a.isPass && a.markMeters != null)
        .map((a) => a.markMeters!)
        .toList()
      ..sort((a, b) => b.compareTo(a));
    return valid.length > 1 ? valid[1] : 0.0;
  }

  Map<String, dynamic> toJson() => {
        'participantId': participantId,
        'participantName': participantName,
        'bibNumber': bibNumber,
        'teamName': teamName,
        'attempts': attempts.map((a) => a.toJson()).toList(),
        'status': status.name,
        if (remarks != null) 'remarks': remarks,
      };

  factory FieldResultEntry.fromJson(Map<String, dynamic> json) => FieldResultEntry(
        participantId: json['participantId'] as String? ?? '',
        participantName: json['participantName'] as String? ?? '',
        bibNumber: json['bibNumber'] as String? ?? '',
        teamName: json['teamName'] as String? ?? '',
        attempts: (json['attempts'] as List<dynamic>?)
                ?.map((a) => FieldAttempt.fromJson(a as Map<String, dynamic>))
                .toList() ??
            const [],
        status: AthleteStatus.values.where((s) => s.name == json['status']).firstOrNull ??
            AthleteStatus.finished,
        remarks: json['remarks'] as String?,
      );
}

/// Height progression attempt record for High Jump and Pole Vault.
class VerticalBarAttempt {
  final double heightMeters;
  final List<String> outcomes; // 'O' = cleared, 'X' = miss, '-' = pass

  const VerticalBarAttempt({
    required this.heightMeters,
    this.outcomes = const [],
  });

  bool get isCleared => outcomes.contains('O');
  int get missCount => outcomes.where((o) => o == 'X').length;

  Map<String, dynamic> toJson() => {
        'heightMeters': heightMeters,
        'outcomes': outcomes,
      };

  factory VerticalBarAttempt.fromJson(Map<String, dynamic> json) => VerticalBarAttempt(
        heightMeters: (json['heightMeters'] as num?)?.toDouble() ?? 0.0,
        outcomes: (json['outcomes'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      );
}

/// Aggregated High Jump / Pole Vault progression entry with World Athletics tie-break metrics.
class VerticalEventEntry {
  final String participantId;
  final String participantName;
  final String bibNumber;
  final String teamName;
  final List<VerticalBarAttempt> heights;
  final AthleteStatus status;
  final String? remarks;

  const VerticalEventEntry({
    required this.participantId,
    required this.participantName,
    required this.bibNumber,
    required this.teamName,
    this.heights = const [],
    this.status = AthleteStatus.finished,
    this.remarks,
  });

  double get highestClearedMeters {
    double best = 0.0;
    for (final h in heights) {
      if (h.isCleared && h.heightMeters > best) {
        best = h.heightMeters;
      }
    }
    return best;
  }

  int get missesAtHighestCleared {
    final best = highestClearedMeters;
    if (best <= 0) return 999;
    final match = heights.where((h) => h.heightMeters == best).firstOrNull;
    return match?.missCount ?? 0;
  }

  int get totalMisses => heights.fold<int>(0, (sum, h) => sum + h.missCount);

  /// Eliminated after 3 consecutive 'X' misses across consecutive/current heights.
  bool get isEliminated {
    int consecutiveMisses = 0;
    for (final h in heights) {
      for (final o in h.outcomes) {
        if (o == 'X') {
          consecutiveMisses++;
          if (consecutiveMisses >= 3) return true;
        } else if (o == 'O') {
          consecutiveMisses = 0;
        }
      }
    }
    return false;
  }

  Map<String, dynamic> toJson() => {
        'participantId': participantId,
        'participantName': participantName,
        'bibNumber': bibNumber,
        'teamName': teamName,
        'heights': heights.map((h) => h.toJson()).toList(),
        'status': status.name,
        if (remarks != null) 'remarks': remarks,
      };

  factory VerticalEventEntry.fromJson(Map<String, dynamic> json) => VerticalEventEntry(
        participantId: json['participantId'] as String? ?? '',
        participantName: json['participantName'] as String? ?? '',
        bibNumber: json['bibNumber'] as String? ?? '',
        teamName: json['teamName'] as String? ?? '',
        heights: (json['heights'] as List<dynamic>?)
                ?.map((h) => VerticalBarAttempt.fromJson(h as Map<String, dynamic>))
                .toList() ??
            const [],
        status: AthleteStatus.values.where((s) => s.name == json['status']).firstOrNull ??
            AthleteStatus.finished,
        remarks: json['remarks'] as String?,
      );
}

/// Ordered Race Queue status for trackside programme management.
enum RaceQueueStatus {
  scheduled('Scheduled'),
  ready('Ready'),
  called('Called'),
  inProgress('In Progress'),
  delayed('Delayed'),
  postponed('Postponed'),
  cancelled('Cancelled'),
  completed('Completed');

  final String label;
  const RaceQueueStatus(this.label);
}

/// Pre-start validation report for a race/heat.
class RaceReadinessCheck {
  final String label;
  final bool passed;
  final String detail;

  const RaceReadinessCheck({
    required this.label,
    required this.passed,
    required this.detail,
  });
}

class RaceReadinessReport {
  final List<RaceReadinessCheck> checks;

  const RaceReadinessReport({required this.checks});

  bool get isReady => checks.every((c) => c.passed);
  List<RaceReadinessCheck> get failingChecks => checks.where((c) => !c.passed).toList();
}

/// Athlete schedule overlap / insufficient rest interval warning.
class ScheduleConflictWarning {
  final String participantId;
  final String participantName;
  final String firstEventLabel;
  final String secondEventLabel;
  final int gapMinutes;
  final int requiredMinutes;
  final String? overrideReason;

  const ScheduleConflictWarning({
    required this.participantId,
    required this.participantName,
    required this.firstEventLabel,
    required this.secondEventLabel,
    required this.gapMinutes,
    required this.requiredMinutes,
    this.overrideReason,
  });
}

/// Immutable audit log entry for timing edits, lane changes, review decisions, and announcements.
class ResultAuditEntry {
  final String id;
  final DateTime timestamp;
  final String actorUserId;
  final String actorName;
  final String action; // 'submitted' | 'correctionRequested' | 'resubmitted' | 'approved' | 'rejected' | 'dqApplied' | 'announced' | 'laneChanged' | 'timeEdited'
  final String? reason;
  final String? originalValue;
  final String? revisedValue;

  const ResultAuditEntry({
    required this.id,
    required this.timestamp,
    required this.actorUserId,
    required this.actorName,
    required this.action,
    this.reason,
    this.originalValue,
    this.revisedValue,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'actorUserId': actorUserId,
        'actorName': actorName,
        'action': action,
        if (reason != null) 'reason': reason,
        if (originalValue != null) 'originalValue': originalValue,
        if (revisedValue != null) 'revisedValue': revisedValue,
      };

  factory ResultAuditEntry.fromJson(Map<String, dynamic> json) => ResultAuditEntry(
        id: json['id'] as String? ?? '',
        timestamp: json['timestamp'] != null
            ? DateTime.tryParse(json['timestamp'] as String) ?? DateTime.now()
            : DateTime.now(),
        actorUserId: json['actorUserId'] as String? ?? '',
        actorName: json['actorName'] as String? ?? '',
        action: json['action'] as String? ?? '',
        reason: json['reason'] as String?,
        originalValue: json['originalValue'] as String?,
        revisedValue: json['revisedValue'] as String?,
      );
}

/// Review and approval state for a heat or final result.
class ResultReviewRecord {
  final String heatId;
  final String eventId;
  final MeetRaceStatus status;
  final String? submittedBy;
  final DateTime? submittedAt;
  final String? reviewerId;
  final String? reviewerName;
  final DateTime? reviewedAt;
  final String? reviewReason;
  final List<ResultAuditEntry> auditLog;
  final List<FieldResultEntry> fieldEntries;
  final List<VerticalEventEntry> verticalEntries;
  final Map<String, int> originalCapturedMillis; // bibNumber -> original captured ms (never overwritten)
  final String? lockedByOfficialId;
  final String? lockedByOfficialName;

  const ResultReviewRecord({
    required this.heatId,
    required this.eventId,
    this.status = MeetRaceStatus.ready,
    this.submittedBy,
    this.submittedAt,
    this.reviewerId,
    this.reviewerName,
    this.reviewedAt,
    this.reviewReason,
    this.auditLog = const [],
    this.fieldEntries = const [],
    this.verticalEntries = const [],
    this.originalCapturedMillis = const {},
    this.lockedByOfficialId,
    this.lockedByOfficialName,
  });

  ResultReviewRecord copyWith({
    MeetRaceStatus? status,
    String? submittedBy,
    DateTime? submittedAt,
    String? reviewerId,
    String? reviewerName,
    DateTime? reviewedAt,
    String? reviewReason,
    List<ResultAuditEntry>? auditLog,
    List<FieldResultEntry>? fieldEntries,
    List<VerticalEventEntry>? verticalEntries,
    Map<String, int>? originalCapturedMillis,
    String? lockedByOfficialId,
    String? lockedByOfficialName,
    bool clearOfficialLock = false,
  }) =>
      ResultReviewRecord(
        heatId: heatId,
        eventId: eventId,
        status: status ?? this.status,
        submittedBy: submittedBy ?? this.submittedBy,
        submittedAt: submittedAt ?? this.submittedAt,
        reviewerId: reviewerId ?? this.reviewerId,
        reviewerName: reviewerName ?? this.reviewerName,
        reviewedAt: reviewedAt ?? this.reviewedAt,
        reviewReason: reviewReason ?? this.reviewReason,
        auditLog: auditLog ?? this.auditLog,
        fieldEntries: fieldEntries ?? this.fieldEntries,
        verticalEntries: verticalEntries ?? this.verticalEntries,
        originalCapturedMillis: originalCapturedMillis ?? this.originalCapturedMillis,
        lockedByOfficialId: clearOfficialLock ? null : (lockedByOfficialId ?? this.lockedByOfficialId),
        lockedByOfficialName: clearOfficialLock ? null : (lockedByOfficialName ?? this.lockedByOfficialName),
      );

  Map<String, dynamic> toJson() => {
        'heatId': heatId,
        'eventId': eventId,
        'status': status.name,
        if (submittedBy != null) 'submittedBy': submittedBy,
        if (submittedAt != null) 'submittedAt': submittedAt!.toIso8601String(),
        if (reviewerId != null) 'reviewerId': reviewerId,
        if (reviewerName != null) 'reviewerName': reviewerName,
        if (reviewedAt != null) 'reviewedAt': reviewedAt!.toIso8601String(),
        if (reviewReason != null) 'reviewReason': reviewReason,
        'auditLog': auditLog.map((e) => e.toJson()).toList(),
        'fieldEntries': fieldEntries.map((e) => e.toJson()).toList(),
        'verticalEntries': verticalEntries.map((e) => e.toJson()).toList(),
        'originalCapturedMillis': originalCapturedMillis,
        if (lockedByOfficialId != null) 'lockedByOfficialId': lockedByOfficialId,
        if (lockedByOfficialName != null) 'lockedByOfficialName': lockedByOfficialName,
      };

  factory ResultReviewRecord.fromJson(Map<String, dynamic> json) => ResultReviewRecord(
        heatId: json['heatId'] as String? ?? '',
        eventId: json['eventId'] as String? ?? '',
        status: MeetRaceStatus.fromString(json['status'] as String?),
        submittedBy: json['submittedBy'] as String?,
        submittedAt: json['submittedAt'] != null
            ? DateTime.tryParse(json['submittedAt'] as String)
            : null,
        reviewerId: json['reviewerId'] as String?,
        reviewerName: json['reviewerName'] as String?,
        reviewedAt: json['reviewedAt'] != null
            ? DateTime.tryParse(json['reviewedAt'] as String)
            : null,
        reviewReason: json['reviewReason'] as String?,
        auditLog: (json['auditLog'] as List<dynamic>?)
                ?.map((e) => ResultAuditEntry.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        fieldEntries: (json['fieldEntries'] as List<dynamic>?)
                ?.map((e) => FieldResultEntry.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        verticalEntries: (json['verticalEntries'] as List<dynamic>?)
                ?.map((e) => VerticalEventEntry.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        originalCapturedMillis: (json['originalCapturedMillis'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(k, (v as num).toInt()),
            ) ??
            const {},
        lockedByOfficialId: json['lockedByOfficialId'] as String?,
        lockedByOfficialName: json['lockedByOfficialName'] as String?,
      );
}

/// Official Winner Announcement generated only after Reviewer approval.
class WinnerAnnouncement {
  final String id;
  final String tournamentId;
  final String eventId;
  final String heatId;
  final String meetName;
  final String eventName;
  final String categoryName;
  final List<RankedAthlete> podium;
  final bool isFieldEvent;
  final List<FieldResultEntry> fieldPodium;
  final String announcedBy;
  final DateTime announcedAt;

  const WinnerAnnouncement({
    required this.id,
    required this.tournamentId,
    required this.eventId,
    required this.heatId,
    required this.meetName,
    required this.eventName,
    required this.categoryName,
    this.podium = const [],
    this.isFieldEvent = false,
    this.fieldPodium = const [],
    required this.announcedBy,
    required this.announcedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'tournamentId': tournamentId,
        'eventId': eventId,
        'heatId': heatId,
        'meetName': meetName,
        'eventName': eventName,
        'categoryName': categoryName,
        'podium': podium.map((r) => r.toJson()).toList(),
        'isFieldEvent': isFieldEvent,
        'fieldPodium': fieldPodium.map((f) => f.toJson()).toList(),
        'announcedBy': announcedBy,
        'announcedAt': announcedAt.toIso8601String(),
      };

  factory WinnerAnnouncement.fromJson(Map<String, dynamic> json) => WinnerAnnouncement(
        id: json['id'] as String? ?? '',
        tournamentId: json['tournamentId'] as String? ?? '',
        eventId: json['eventId'] as String? ?? '',
        heatId: json['heatId'] as String? ?? '',
        meetName: json['meetName'] as String? ?? '',
        eventName: json['eventName'] as String? ?? '',
        categoryName: json['categoryName'] as String? ?? '',
        podium: (json['podium'] as List<dynamic>?)
                ?.map((r) => RankedAthlete.fromJson(r as Map<String, dynamic>))
                .toList() ??
            const [],
        isFieldEvent: json['isFieldEvent'] as bool? ?? false,
        fieldPodium: (json['fieldPodium'] as List<dynamic>?)
                ?.map((f) => FieldResultEntry.fromJson(f as Map<String, dynamic>))
                .toList() ??
            const [],
        announcedBy: json['announcedBy'] as String? ?? '',
        announcedAt: json['announcedAt'] != null
            ? DateTime.tryParse(json['announcedAt'] as String) ?? DateTime.now()
            : DateTime.now(),
      );
}
