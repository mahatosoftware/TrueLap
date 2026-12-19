import 'dart:math';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/meet_workflow_models.dart';
import 'package:truelap/core/models/tournament_management_models.dart';
import 'package:truelap/features/fixtures/heat_generator.dart';
import 'package:truelap/features/fixtures/qualification_engine.dart';

/// Represents a round within a tournament event (e.g. Preliminary, Semi-Final, Final).
class TournamentRound {
  final String id;
  final String eventId;
  final RoundType roundType;
  final int roundNumber;
  final List<Heat> heats;
  final QualificationRule qualificationRule;
  final bool isCompleted;
  final List<QualifiedAthlete> qualifiers;

  const TournamentRound({
    required this.id,
    required this.eventId,
    required this.roundType,
    required this.roundNumber,
    required this.heats,
    this.qualificationRule = const QualificationRule(),
    this.isCompleted = false,
    this.qualifiers = const [],
  });

  String get displayName {
    switch (roundType) {
      case RoundType.preliminary:
        return 'Heats (Round $roundNumber)';
      case RoundType.quarterFinal:
        return 'Quarter-Finals';
      case RoundType.semiFinal:
        return 'Semi-Finals';
      case RoundType.finalRound:
        return 'Final';
      case RoundType.consolationFinal:
        return 'Consolation Final';
    }
  }

  TournamentRound copyWith({
    List<Heat>? heats,
    QualificationRule? qualificationRule,
    bool? isCompleted,
    List<QualifiedAthlete>? qualifiers,
  }) {
    return TournamentRound(
      id: id,
      eventId: eventId,
      roundType: roundType,
      roundNumber: roundNumber,
      heats: heats ?? this.heats,
      qualificationRule: qualificationRule ?? this.qualificationRule,
      isCompleted: isCompleted ?? this.isCompleted,
      qualifiers: qualifiers ?? this.qualifiers,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'eventId': eventId,
        'roundType': roundType.name,
        'roundNumber': roundNumber,
        'heats': heats.map((h) => h.toJson()).toList(),
        'qualificationRule': qualificationRule.toJson(),
        'isCompleted': isCompleted,
      };

  factory TournamentRound.fromJson(Map<String, dynamic> json) => TournamentRound(
        id: json['id'] as String,
        eventId: json['eventId'] as String,
        roundType: RoundType.values.byName(json['roundType'] as String? ?? 'preliminary'),
        roundNumber: json['roundNumber'] as int? ?? 1,
        heats: (json['heats'] as List<dynamic>?)
                ?.map((h) => Heat.fromJson(h as Map<String, dynamic>))
                .toList() ??
            const [],
        qualificationRule: json['qualificationRule'] != null
            ? QualificationRule.fromJson(json['qualificationRule'] as Map<String, dynamic>)
            : const QualificationRule(),
        isCompleted: json['isCompleted'] as bool? ?? false,
      );
}

/// Represents a specific event (e.g. Boys U16 - 100m Sprint) inside a Tournament.
class TournamentEvent {
  final String id;
  final String tournamentId;
  final String categoryId;
  final String categoryName;
  final String discipline;
  final int distanceMeters;
  final String sportType;
  final List<TournamentRound> rounds;
  final DateTime? scheduledTime;
  final QualificationRule qualificationRule;
  final SeedingMode seedingMode;
  final bool isFieldEvent;
  final bool isRelay;
  final bool laneBased;
  final bool staggeredStart;
  final int? maxParticipants;
  final int defaultAttempts;
  final String genderEligibility; // 'Male' | 'Female' | 'Open'
  final String? ageCategoryId;
  final String? facilityName;
  final int? maxAthletesPerHeat;
  final EventStatus eventStatus;
  final String measurementMode; // 'time' | 'distance' | 'height'

  const TournamentEvent({
    required this.id,
    required this.tournamentId,
    required this.categoryId,
    required this.categoryName,
    required this.discipline,
    this.distanceMeters = 100,
    this.sportType = 'ATHLETICS',
    this.rounds = const [],
    this.scheduledTime,
    this.qualificationRule = const QualificationRule(),
    this.seedingMode = SeedingMode.serpentine,
    this.isFieldEvent = false,
    this.isRelay = false,
    this.laneBased = true,
    this.staggeredStart = false,
    this.maxParticipants,
    this.defaultAttempts = 3,
    this.genderEligibility = 'Open',
    this.ageCategoryId,
    this.facilityName,
    this.maxAthletesPerHeat,
    this.eventStatus = EventStatus.openForRegistration,
    this.measurementMode = 'time',
  });

  TournamentEvent copyWith({
    List<TournamentRound>? rounds,
    DateTime? scheduledTime,
    QualificationRule? qualificationRule,
    SeedingMode? seedingMode,
    bool? isFieldEvent,
    bool? isRelay,
    bool? laneBased,
    bool? staggeredStart,
    int? maxParticipants,
    int? defaultAttempts,
    String? genderEligibility,
    String? ageCategoryId,
    String? facilityName,
    int? maxAthletesPerHeat,
    EventStatus? eventStatus,
    String? measurementMode,
  }) {
    return TournamentEvent(
      id: id,
      tournamentId: tournamentId,
      categoryId: categoryId,
      categoryName: categoryName,
      discipline: discipline,
      distanceMeters: distanceMeters,
      sportType: sportType,
      rounds: rounds ?? this.rounds,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      qualificationRule: qualificationRule ?? this.qualificationRule,
      seedingMode: seedingMode ?? this.seedingMode,
      isFieldEvent: isFieldEvent ?? this.isFieldEvent,
      isRelay: isRelay ?? this.isRelay,
      laneBased: laneBased ?? this.laneBased,
      staggeredStart: staggeredStart ?? this.staggeredStart,
      maxParticipants: maxParticipants ?? this.maxParticipants,
      defaultAttempts: defaultAttempts ?? this.defaultAttempts,
      genderEligibility: genderEligibility ?? this.genderEligibility,
      ageCategoryId: ageCategoryId ?? this.ageCategoryId,
      facilityName: facilityName ?? this.facilityName,
      maxAthletesPerHeat: maxAthletesPerHeat ?? this.maxAthletesPerHeat,
      eventStatus: eventStatus ?? this.eventStatus,
      measurementMode: measurementMode ?? this.measurementMode,
    );
  }

  Race toDomainRace({RaceLifecycleState state = RaceLifecycleState.ready, String? activeHeatId}) {
    return Race(
      id: id,
      eventId: tournamentId,
      sportType: sportType,
      category: categoryName,
      discipline: discipline,
      distanceMeters: distanceMeters,
      state: state,
      activeHeatId: activeHeatId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'tournamentId': tournamentId,
        'categoryId': categoryId,
        'categoryName': categoryName,
        'discipline': discipline,
        'distanceMeters': distanceMeters,
        'sportType': sportType,
        'rounds': rounds.map((r) => r.toJson()).toList(),
        'scheduledTime': scheduledTime?.toIso8601String(),
        'qualificationRule': qualificationRule.toJson(),
        'seedingMode': seedingMode.name,
        'isFieldEvent': isFieldEvent,
        'isRelay': isRelay,
        'laneBased': laneBased,
        'staggeredStart': staggeredStart,
        if (maxParticipants != null) 'maxParticipants': maxParticipants,
        'defaultAttempts': defaultAttempts,
        'genderEligibility': genderEligibility,
        if (ageCategoryId != null) 'ageCategoryId': ageCategoryId,
        if (facilityName != null) 'facilityName': facilityName,
        if (maxAthletesPerHeat != null) 'maxAthletesPerHeat': maxAthletesPerHeat,
        'eventStatus': eventStatus.name,
        'measurementMode': measurementMode,
      };

  factory TournamentEvent.fromJson(Map<String, dynamic> json) => TournamentEvent(
        id: json['id'] as String,
        tournamentId: json['tournamentId'] as String,
        categoryId: json['categoryId'] as String,
        categoryName: json['categoryName'] as String,
        discipline: json['discipline'] as String,
        distanceMeters: json['distanceMeters'] as int? ?? 100,
        sportType: json['sportType'] as String? ?? 'ATHLETICS',
        rounds: (json['rounds'] as List<dynamic>?)
                ?.map((r) => TournamentRound.fromJson(r as Map<String, dynamic>))
                .toList() ??
            const [],
        scheduledTime: json['scheduledTime'] != null ? DateTime.parse(json['scheduledTime'] as String) : null,
        qualificationRule: json['qualificationRule'] != null
            ? QualificationRule.fromJson(json['qualificationRule'] as Map<String, dynamic>)
            : const QualificationRule(),
        seedingMode: SeedingMode.values.byName(json['seedingMode'] as String? ?? 'serpentine'),
        isFieldEvent: json['isFieldEvent'] as bool? ?? (json['sportType'] == 'FIELD'),
        isRelay: json['isRelay'] as bool? ?? (json['sportType'] == 'RELAY'),
        laneBased: json['laneBased'] as bool? ?? (json['sportType'] != 'FIELD'),
        staggeredStart: json['staggeredStart'] as bool? ?? false,
        maxParticipants: (json['maxParticipants'] as num?)?.toInt(),
        defaultAttempts: (json['defaultAttempts'] as num?)?.toInt() ?? 3,
        genderEligibility: json['genderEligibility'] as String? ?? 'Open',
        ageCategoryId: json['ageCategoryId'] as String?,
        facilityName: json['facilityName'] as String?,
        maxAthletesPerHeat: (json['maxAthletesPerHeat'] as num?)?.toInt(),
        eventStatus: EventStatus.fromString(json['eventStatus'] as String?),
        measurementMode: json['measurementMode'] as String? ??
            ((json['isFieldEvent'] as bool? ?? (json['sportType'] == 'FIELD')) ? 'distance' : 'time'),
      );
}

/// Top-level Tournament entity following Tournament -> Category -> Event -> Round -> Heat hierarchy.
class Tournament {
  final String id;
  final String orgId;
  final String ownerId;
  final String name;
  final String venue;
  final int laneCount;
  final DateTime startDate;
  final DateTime endDate;
  final String sessionPin;
  final List<EventCategory> categories;
  final List<TournamentEvent> events;
  final List<Participant> participants;
  final Map<String, OfficialResult> heatResults; // keyed by heatId
  final Map<int, int> scoringRules;
  final bool isClosed;
  final DateTime? closedAt;
  final String visibility; // 'organization' | 'private'
  final String status; // 'active' | 'upcoming' | 'live' | 'completed' | 'archived' | 'deleted'
  final String description;
  final String competitionType;
  final String organizerName;
  final MeetTrackConfig trackConfig;
  final Map<String, ResultReviewRecord> reviewRecords; // keyed by heatId
  final Map<String, WinnerAnnouncement> announcements; // keyed by heatId
  final DateTime? ageReferenceDate;
  final List<AgeCategoryRule> ageCategories;
  final MedalRankingMode medalRankingMode;
  final TieHandlingRule tieHandlingRule;
  final List<TournamentTeam> teams;
  final List<EventRegistration> eventRegistrations;
  final List<QualificationRecord> qualificationRecords;
  final List<MedalAward> medalAwards;
  final List<ResultRevision> resultRevisions;
  final List<MedalTallyChangeEntry> medalTallyHistory;
  final List<TournamentAuditLog> auditLogs;

  static final Random _secureRandom = Random.secure();
  static const String _idAlphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';

  /// Generates a 7-character uppercase alphanumeric tournament ID (e.g. `A7K9P2M`).
  static String generateTournamentId() {
    return List.generate(
      7,
      (_) => _idAlphabet[_secureRandom.nextInt(_idAlphabet.length)],
    ).join();
  }

  /// Generates a random 6-digit numeric session PIN.
  static String generateSessionPin() {
    return (100000 + _secureRandom.nextInt(900000)).toString();
  }

  /// Deep-link QR payload for joining this tournament.
  String get joinQrPayload =>
      'truelap://join?tournamentId=$id&pin=$sessionPin&name=${Uri.encodeComponent(name)}';

  const Tournament({
    required this.id,
    required this.orgId,
    this.ownerId = 'user_director_01',
    required this.name,
    required this.venue,
    this.laneCount = 8,
    required this.startDate,
    required this.endDate,
    this.sessionPin = '482910',
    this.categories = const [],
    this.events = const [],
    this.participants = const [],
    this.heatResults = const {},
    this.scoringRules = const {1: 10, 2: 7, 3: 5, 4: 3, 5: 1},
    this.isClosed = false,
    this.closedAt,
    this.visibility = 'organization',
    this.status = 'active',
    this.description = '',
    this.competitionType = 'School Meet',
    this.organizerName = '',
    this.trackConfig = const MeetTrackConfig(),
    this.reviewRecords = const {},
    this.announcements = const {},
    this.ageReferenceDate,
    this.ageCategories = const [],
    this.medalRankingMode = MedalRankingMode.goldThenSilverThenBronze,
    this.tieHandlingRule = TieHandlingRule.standardCompetition,
    this.teams = const [],
    this.eventRegistrations = const [],
    this.qualificationRecords = const [],
    this.medalAwards = const [],
    this.resultRevisions = const [],
    this.medalTallyHistory = const [],
    this.auditLogs = const [],
  });

  /// Reference date used to calculate athlete age from DOB (defaults to tournament startDate).
  DateTime get effectiveAgeReferenceDate => ageReferenceDate ?? startDate;

  /// Active age category rules (falls back to standard athletics defaults when none configured).
  List<AgeCategoryRule> get effectiveAgeCategories =>
      ageCategories.isNotEmpty ? ageCategories : AgeCategoryRule.defaultRules();

  bool get isPrivate => visibility == 'private';
  bool get isDeleted => status.toUpperCase() == 'DELETED';
  bool get isArchived => isClosed || status == 'archived';

  Event toDomainEvent() => Event(
        id: id,
        orgId: orgId,
        name: name,
        venue: venue,
        laneCount: laneCount,
        startDate: startDate,
        endDate: endDate,
        sessionPin: sessionPin,
        scoringRules: scoringRules,
      );

  Tournament copyWith({
    String? ownerId,
    String? name,
    String? venue,
    int? laneCount,
    DateTime? startDate,
    DateTime? endDate,
    String? sessionPin,
    List<EventCategory>? categories,
    List<TournamentEvent>? events,
    List<Participant>? participants,
    Map<String, OfficialResult>? heatResults,
    Map<int, int>? scoringRules,
    bool? isClosed,
    DateTime? closedAt,
    bool clearClosedAt = false,
    String? visibility,
    String? status,
    String? description,
    String? competitionType,
    String? organizerName,
    MeetTrackConfig? trackConfig,
    Map<String, ResultReviewRecord>? reviewRecords,
    Map<String, WinnerAnnouncement>? announcements,
    DateTime? ageReferenceDate,
    List<AgeCategoryRule>? ageCategories,
    MedalRankingMode? medalRankingMode,
    TieHandlingRule? tieHandlingRule,
    List<TournamentTeam>? teams,
    List<EventRegistration>? eventRegistrations,
    List<QualificationRecord>? qualificationRecords,
    List<MedalAward>? medalAwards,
    List<ResultRevision>? resultRevisions,
    List<MedalTallyChangeEntry>? medalTallyHistory,
    List<TournamentAuditLog>? auditLogs,
  }) {
    return Tournament(
      id: id,
      orgId: orgId,
      ownerId: ownerId ?? this.ownerId,
      name: name ?? this.name,
      venue: venue ?? this.venue,
      laneCount: laneCount ?? this.laneCount,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      sessionPin: sessionPin ?? this.sessionPin,
      categories: categories ?? this.categories,
      events: events ?? this.events,
      participants: participants ?? this.participants,
      heatResults: heatResults ?? this.heatResults,
      scoringRules: scoringRules ?? this.scoringRules,
      isClosed: isClosed ?? this.isClosed,
      closedAt: clearClosedAt ? null : (closedAt ?? this.closedAt),
      visibility: visibility ?? this.visibility,
      status: status ?? ((isClosed ?? this.isClosed) ? 'archived' : this.status),
      description: description ?? this.description,
      competitionType: competitionType ?? this.competitionType,
      organizerName: organizerName ?? this.organizerName,
      trackConfig: trackConfig ?? this.trackConfig,
      reviewRecords: reviewRecords ?? this.reviewRecords,
      announcements: announcements ?? this.announcements,
      ageReferenceDate: ageReferenceDate ?? this.ageReferenceDate,
      ageCategories: ageCategories ?? this.ageCategories,
      medalRankingMode: medalRankingMode ?? this.medalRankingMode,
      tieHandlingRule: tieHandlingRule ?? this.tieHandlingRule,
      teams: teams ?? this.teams,
      eventRegistrations: eventRegistrations ?? this.eventRegistrations,
      qualificationRecords: qualificationRecords ?? this.qualificationRecords,
      medalAwards: medalAwards ?? this.medalAwards,
      resultRevisions: resultRevisions ?? this.resultRevisions,
      medalTallyHistory: medalTallyHistory ?? this.medalTallyHistory,
      auditLogs: auditLogs ?? this.auditLogs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'orgId': orgId,
        'ownerId': ownerId,
        'name': name,
        'venue': venue,
        'laneCount': laneCount,
        'startDate': startDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'sessionPin': sessionPin,
        'categories': categories.map((c) => c.toJson()).toList(),
        'events': events.map((e) => e.toJson()).toList(),
        'participants': participants.map((p) => p.toJson()).toList(),
        'heatResults': heatResults.map((k, v) => MapEntry(k, v.toJson())),
        'scoringRules': scoringRules.map((k, v) => MapEntry(k.toString(), v)),
        'isClosed': isClosed,
        if (closedAt != null) 'closedAt': closedAt!.toIso8601String(),
        'visibility': visibility,
        'status': isClosed ? 'archived' : status,
        'description': description,
        'competitionType': competitionType,
        'organizerName': organizerName,
        'trackConfig': trackConfig.toJson(),
        'reviewRecords': reviewRecords.map((k, v) => MapEntry(k, v.toJson())),
        'announcements': announcements.map((k, v) => MapEntry(k, v.toJson())),
        if (ageReferenceDate != null) 'ageReferenceDate': ageReferenceDate!.toIso8601String(),
        if (ageCategories.isNotEmpty) 'ageCategories': ageCategories.map((c) => c.toJson()).toList(),
        'medalRankingMode': medalRankingMode.name,
        'tieHandlingRule': tieHandlingRule.name,
        if (teams.isNotEmpty) 'teams': teams.map((t) => t.toJson()).toList(),
        if (eventRegistrations.isNotEmpty)
          'eventRegistrations': eventRegistrations.map((r) => r.toJson()).toList(),
        if (qualificationRecords.isNotEmpty)
          'qualificationRecords': qualificationRecords.map((q) => q.toJson()).toList(),
        if (medalAwards.isNotEmpty) 'medalAwards': medalAwards.map((m) => m.toJson()).toList(),
        if (resultRevisions.isNotEmpty)
          'resultRevisions': resultRevisions.map((r) => r.toJson()).toList(),
        if (medalTallyHistory.isNotEmpty)
          'medalTallyHistory': medalTallyHistory.map((h) => h.toJson()).toList(),
        if (auditLogs.isNotEmpty) 'auditLogs': auditLogs.map((a) => a.toJson()).toList(),
      };

  static DateTime _parseDateTime(dynamic value, {DateTime? fallback}) {
    if (value is DateTime) return value;
    if (value is String) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null) return parsed;
    }
    if (value != null) {
      try {
        final dynamic dt = (value as dynamic).toDate();
        if (dt is DateTime) return dt;
      } catch (_) {}
    }
    return fallback ?? DateTime.now();
  }

  static DateTime? _parseOptionalDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    try {
      final dynamic dt = (value as dynamic).toDate();
      if (dt is DateTime) return dt;
    } catch (_) {}
    return null;
  }

  factory Tournament.fromJson(Map<String, dynamic> json) => Tournament(
        id: json['id'] as String? ?? '',
        orgId: json['orgId'] as String? ?? '',
        ownerId: json['ownerId'] as String? ?? 'user_director_01',
        name: json['name'] as String? ?? 'Untitled Tournament',
        venue: json['venue'] as String? ?? '',
        laneCount: (json['laneCount'] as num?)?.toInt() ?? 8,
        startDate: _parseDateTime(json['startDate']),
        endDate: _parseDateTime(json['endDate']),
        sessionPin: json['sessionPin'] as String? ?? Tournament.generateSessionPin(),
        isClosed: json['isClosed'] as bool? ?? (json['status'] == 'archived'),
        closedAt: _parseOptionalDateTime(json['closedAt']),
        visibility: json['visibility'] as String? ?? 'organization',
        status: json['status'] as String? ??
            ((json['isClosed'] as bool? ?? false) ? 'archived' : 'active'),
        categories: (json['categories'] as List<dynamic>?)
                ?.map((c) => EventCategory.fromJson(c as Map<String, dynamic>))
                .toList() ??
            const [],
        events: (json['events'] as List<dynamic>?)
                ?.map((e) => TournamentEvent.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        participants: (json['participants'] as List<dynamic>?)
                ?.map((p) => Participant.fromJson(p as Map<String, dynamic>))
                .toList() ??
            const [],
        heatResults: (json['heatResults'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(k, OfficialResult.fromJson(v as Map<String, dynamic>)),
            ) ??
            const {},
        scoringRules: (json['scoringRules'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(int.parse(k), (v as num).toInt()),
            ) ??
            const {1: 10, 2: 7, 3: 5, 4: 3, 5: 1},
        description: json['description'] as String? ?? '',
        competitionType: json['competitionType'] as String? ?? 'School Meet',
        organizerName: json['organizerName'] as String? ?? '',
        trackConfig: json['trackConfig'] != null
            ? MeetTrackConfig.fromJson(json['trackConfig'] as Map<String, dynamic>)
            : MeetTrackConfig(laneCount: (json['laneCount'] as num?)?.toInt() ?? 8),
        reviewRecords: (json['reviewRecords'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(k, ResultReviewRecord.fromJson(v as Map<String, dynamic>)),
            ) ??
            const {},
        announcements: (json['announcements'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(k, WinnerAnnouncement.fromJson(v as Map<String, dynamic>)),
            ) ??
            const {},
        ageReferenceDate: _parseOptionalDateTime(json['ageReferenceDate']),
        ageCategories: (json['ageCategories'] as List<dynamic>?)
                ?.map((c) => AgeCategoryRule.fromJson(c as Map<String, dynamic>))
                .toList() ??
            const [],
        medalRankingMode: MedalRankingMode.fromString(json['medalRankingMode'] as String?),
        tieHandlingRule: TieHandlingRule.fromString(json['tieHandlingRule'] as String?),
        teams: (json['teams'] as List<dynamic>?)
                ?.map((t) => TournamentTeam.fromJson(t as Map<String, dynamic>))
                .toList() ??
            const [],
        eventRegistrations: (json['eventRegistrations'] as List<dynamic>?)
                ?.map((r) => EventRegistration.fromJson(r as Map<String, dynamic>))
                .toList() ??
            const [],
        qualificationRecords: (json['qualificationRecords'] as List<dynamic>?)
                ?.map((q) => QualificationRecord.fromJson(q as Map<String, dynamic>))
                .toList() ??
            const [],
        medalAwards: (json['medalAwards'] as List<dynamic>?)
                ?.map((m) => MedalAward.fromJson(m as Map<String, dynamic>))
                .toList() ??
            const [],
        resultRevisions: (json['resultRevisions'] as List<dynamic>?)
                ?.map((r) => ResultRevision.fromJson(r as Map<String, dynamic>))
                .toList() ??
            const [],
        medalTallyHistory: (json['medalTallyHistory'] as List<dynamic>?)
                ?.map((h) => MedalTallyChangeEntry.fromJson(h as Map<String, dynamic>))
                .toList() ??
            const [],
        auditLogs: (json['auditLogs'] as List<dynamic>?)
                ?.map((a) => TournamentAuditLog.fromJson(a as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}

/// Explicit, non-ambiguous active race session context for Race Control.
class RaceSessionContext {
  final String tournamentId;
  final String categoryId;
  final String eventId;
  final String roundId;
  final String heatId;
  final bool isTimingActive;
  final DateTime updatedAt;

  const RaceSessionContext({
    required this.tournamentId,
    required this.categoryId,
    required this.eventId,
    required this.roundId,
    required this.heatId,
    this.isTimingActive = false,
    required this.updatedAt,
  });

  String get raceSessionId => '${tournamentId}__${eventId}__${roundId}__$heatId';

  RaceSessionContext copyWith({
    String? tournamentId,
    String? categoryId,
    String? eventId,
    String? roundId,
    String? heatId,
    bool? isTimingActive,
    DateTime? updatedAt,
  }) {
    return RaceSessionContext(
      tournamentId: tournamentId ?? this.tournamentId,
      categoryId: categoryId ?? this.categoryId,
      eventId: eventId ?? this.eventId,
      roundId: roundId ?? this.roundId,
      heatId: heatId ?? this.heatId,
      isTimingActive: isTimingActive ?? this.isTimingActive,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'tournamentId': tournamentId,
        'categoryId': categoryId,
        'eventId': eventId,
        'roundId': roundId,
        'heatId': heatId,
        'isTimingActive': isTimingActive,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory RaceSessionContext.fromJson(Map<String, dynamic> json) => RaceSessionContext(
        tournamentId: json['tournamentId'] as String,
        categoryId: json['categoryId'] as String,
        eventId: json['eventId'] as String,
        roundId: json['roundId'] as String,
        heatId: json['heatId'] as String,
        isTimingActive: json['isTimingActive'] as bool? ?? false,
        updatedAt: json['updatedAt'] != null
            ? DateTime.parse(json['updatedAt'] as String)
            : DateTime.now(),
      );
}
