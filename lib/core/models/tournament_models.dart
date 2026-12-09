import 'dart:math';
import 'package:truelap/core/models/domain_models.dart';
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
  });

  TournamentEvent copyWith({
    List<TournamentRound>? rounds,
    DateTime? scheduledTime,
    QualificationRule? qualificationRule,
    SeedingMode? seedingMode,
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
  });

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
