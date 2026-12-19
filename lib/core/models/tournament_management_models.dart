import 'package:truelap/core/models/domain_models.dart';

enum NominationSource {
  manual('Manual'),
  csvImport('CSV Import'),
  excelImport('Excel Import'),
  onlinePortal('Online Portal');

  final String label;
  const NominationSource(this.label);

  static NominationSource fromString(String? raw) {
    if (raw == null || raw.isEmpty) return NominationSource.manual;
    return NominationSource.values.where((v) => v.name == raw).firstOrNull ??
        NominationSource.manual;
  }
}

enum RegistrationStatus {
  active('Active'),
  pending('Pending'),
  withdrawn('Withdrawn'),
  disqualified('Disqualified');

  final String label;
  const RegistrationStatus(this.label);

  static RegistrationStatus fromString(String? raw) {
    if (raw == null || raw.isEmpty) return RegistrationStatus.active;
    return RegistrationStatus.values.where((v) => v.name == raw).firstOrNull ??
        RegistrationStatus.active;
  }
}

enum EventStatus {
  draft('Draft'),
  openForRegistration('Open'),
  heatsGenerated('Heats Ready'),
  inProgress('In Progress'),
  completed('Completed'),
  approved('Approved'),
  announced('Announced');

  final String label;
  const EventStatus(this.label);

  static EventStatus fromString(String? raw) {
    if (raw == null || raw.isEmpty) return EventStatus.openForRegistration;
    return EventStatus.values.where((v) => v.name == raw).firstOrNull ??
        EventStatus.openForRegistration;
  }
}

enum MedalRankingMode {
  goldThenSilverThenBronze('Gold → Silver → Bronze'),
  totalMedalsThenGold('Total Medals → Gold'),
  teamPointsFirst('Team Points First');

  final String label;
  const MedalRankingMode(this.label);

  static MedalRankingMode fromString(String? raw) {
    if (raw == null || raw.isEmpty) return MedalRankingMode.goldThenSilverThenBronze;
    return MedalRankingMode.values.where((v) => v.name == raw).firstOrNull ??
        MedalRankingMode.goldThenSilverThenBronze;
  }
}

enum TieHandlingRule {
  standardCompetition('Standard (1, 1, 3)'),
  denseRank('Dense (1, 1, 2)'),
  sharedPoints('Shared Rank & Averaged Points');

  final String label;
  const TieHandlingRule(this.label);

  static TieHandlingRule fromString(String? raw) {
    if (raw == null || raw.isEmpty) return TieHandlingRule.standardCompetition;
    return TieHandlingRule.values.where((v) => v.name == raw).firstOrNull ??
        TieHandlingRule.standardCompetition;
  }
}

enum MedalType {
  gold('Gold', 1),
  silver('Silver', 2),
  bronze('Bronze', 3);

  final String label;
  final int podiumRank;
  const MedalType(this.label, this.podiumRank);

  static MedalType? fromRank(int rank) {
    return switch (rank) {
      1 => MedalType.gold,
      2 => MedalType.silver,
      3 => MedalType.bronze,
      _ => null,
    };
  }
}

/// Configurable tournament age-category eligibility rule evaluated against DOB
/// using the tournament's ageReferenceDate.
class AgeCategoryRule {
  final String id;
  final String name;
  final String genderEligibility; // 'Male' | 'Female' | 'Open'
  final int? minAgeYears;
  final int? maxAgeYears;
  final String description;

  const AgeCategoryRule({
    required this.id,
    required this.name,
    this.genderEligibility = 'Open',
    this.minAgeYears,
    this.maxAgeYears,
    this.description = '',
  });

  static List<AgeCategoryRule> defaultRules() => const [
        AgeCategoryRule(id: 'u12_boys', name: 'Boys Under 12', genderEligibility: 'Male', maxAgeYears: 11),
        AgeCategoryRule(id: 'u12_girls', name: 'Girls Under 12', genderEligibility: 'Female', maxAgeYears: 11),
        AgeCategoryRule(id: 'u14_boys', name: 'Boys Under 14', genderEligibility: 'Male', minAgeYears: 12, maxAgeYears: 13),
        AgeCategoryRule(id: 'u14_girls', name: 'Girls Under 14', genderEligibility: 'Female', minAgeYears: 12, maxAgeYears: 13),
        AgeCategoryRule(id: 'u16_boys', name: 'Boys Under 16', genderEligibility: 'Male', minAgeYears: 14, maxAgeYears: 15),
        AgeCategoryRule(id: 'u16_girls', name: 'Girls Under 16', genderEligibility: 'Female', minAgeYears: 14, maxAgeYears: 15),
        AgeCategoryRule(id: 'u18_boys', name: 'Boys Under 18', genderEligibility: 'Male', minAgeYears: 16, maxAgeYears: 17),
        AgeCategoryRule(id: 'u18_girls', name: 'Girls Under 18', genderEligibility: 'Female', minAgeYears: 16, maxAgeYears: 17),
        AgeCategoryRule(id: 'open_men', name: 'Men Open', genderEligibility: 'Male', minAgeYears: 18),
        AgeCategoryRule(id: 'open_women', name: 'Women Open', genderEligibility: 'Female', minAgeYears: 18),
        AgeCategoryRule(id: 'open_all', name: 'Open', genderEligibility: 'Open'),
      ];

  AgeCategoryRule copyWith({
    String? name,
    String? genderEligibility,
    int? minAgeYears,
    int? maxAgeYears,
    String? description,
  }) =>
      AgeCategoryRule(
        id: id,
        name: name ?? this.name,
        genderEligibility: genderEligibility ?? this.genderEligibility,
        minAgeYears: minAgeYears ?? this.minAgeYears,
        maxAgeYears: maxAgeYears ?? this.maxAgeYears,
        description: description ?? this.description,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'genderEligibility': genderEligibility,
        if (minAgeYears != null) 'minAgeYears': minAgeYears,
        if (maxAgeYears != null) 'maxAgeYears': maxAgeYears,
        if (description.isNotEmpty) 'description': description,
      };

  factory AgeCategoryRule.fromJson(Map<String, dynamic> json) => AgeCategoryRule(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        genderEligibility: json['genderEligibility'] as String? ?? 'Open',
        minAgeYears: (json['minAgeYears'] as num?)?.toInt(),
        maxAgeYears: (json['maxAgeYears'] as num?)?.toInt(),
        description: json['description'] as String? ?? '',
      );
}

/// Normalized Team / School / Club / Institution entity within a tournament.
class TournamentTeam {
  final String id;
  final String tournamentId;
  final String name;
  final String shortCode;
  final String institutionType; // School, College, Club, District, Individual
  final String colorHex;
  final String? contactName;
  final String? contactEmail;

  const TournamentTeam({
    required this.id,
    required this.tournamentId,
    required this.name,
    this.shortCode = '',
    this.institutionType = 'School',
    this.colorHex = '#1E88E5',
    this.contactName,
    this.contactEmail,
  });

  TournamentTeam copyWith({
    String? name,
    String? shortCode,
    String? institutionType,
    String? colorHex,
    String? contactName,
    String? contactEmail,
  }) =>
      TournamentTeam(
        id: id,
        tournamentId: tournamentId,
        name: name ?? this.name,
        shortCode: shortCode ?? this.shortCode,
        institutionType: institutionType ?? this.institutionType,
        colorHex: colorHex ?? this.colorHex,
        contactName: contactName ?? this.contactName,
        contactEmail: contactEmail ?? this.contactEmail,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'tournamentId': tournamentId,
        'name': name,
        'shortCode': shortCode,
        'institutionType': institutionType,
        'colorHex': colorHex,
        if (contactName != null) 'contactName': contactName,
        if (contactEmail != null) 'contactEmail': contactEmail,
      };

  factory TournamentTeam.fromJson(Map<String, dynamic> json) => TournamentTeam(
        id: json['id'] as String? ?? '',
        tournamentId: json['tournamentId'] as String? ?? '',
        name: json['name'] as String? ?? '',
        shortCode: json['shortCode'] as String? ?? '',
        institutionType: json['institutionType'] as String? ?? 'School',
        colorHex: json['colorHex'] as String? ?? '#1E88E5',
        contactName: json['contactName'] as String?,
        contactEmail: json['contactEmail'] as String?,
      );
}

/// Separate normalized link between a central Participant and a TournamentEvent.
/// Prevents duplicating Participant records across multiple events.
class EventRegistration {
  final String id;
  final String tournamentId;
  final String eventId;
  final String participantId;
  final String athleteId;
  final String participantName;
  final String bibNumber;
  final String teamName;
  final String gender;
  final double? seedMark; // seconds for track, meters for field
  final NominationSource nominationSource;
  final RegistrationStatus status;
  final DateTime registeredAt;
  final List<String> eligibilityWarnings;
  final String? registeredBy;

  const EventRegistration({
    required this.id,
    required this.tournamentId,
    required this.eventId,
    required this.participantId,
    this.athleteId = '',
    required this.participantName,
    required this.bibNumber,
    required this.teamName,
    required this.gender,
    this.seedMark,
    this.nominationSource = NominationSource.manual,
    this.status = RegistrationStatus.active,
    required this.registeredAt,
    this.eligibilityWarnings = const [],
    this.registeredBy,
  });

  static String compositeId(String tournamentId, String eventId, String participantId) =>
      '${tournamentId}__${eventId}__$participantId';

  EventRegistration copyWith({
    double? seedMark,
    RegistrationStatus? status,
    List<String>? eligibilityWarnings,
    String? bibNumber,
    String? teamName,
  }) =>
      EventRegistration(
        id: id,
        tournamentId: tournamentId,
        eventId: eventId,
        participantId: participantId,
        athleteId: athleteId,
        participantName: participantName,
        bibNumber: bibNumber ?? this.bibNumber,
        teamName: teamName ?? this.teamName,
        gender: gender,
        seedMark: seedMark ?? this.seedMark,
        nominationSource: nominationSource,
        status: status ?? this.status,
        registeredAt: registeredAt,
        eligibilityWarnings: eligibilityWarnings ?? this.eligibilityWarnings,
        registeredBy: registeredBy,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'tournamentId': tournamentId,
        'eventId': eventId,
        'participantId': participantId,
        if (athleteId.isNotEmpty) 'athleteId': athleteId,
        'participantName': participantName,
        'bibNumber': bibNumber,
        'teamName': teamName,
        'gender': gender,
        if (seedMark != null) 'seedMark': seedMark,
        'nominationSource': nominationSource.name,
        'status': status.name,
        'registeredAt': registeredAt.toIso8601String(),
        if (eligibilityWarnings.isNotEmpty) 'eligibilityWarnings': eligibilityWarnings,
        if (registeredBy != null) 'registeredBy': registeredBy,
      };

  factory EventRegistration.fromJson(Map<String, dynamic> json) => EventRegistration(
        id: json['id'] as String? ?? '',
        tournamentId: json['tournamentId'] as String? ?? '',
        eventId: json['eventId'] as String? ?? '',
        participantId: json['participantId'] as String? ?? '',
        athleteId: json['athleteId'] as String? ?? '',
        participantName: json['participantName'] as String? ?? '',
        bibNumber: json['bibNumber'] as String? ?? '',
        teamName: json['teamName'] as String? ?? '',
        gender: json['gender'] as String? ?? '',
        seedMark: (json['seedMark'] as num?)?.toDouble(),
        nominationSource: NominationSource.fromString(json['nominationSource'] as String?),
        status: RegistrationStatus.fromString(json['status'] as String?),
        registeredAt: DateTime.tryParse(json['registeredAt'] as String? ?? '') ?? DateTime.now(),
        eligibilityWarnings: (json['eligibilityWarnings'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        registeredBy: json['registeredBy'] as String?,
      );
}

/// Persistent qualification record linking a completed round/heat to the next round.
class QualificationRecord {
  final String id;
  final String tournamentId;
  final String eventId;
  final String sourceRoundId;
  final String sourceHeatId;
  final String targetRoundId;
  final String participantId;
  final String bibNumber;
  final String participantName;
  final String teamName;
  final String qualificationMark; // 'Q', 'q', 'M' (manual)
  final int sourceRank;
  final int markMillis;
  final bool isManualOverride;
  final String? overrideReason;
  final DateTime qualifiedAt;

  const QualificationRecord({
    required this.id,
    required this.tournamentId,
    required this.eventId,
    required this.sourceRoundId,
    required this.sourceHeatId,
    required this.targetRoundId,
    required this.participantId,
    required this.bibNumber,
    required this.participantName,
    required this.teamName,
    required this.qualificationMark,
    required this.sourceRank,
    required this.markMillis,
    this.isManualOverride = false,
    this.overrideReason,
    required this.qualifiedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'tournamentId': tournamentId,
        'eventId': eventId,
        'sourceRoundId': sourceRoundId,
        'sourceHeatId': sourceHeatId,
        'targetRoundId': targetRoundId,
        'participantId': participantId,
        'bibNumber': bibNumber,
        'participantName': participantName,
        'teamName': teamName,
        'qualificationMark': qualificationMark,
        'sourceRank': sourceRank,
        'markMillis': markMillis,
        'isManualOverride': isManualOverride,
        if (overrideReason != null) 'overrideReason': overrideReason,
        'qualifiedAt': qualifiedAt.toIso8601String(),
      };

  factory QualificationRecord.fromJson(Map<String, dynamic> json) => QualificationRecord(
        id: json['id'] as String? ?? '',
        tournamentId: json['tournamentId'] as String? ?? '',
        eventId: json['eventId'] as String? ?? '',
        sourceRoundId: json['sourceRoundId'] as String? ?? '',
        sourceHeatId: json['sourceHeatId'] as String? ?? '',
        targetRoundId: json['targetRoundId'] as String? ?? '',
        participantId: json['participantId'] as String? ?? '',
        bibNumber: json['bibNumber'] as String? ?? '',
        participantName: json['participantName'] as String? ?? '',
        teamName: json['teamName'] as String? ?? '',
        qualificationMark: json['qualificationMark'] as String? ?? 'Q',
        sourceRank: (json['sourceRank'] as num?)?.toInt() ?? 1,
        markMillis: (json['markMillis'] as num?)?.toInt() ?? 0,
        isManualOverride: json['isManualOverride'] as bool? ?? false,
        overrideReason: json['overrideReason'] as String?,
        qualifiedAt: DateTime.tryParse(json['qualifiedAt'] as String? ?? '') ?? DateTime.now(),
      );
}

/// Official medal award generated strictly from approved final results.
class MedalAward {
  final String id;
  final String tournamentId;
  final String eventId;
  final String eventName;
  final String categoryName;
  final String gender;
  final String ageCategory;
  final String heatId;
  final int resultVersion;
  final String participantId;
  final String athleteId;
  final String participantName;
  final String bibNumber;
  final String teamName;
  final int rank;
  final MedalType medalType;
  final int points;
  final String markDisplay;
  final DateTime awardedAt;

  const MedalAward({
    required this.id,
    required this.tournamentId,
    required this.eventId,
    required this.eventName,
    required this.categoryName,
    required this.gender,
    required this.ageCategory,
    required this.heatId,
    required this.resultVersion,
    required this.participantId,
    this.athleteId = '',
    required this.participantName,
    required this.bibNumber,
    required this.teamName,
    required this.rank,
    required this.medalType,
    required this.points,
    required this.markDisplay,
    required this.awardedAt,
  });

  static String deterministicId(String tournamentId, String eventId, String heatId, String bibNumber) =>
      'medal_${tournamentId}_${eventId}_${heatId}_$bibNumber';

  Map<String, dynamic> toJson() => {
        'id': id,
        'tournamentId': tournamentId,
        'eventId': eventId,
        'eventName': eventName,
        'categoryName': categoryName,
        'gender': gender,
        'ageCategory': ageCategory,
        'heatId': heatId,
        'resultVersion': resultVersion,
        'participantId': participantId,
        if (athleteId.isNotEmpty) 'athleteId': athleteId,
        'participantName': participantName,
        'bibNumber': bibNumber,
        'teamName': teamName,
        'rank': rank,
        'medalType': medalType.name,
        'points': points,
        'markDisplay': markDisplay,
        'awardedAt': awardedAt.toIso8601String(),
      };

  factory MedalAward.fromJson(Map<String, dynamic> json) => MedalAward(
        id: json['id'] as String? ?? '',
        tournamentId: json['tournamentId'] as String? ?? '',
        eventId: json['eventId'] as String? ?? '',
        eventName: json['eventName'] as String? ?? '',
        categoryName: json['categoryName'] as String? ?? '',
        gender: json['gender'] as String? ?? 'Open',
        ageCategory: json['ageCategory'] as String? ?? '',
        heatId: json['heatId'] as String? ?? '',
        resultVersion: (json['resultVersion'] as num?)?.toInt() ?? 1,
        participantId: json['participantId'] as String? ?? '',
        athleteId: json['athleteId'] as String? ?? '',
        participantName: json['participantName'] as String? ?? '',
        bibNumber: json['bibNumber'] as String? ?? '',
        teamName: json['teamName'] as String? ?? '',
        rank: (json['rank'] as num?)?.toInt() ?? 1,
        medalType: MedalType.values.where((m) => m.name == json['medalType']).firstOrNull ??
            MedalType.fromRank((json['rank'] as num?)?.toInt() ?? 1) ??
            MedalType.gold,
        points: (json['points'] as num?)?.toInt() ?? 0,
        markDisplay: json['markDisplay'] as String? ?? '',
        awardedAt: DateTime.tryParse(json['awardedAt'] as String? ?? '') ?? DateTime.now(),
      );
}

/// Immutable snapshot of a previous OfficialResult whenever an approved result is amended.
class ResultRevision {
  final String id;
  final String resultId;
  final String heatId;
  final String eventId;
  final int version;
  final List<RankedAthlete> rankings;
  final String reason;
  final String amendedBy;
  final String amendedByName;
  final DateTime amendedAt;

  const ResultRevision({
    required this.id,
    required this.resultId,
    required this.heatId,
    required this.eventId,
    required this.version,
    required this.rankings,
    required this.reason,
    required this.amendedBy,
    required this.amendedByName,
    required this.amendedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'resultId': resultId,
        'heatId': heatId,
        'eventId': eventId,
        'version': version,
        'rankings': rankings.map((r) => r.toJson()).toList(),
        'reason': reason,
        'amendedBy': amendedBy,
        'amendedByName': amendedByName,
        'amendedAt': amendedAt.toIso8601String(),
      };

  factory ResultRevision.fromJson(Map<String, dynamic> json) => ResultRevision(
        id: json['id'] as String? ?? '',
        resultId: json['resultId'] as String? ?? '',
        heatId: json['heatId'] as String? ?? '',
        eventId: json['eventId'] as String? ?? '',
        version: (json['version'] as num?)?.toInt() ?? 1,
        rankings: (json['rankings'] as List<dynamic>?)
                ?.map((r) => RankedAthlete.fromJson(r as Map<String, dynamic>))
                .toList() ??
            const [],
        reason: json['reason'] as String? ?? '',
        amendedBy: json['amendedBy'] as String? ?? '',
        amendedByName: json['amendedByName'] as String? ?? '',
        amendedAt: DateTime.tryParse(json['amendedAt'] as String? ?? '') ?? DateTime.now(),
      );
}

/// Retains history whenever an authorized result amendment changes the tournament medal tally.
class MedalTallyChangeEntry {
  final String id;
  final DateTime timestamp;
  final String eventId;
  final String eventName;
  final String reason;
  final int resultVersion;
  final String actorName;
  final String previousSummary;
  final String updatedSummary;

  const MedalTallyChangeEntry({
    required this.id,
    required this.timestamp,
    required this.eventId,
    required this.eventName,
    required this.reason,
    required this.resultVersion,
    required this.actorName,
    required this.previousSummary,
    required this.updatedSummary,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'eventId': eventId,
        'eventName': eventName,
        'reason': reason,
        'resultVersion': resultVersion,
        'actorName': actorName,
        'previousSummary': previousSummary,
        'updatedSummary': updatedSummary,
      };

  factory MedalTallyChangeEntry.fromJson(Map<String, dynamic> json) => MedalTallyChangeEntry(
        id: json['id'] as String? ?? '',
        timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
        eventId: json['eventId'] as String? ?? '',
        eventName: json['eventName'] as String? ?? '',
        reason: json['reason'] as String? ?? '',
        resultVersion: (json['resultVersion'] as num?)?.toInt() ?? 1,
        actorName: json['actorName'] as String? ?? '',
        previousSummary: json['previousSummary'] as String? ?? '',
        updatedSummary: json['updatedSummary'] as String? ?? '',
      );
}

/// Structured audit log entry for tournament-level actions.
class TournamentAuditLog {
  final String id;
  final String tournamentId;
  final String userId;
  final String actorName;
  final String action;
  final String entityType;
  final String entityId;
  final String? previousData;
  final String? newData;
  final String? reason;
  final DateTime createdAt;

  const TournamentAuditLog({
    required this.id,
    required this.tournamentId,
    required this.userId,
    this.actorName = '',
    required this.action,
    required this.entityType,
    required this.entityId,
    this.previousData,
    this.newData,
    this.reason,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'tournamentId': tournamentId,
        'userId': userId,
        if (actorName.isNotEmpty) 'actorName': actorName,
        'action': action,
        'entityType': entityType,
        'entityId': entityId,
        if (previousData != null) 'previousData': previousData,
        if (newData != null) 'newData': newData,
        if (reason != null) 'reason': reason,
        'createdAt': createdAt.toIso8601String(),
      };

  factory TournamentAuditLog.fromJson(Map<String, dynamic> json) => TournamentAuditLog(
        id: json['id'] as String? ?? '',
        tournamentId: json['tournamentId'] as String? ?? '',
        userId: json['userId'] as String? ?? '',
        actorName: json['actorName'] as String? ?? '',
        action: json['action'] as String? ?? '',
        entityType: json['entityType'] as String? ?? '',
        entityId: json['entityId'] as String? ?? '',
        previousData: json['previousData'] as String?,
        newData: json['newData'] as String?,
        reason: json['reason'] as String?,
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      );
}
