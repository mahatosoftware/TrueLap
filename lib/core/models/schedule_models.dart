import 'package:truelap/core/models/domain_models.dart';

enum ScheduleBlockType {
  raceHeat('Track Race'),
  fieldSession('Field Event'),
  breakInterval('Break'),
  lunch('Lunch Break'),
  ceremony('Ceremony'),
  announcement('Announcement'),
  buffer('Buffer');

  final String label;
  const ScheduleBlockType(this.label);

  static ScheduleBlockType fromString(String? raw) {
    if (raw == null || raw.isEmpty) return ScheduleBlockType.raceHeat;
    return ScheduleBlockType.values.where((v) => v.name == raw).firstOrNull ??
        ScheduleBlockType.raceHeat;
  }
}

enum ScheduleSlotStatus {
  draft('Draft'),
  provisional('Provisional'),
  fixed('Fixed'),
  published('Published'),
  delayed('Delayed'),
  completed('Completed');

  final String label;
  const ScheduleSlotStatus(this.label);

  static ScheduleSlotStatus fromString(String? raw) {
    if (raw == null || raw.isEmpty) return ScheduleSlotStatus.draft;
    return ScheduleSlotStatus.values.where((v) => v.name == raw).firstOrNull ??
        ScheduleSlotStatus.draft;
  }
}

enum ScheduleConflictSeverity { error, warning }

enum ScheduleConflictType {
  athleteOverlap,
  athleteRest,
  facilityDoubleBooking,
  roundOrder,
  dependency,
  operatingHours,
  deviceLimit,
}

class ScheduleBreakRule {
  final String id;
  final String label;
  final ScheduleBlockType type;
  final int startMinutesOfDay; // e.g. 13 * 60 = 780 for 1:00 PM
  final int durationMinutes;
  final int? dayIndex; // null = applies to every day

  const ScheduleBreakRule({
    required this.id,
    required this.label,
    this.type = ScheduleBlockType.lunch,
    required this.startMinutesOfDay,
    required this.durationMinutes,
    this.dayIndex,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'type': type.name,
        'startMinutesOfDay': startMinutesOfDay,
        'durationMinutes': durationMinutes,
        if (dayIndex != null) 'dayIndex': dayIndex,
      };

  factory ScheduleBreakRule.fromJson(Map<String, dynamic> json) =>
      ScheduleBreakRule(
        id: json['id'] as String? ?? '',
        label: json['label'] as String? ?? 'Break',
        type: ScheduleBlockType.fromString(json['type'] as String?),
        startMinutesOfDay: (json['startMinutesOfDay'] as num?)?.toInt() ?? 780,
        durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 45,
        dayIndex: (json['dayIndex'] as num?)?.toInt(),
      );
}

class EventDependencyRule {
  final String prerequisiteEventId;
  final String dependentEventId;
  final int minGapMinutes;

  const EventDependencyRule({
    required this.prerequisiteEventId,
    required this.dependentEventId,
    this.minGapMinutes = 15,
  });

  Map<String, dynamic> toJson() => {
        'prerequisiteEventId': prerequisiteEventId,
        'dependentEventId': dependentEventId,
        'minGapMinutes': minGapMinutes,
      };

  factory EventDependencyRule.fromJson(Map<String, dynamic> json) =>
      EventDependencyRule(
        prerequisiteEventId: json['prerequisiteEventId'] as String? ?? '',
        dependentEventId: json['dependentEventId'] as String? ?? '',
        minGapMinutes: (json['minGapMinutes'] as num?)?.toInt() ?? 15,
      );
}

class FixedTimeSlot {
  final String eventId;
  final RoundType? roundType;
  final String? heatId;
  final DateTime startTime;
  final String? facilityName;

  const FixedTimeSlot({
    required this.eventId,
    this.roundType,
    this.heatId,
    required this.startTime,
    this.facilityName,
  });

  Map<String, dynamic> toJson() => {
        'eventId': eventId,
        if (roundType != null) 'roundType': roundType!.name,
        if (heatId != null) 'heatId': heatId,
        'startTime': startTime.toIso8601String(),
        if (facilityName != null) 'facilityName': facilityName,
      };

  factory FixedTimeSlot.fromJson(Map<String, dynamic> json) => FixedTimeSlot(
        eventId: json['eventId'] as String? ?? '',
        roundType: json['roundType'] != null
            ? RoundType.values.where((r) => r.name == json['roundType']).firstOrNull
            : null,
        heatId: json['heatId'] as String?,
        startTime:
            DateTime.tryParse(json['startTime'] as String? ?? '') ?? DateTime.now(),
        facilityName: json['facilityName'] as String?,
      );
}

class TournamentScheduleConfig {
  final DateTime startDate;
  final DateTime endDate;
  final int dailyStartMinutes; // e.g. 8 * 60 = 480 (08:00)
  final int dailyEndMinutes; // e.g. 18 * 60 = 1080 (18:00)
  final List<String> availableTracks;
  final List<String> availableFieldFacilities;
  final int minAthleteRestMinutes;
  final int minRoundProgressionGapMinutes;
  final int heatTurnaroundMinutes;
  final int timingDevicesAvailable;
  final List<ScheduleBreakRule> breaks;
  final List<EventDependencyRule> dependencies;
  final List<FixedTimeSlot> fixedSlots;
  final Map<String, int> eventPriorities; // eventId -> higher runs earlier

  const TournamentScheduleConfig({
    required this.startDate,
    required this.endDate,
    this.dailyStartMinutes = 8 * 60,
    this.dailyEndMinutes = 18 * 60,
    this.availableTracks = const ['Track A'],
    this.availableFieldFacilities = const [
      'Long Jump Pit A',
      'High Jump Mat',
      'Throwing Circle',
    ],
    this.minAthleteRestMinutes = 30,
    this.minRoundProgressionGapMinutes = 45,
    this.heatTurnaroundMinutes = 4,
    this.timingDevicesAvailable = 1,
    this.breaks = const [
      ScheduleBreakRule(
        id: 'lunch_default',
        label: 'Lunch Break',
        type: ScheduleBlockType.lunch,
        startMinutesOfDay: 13 * 60,
        durationMinutes: 45,
      ),
    ],
    this.dependencies = const [],
    this.fixedSlots = const [],
    this.eventPriorities = const {},
  });

  int get totalDays {
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    final endDay = DateTime(endDate.year, endDate.month, endDate.day);
    final diff = endDay.difference(startDay).inDays;
    return diff < 0 ? 1 : diff + 1;
  }

  TournamentScheduleConfig copyWith({
    DateTime? startDate,
    DateTime? endDate,
    int? dailyStartMinutes,
    int? dailyEndMinutes,
    List<String>? availableTracks,
    List<String>? availableFieldFacilities,
    int? minAthleteRestMinutes,
    int? minRoundProgressionGapMinutes,
    int? heatTurnaroundMinutes,
    int? timingDevicesAvailable,
    List<ScheduleBreakRule>? breaks,
    List<EventDependencyRule>? dependencies,
    List<FixedTimeSlot>? fixedSlots,
    Map<String, int>? eventPriorities,
  }) =>
      TournamentScheduleConfig(
        startDate: startDate ?? this.startDate,
        endDate: endDate ?? this.endDate,
        dailyStartMinutes: dailyStartMinutes ?? this.dailyStartMinutes,
        dailyEndMinutes: dailyEndMinutes ?? this.dailyEndMinutes,
        availableTracks: availableTracks ?? this.availableTracks,
        availableFieldFacilities:
            availableFieldFacilities ?? this.availableFieldFacilities,
        minAthleteRestMinutes:
            minAthleteRestMinutes ?? this.minAthleteRestMinutes,
        minRoundProgressionGapMinutes:
            minRoundProgressionGapMinutes ?? this.minRoundProgressionGapMinutes,
        heatTurnaroundMinutes:
            heatTurnaroundMinutes ?? this.heatTurnaroundMinutes,
        timingDevicesAvailable:
            timingDevicesAvailable ?? this.timingDevicesAvailable,
        breaks: breaks ?? this.breaks,
        dependencies: dependencies ?? this.dependencies,
        fixedSlots: fixedSlots ?? this.fixedSlots,
        eventPriorities: eventPriorities ?? this.eventPriorities,
      );

  Map<String, dynamic> toJson() => {
        'startDate': startDate.toIso8601String(),
        'endDate': endDate.toIso8601String(),
        'dailyStartMinutes': dailyStartMinutes,
        'dailyEndMinutes': dailyEndMinutes,
        'availableTracks': availableTracks,
        'availableFieldFacilities': availableFieldFacilities,
        'minAthleteRestMinutes': minAthleteRestMinutes,
        'minRoundProgressionGapMinutes': minRoundProgressionGapMinutes,
        'heatTurnaroundMinutes': heatTurnaroundMinutes,
        'timingDevicesAvailable': timingDevicesAvailable,
        'breaks': breaks.map((b) => b.toJson()).toList(),
        'dependencies': dependencies.map((d) => d.toJson()).toList(),
        'fixedSlots': fixedSlots.map((f) => f.toJson()).toList(),
        'eventPriorities': eventPriorities,
      };
}

class DurationEstimate {
  final int totalMinutes;
  final int activeMinutes;
  final int setupMinutes;
  final int turnaroundMinutes;
  final String breakdown;

  const DurationEstimate({
    required this.totalMinutes,
    required this.activeMinutes,
    required this.setupMinutes,
    required this.turnaroundMinutes,
    required this.breakdown,
  });
}

class ScheduleConflict {
  final ScheduleConflictSeverity severity;
  final ScheduleConflictType type;
  final String message;
  final List<String> slotIds;
  final String? participantId;

  const ScheduleConflict({
    required this.severity,
    required this.type,
    required this.message,
    this.slotIds = const [],
    this.participantId,
  });
}

class ScheduleSlot {
  final String id;
  final String tournamentId;
  final ScheduleBlockType type;
  final ScheduleSlotStatus status;
  final String? eventId;
  final String? roundId;
  final String? heatId;
  final RoundType? roundType;
  final String title;
  final String subtitle;
  final String facilityName;
  final DateTime startTime;
  final DateTime endTime;
  final int durationMinutes;
  final bool isProvisional;
  final bool isFixed;
  final bool usesTimingDevice;
  final List<String> dependsOnSlotIds;
  final List<String> participantIds;
  final int dayIndex;
  final String durationBreakdown;

  const ScheduleSlot({
    required this.id,
    required this.tournamentId,
    required this.type,
    this.status = ScheduleSlotStatus.draft,
    this.eventId,
    this.roundId,
    this.heatId,
    this.roundType,
    required this.title,
    this.subtitle = '',
    required this.facilityName,
    required this.startTime,
    required this.endTime,
    required this.durationMinutes,
    this.isProvisional = false,
    this.isFixed = false,
    this.usesTimingDevice = false,
    this.dependsOnSlotIds = const [],
    this.participantIds = const [],
    this.dayIndex = 0,
    this.durationBreakdown = '',
  });

  bool overlaps(ScheduleSlot other) {
    return startTime.isBefore(other.endTime) && other.startTime.isBefore(endTime);
  }

  ScheduleSlot copyWith({
    ScheduleSlotStatus? status,
    String? facilityName,
    DateTime? startTime,
    DateTime? endTime,
    int? dayIndex,
    bool? isFixed,
  }) =>
      ScheduleSlot(
        id: id,
        tournamentId: tournamentId,
        type: type,
        status: status ?? this.status,
        eventId: eventId,
        roundId: roundId,
        heatId: heatId,
        roundType: roundType,
        title: title,
        subtitle: subtitle,
        facilityName: facilityName ?? this.facilityName,
        startTime: startTime ?? this.startTime,
        endTime: endTime ?? this.endTime,
        durationMinutes: durationMinutes,
        isProvisional: isProvisional,
        isFixed: isFixed ?? this.isFixed,
        usesTimingDevice: usesTimingDevice,
        dependsOnSlotIds: dependsOnSlotIds,
        participantIds: participantIds,
        dayIndex: dayIndex ?? this.dayIndex,
        durationBreakdown: durationBreakdown,
      );
}

class TournamentSchedule {
  final String id;
  final String tournamentId;
  final bool isPublished;
  final int version;
  final TournamentScheduleConfig config;
  final List<ScheduleSlot> slots;
  final List<ScheduleConflict> conflicts;
  final DateTime generatedAt;
  final DateTime? publishedAt;
  final String? publishedBy;

  const TournamentSchedule({
    required this.id,
    required this.tournamentId,
    this.isPublished = false,
    this.version = 1,
    required this.config,
    this.slots = const [],
    this.conflicts = const [],
    required this.generatedAt,
    this.publishedAt,
    this.publishedBy,
  });

  int get errorCount =>
      conflicts.where((c) => c.severity == ScheduleConflictSeverity.error).length;
  int get warningCount =>
      conflicts.where((c) => c.severity == ScheduleConflictSeverity.warning).length;
  bool get hasBlockingErrors => errorCount > 0;
  List<ScheduleSlot> get provisionalSlots =>
      slots.where((s) => s.isProvisional).toList();

  TournamentSchedule copyWith({
    bool? isPublished,
    int? version,
    List<ScheduleSlot>? slots,
    List<ScheduleConflict>? conflicts,
    DateTime? publishedAt,
    String? publishedBy,
  }) =>
      TournamentSchedule(
        id: id,
        tournamentId: tournamentId,
        isPublished: isPublished ?? this.isPublished,
        version: version ?? this.version,
        config: config,
        slots: slots ?? this.slots,
        conflicts: conflicts ?? this.conflicts,
        generatedAt: generatedAt,
        publishedAt: publishedAt ?? this.publishedAt,
        publishedBy: publishedBy ?? this.publishedBy,
      );
}
