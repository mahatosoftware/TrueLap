enum DeviceRole {
  starter,
  finishCamera,
  timekeeper,
  judge,
  referee,
  scoreboard,
  controller,
}

enum RaceLifecycleState {
  draft,
  scheduled,
  deviceCheck,
  ready,
  countdown,
  started,
  inProgress,
  finished,
  evidenceReview,
  provisionalResults,
  judging,
  underDispute,
  approved,
  published,
  amended,
  restartPending,
  aborted,
  cancelled,
}

enum TimingSourceType {
  manualJudgeTap,
  infraredPhotocell,
  rfidChipMat,
  photoFinishFrame,
  certifiedHardware,
}

enum OrganizationRole {
  owner,
  admin,
  organizer,
  raceManager,
  starter,
  timingOperator,
  cameraOperator,
  judge,
  chiefJudge,
  displayOperator,
  viewer,
}

class OrganizationMember {
  final String userId;
  final String organizationId;
  final String email;
  final String displayName;
  final List<OrganizationRole> roles;
  final DateTime grantedAt;

  const OrganizationMember({
    required this.userId,
    required this.organizationId,
    required this.email,
    required this.displayName,
    required this.roles,
    required this.grantedAt,
  });

  bool hasRole(OrganizationRole role) => roles.contains(role) || roles.contains(OrganizationRole.owner);

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'organizationId': organizationId,
    'email': email,
    'displayName': displayName,
    'roles': roles.map((r) => r.name).toList(),
    'grantedAt': grantedAt.toIso8601String(),
  };

  factory OrganizationMember.fromJson(Map<String, dynamic> json) => OrganizationMember(
    userId: json['userId'] as String,
    organizationId: json['organizationId'] as String,
    email: json['email'] as String? ?? '',
    displayName: json['displayName'] as String? ?? '',
    roles: (json['roles'] as List<dynamic>?)
            ?.map((r) => OrganizationRole.values.byName(r as String))
            .toList() ??
        [OrganizationRole.viewer],
    grantedAt: json['grantedAt'] != null
        ? DateTime.parse(json['grantedAt'] as String)
        : DateTime.now(),
  );
}

enum AthleteStatus {
  registered,
  checkedIn,
  dns, // Did Not Start
  dnf, // Did Not Finish
  dsq, // Disqualified
  finished,
  withdrawn,
}

class Organization {
  final String id;
  final String name;
  final String type;
  final String? logoUrl;
  final String address;
  final String description;
  final DateTime createdAt;
  final String joinCode;
  final List<String> memberIds;
  final List<String> pendingMemberIds;
  final List<String> adminIds;
  final List<String> oneTimeCodes;
  final String createdBy;
  final bool isPendingDelete;
  final String contactInfo;
  final String status;
  final String activeTournamentId;
  final bool allowReapplyAfterRejection;

  const Organization({
    required this.id,
    required this.name,
    required this.type,
    this.logoUrl,
    required this.address,
    this.description = '',
    required this.createdAt,
    this.joinCode = '',
    this.memberIds = const [],
    this.pendingMemberIds = const [],
    this.adminIds = const [],
    this.oneTimeCodes = const [],
    this.createdBy = '',
    this.isPendingDelete = false,
    this.contactInfo = '',
    this.status = 'active',
    this.activeTournamentId = '',
    this.allowReapplyAfterRejection = true,
  });

  String get effectiveJoinCode =>
      joinCode.isNotEmpty ? joinCode : id.toUpperCase();

  String get qrPayload =>
      'truelap://org/join?orgId=$id&code=$effectiveJoinCode&name=${Uri.encodeComponent(name)}';

  Organization copyWith({
    String? id,
    String? name,
    String? type,
    String? logoUrl,
    String? address,
    String? description,
    DateTime? createdAt,
    String? joinCode,
    List<String>? memberIds,
    List<String>? pendingMemberIds,
    List<String>? adminIds,
    List<String>? oneTimeCodes,
    String? createdBy,
    bool? isPendingDelete,
    String? contactInfo,
    String? status,
    String? activeTournamentId,
    bool? allowReapplyAfterRejection,
  }) =>
      Organization(
        id: id ?? this.id,
        name: name ?? this.name,
        type: type ?? this.type,
        logoUrl: logoUrl ?? this.logoUrl,
        address: address ?? this.address,
        description: description ?? this.description,
        createdAt: createdAt ?? this.createdAt,
        joinCode: joinCode ?? this.joinCode,
        memberIds: memberIds ?? this.memberIds,
        pendingMemberIds: pendingMemberIds ?? this.pendingMemberIds,
        adminIds: adminIds ?? this.adminIds,
        oneTimeCodes: oneTimeCodes ?? this.oneTimeCodes,
        createdBy: createdBy ?? this.createdBy,
        isPendingDelete: isPendingDelete ?? this.isPendingDelete,
        contactInfo: contactInfo ?? this.contactInfo,
        status: status ?? this.status,
        activeTournamentId: activeTournamentId ?? this.activeTournamentId,
        allowReapplyAfterRejection:
            allowReapplyAfterRejection ?? this.allowReapplyAfterRejection,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type,
    'logoUrl': logoUrl,
    'address': address,
    if (description.isNotEmpty) 'description': description,
    'createdAt': createdAt.toIso8601String(),
    'joinCode': joinCode,
    'memberIds': memberIds,
    'pendingMemberIds': pendingMemberIds,
    'adminIds': adminIds,
    'oneTimeCodes': oneTimeCodes,
    'createdBy': createdBy,
    'isPendingDelete': isPendingDelete,
    'contactInfo': contactInfo,
    'status': status,
    'activeTournamentId': activeTournamentId,
    'allowReapplyAfterRejection': allowReapplyAfterRejection,
  };

  factory Organization.fromJson(Map<String, dynamic> json) => Organization(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? '',
    type: json['type'] as String? ?? 'Sports Club',
    logoUrl: json['logoUrl'] as String?,
    address: json['address'] as String? ?? '',
    description: json['description'] as String? ?? '',
    createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    joinCode: (json['joinCode'] as String? ?? '').toUpperCase(),
    memberIds: (json['memberIds'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
    pendingMemberIds: (json['pendingMemberIds'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
    adminIds: (json['adminIds'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
    oneTimeCodes: (json['oneTimeCodes'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
    createdBy: json['createdBy'] as String? ?? '',
    isPendingDelete: json['isPendingDelete'] as bool? ?? false,
    contactInfo: json['contactInfo'] as String? ?? '',
    status: json['status'] as String? ?? 'active',
    activeTournamentId: json['activeTournamentId'] as String? ?? '',
    allowReapplyAfterRejection:
        json['allowReapplyAfterRejection'] as bool? ?? true,
  );
}

enum JoinRequestStatus {
  pending,
  approved,
  rejected,
  cancelled,
}

class OrganizationJoinRequest {
  final String id;
  final String organizationId;
  final String organizationName;
  final String organizationCode;
  final String organizationType;
  final String userId;
  final String applicantName;
  final String applicantEmail;
  final String? applicantPhotoUrl;
  final JoinRequestStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String? rejectionReason;

  const OrganizationJoinRequest({
    required this.id,
    required this.organizationId,
    this.organizationName = '',
    this.organizationCode = '',
    this.organizationType = '',
    required this.userId,
    this.applicantName = '',
    this.applicantEmail = '',
    this.applicantPhotoUrl,
    this.status = JoinRequestStatus.pending,
    required this.createdAt,
    required this.updatedAt,
    this.reviewedBy,
    this.reviewedAt,
    this.rejectionReason,
  });

  bool get isPending => status == JoinRequestStatus.pending;
  bool get isApproved => status == JoinRequestStatus.approved;
  bool get isRejected => status == JoinRequestStatus.rejected;
  bool get isCancelled => status == JoinRequestStatus.cancelled;

  OrganizationJoinRequest copyWith({
    String? id,
    String? organizationId,
    String? organizationName,
    String? organizationCode,
    String? organizationType,
    String? userId,
    String? applicantName,
    String? applicantEmail,
    String? applicantPhotoUrl,
    JoinRequestStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? reviewedBy,
    DateTime? reviewedAt,
    String? rejectionReason,
  }) =>
      OrganizationJoinRequest(
        id: id ?? this.id,
        organizationId: organizationId ?? this.organizationId,
        organizationName: organizationName ?? this.organizationName,
        organizationCode: organizationCode ?? this.organizationCode,
        organizationType: organizationType ?? this.organizationType,
        userId: userId ?? this.userId,
        applicantName: applicantName ?? this.applicantName,
        applicantEmail: applicantEmail ?? this.applicantEmail,
        applicantPhotoUrl: applicantPhotoUrl ?? this.applicantPhotoUrl,
        status: status ?? this.status,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        reviewedBy: reviewedBy ?? this.reviewedBy,
        reviewedAt: reviewedAt ?? this.reviewedAt,
        rejectionReason: rejectionReason ?? this.rejectionReason,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'organizationId': organizationId,
        'organizationName': organizationName,
        'organizationCode': organizationCode,
        'organizationType': organizationType,
        'userId': userId,
        'applicantName': applicantName,
        'applicantEmail': applicantEmail,
        if (applicantPhotoUrl != null) 'applicantPhotoUrl': applicantPhotoUrl,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        if (reviewedBy != null) 'reviewedBy': reviewedBy,
        if (reviewedAt != null) 'reviewedAt': reviewedAt!.toIso8601String(),
        if (rejectionReason != null) 'rejectionReason': rejectionReason,
      };

  static DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw);
    try {
      // Handle Firestore Timestamp without importing cloud_firestore here
      final dynamic dt = (raw as dynamic).toDate();
      if (dt is DateTime) return dt;
    } catch (_) {}
    return null;
  }

  factory OrganizationJoinRequest.fromJson(Map<String, dynamic> json) {
    final created = _parseDate(json['createdAt']) ?? DateTime.now();
    return OrganizationJoinRequest(
      id: json['id'] as String? ?? '',
      organizationId: json['organizationId'] as String? ?? '',
      organizationName: json['organizationName'] as String? ?? '',
      organizationCode: json['organizationCode'] as String? ?? '',
      organizationType: json['organizationType'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      applicantName: json['applicantName'] as String? ?? '',
      applicantEmail: json['applicantEmail'] as String? ?? '',
      applicantPhotoUrl: json['applicantPhotoUrl'] as String?,
      status: JoinRequestStatus.values.firstWhere(
        (s) => s.name == (json['status'] as String?),
        orElse: () => JoinRequestStatus.pending,
      ),
      createdAt: created,
      updatedAt: _parseDate(json['updatedAt']) ?? created,
      reviewedBy: json['reviewedBy'] as String?,
      reviewedAt: _parseDate(json['reviewedAt']),
      rejectionReason: json['rejectionReason'] as String?,
    );
  }
}

class Event {
  final String id;
  final String orgId;
  final String name;
  final String venue;
  final int laneCount;
  final DateTime startDate;
  final DateTime endDate;
  final String timezone;
  final String status;
  final Map<int, int> scoringRules;
  final String? sessionPin;

  const Event({
    required this.id,
    required this.orgId,
    required this.name,
    required this.venue,
    this.laneCount = 8,
    required this.startDate,
    required this.endDate,
    this.timezone = 'Asia/Kolkata',
    this.status = 'DRAFT',
    this.scoringRules = const {1: 10, 2: 7, 3: 5, 4: 3, 5: 1},
    this.sessionPin,
  });

  /// Deterministically derives or returns the 6-digit session PIN tied to this event.
  String get effectiveSessionPin {
    if (sessionPin != null && sessionPin!.trim().isNotEmpty) {
      return sessionPin!.trim();
    }
    final hash = (id.hashCode.abs() % 900000) + 100000;
    return hash.toString();
  }

  Event copyWith({
    String? id,
    String? orgId,
    String? name,
    String? venue,
    int? laneCount,
    DateTime? startDate,
    DateTime? endDate,
    String? timezone,
    String? status,
    Map<int, int>? scoringRules,
    String? sessionPin,
  }) {
    return Event(
      id: id ?? this.id,
      orgId: orgId ?? this.orgId,
      name: name ?? this.name,
      venue: venue ?? this.venue,
      laneCount: laneCount ?? this.laneCount,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      timezone: timezone ?? this.timezone,
      status: status ?? this.status,
      scoringRules: scoringRules ?? this.scoringRules,
      sessionPin: sessionPin ?? this.sessionPin,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'orgId': orgId,
    'name': name,
    'venue': venue,
    'laneCount': laneCount,
    'startDate': startDate.toIso8601String(),
    'endDate': endDate.toIso8601String(),
    'timezone': timezone,
    'status': status,
    'scoringRules': scoringRules.map((k, v) => MapEntry(k.toString(), v)),
    'sessionPin': effectiveSessionPin,
  };

  factory Event.fromJson(Map<String, dynamic> json) => Event(
    id: json['id'] as String,
    orgId: json['orgId'] as String,
    name: json['name'] as String,
    venue: json['venue'] as String,
    laneCount: json['laneCount'] as int? ?? 8,
    startDate: DateTime.parse(json['startDate'] as String),
    endDate: DateTime.parse(json['endDate'] as String),
    timezone: json['timezone'] as String? ?? 'Asia/Kolkata',
    status: json['status'] as String? ?? 'DRAFT',
    scoringRules: (json['scoringRules'] as Map<String, dynamic>?)?.map(
          (k, v) => MapEntry(int.parse(k), v as int),
        ) ??
        const {1: 10, 2: 7, 3: 5, 4: 3, 5: 1},
    sessionPin: json['sessionPin'] as String?,
  );
}

class EventCategory {
  final String id;
  final String eventId;
  final String name;
  final String sportType;
  final int? ageMinYears;
  final int? ageMaxYears;
  final String genderEligibility; // 'Male', 'Female', 'Open'
  final String? description;

  const EventCategory({
    required this.id,
    required this.eventId,
    required this.name,
    this.sportType = 'ATHLETICS',
    this.ageMinYears,
    this.ageMaxYears,
    this.genderEligibility = 'Open',
    this.description,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'eventId': eventId,
    'name': name,
    'sportType': sportType,
    'ageMinYears': ageMinYears,
    'ageMaxYears': ageMaxYears,
    'genderEligibility': genderEligibility,
    'description': description,
  };

  factory EventCategory.fromJson(Map<String, dynamic> json) => EventCategory(
    id: json['id'] as String,
    eventId: json['eventId'] as String,
    name: json['name'] as String,
    sportType: json['sportType'] as String? ?? 'ATHLETICS',
    ageMinYears: json['ageMinYears'] as int?,
    ageMaxYears: json['ageMaxYears'] as int?,
    genderEligibility: json['genderEligibility'] as String? ?? 'Open',
    description: json['description'] as String?,
  );
}

class TrackConfiguration {
  final String id;
  final String eventId;
  final int trackNumber;
  final String name;
  final bool isAvailable;
  final String? assignedTimingDeviceId;

  const TrackConfiguration({
    required this.id,
    required this.eventId,
    required this.trackNumber,
    required this.name,
    this.isAvailable = true,
    this.assignedTimingDeviceId,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'eventId': eventId,
    'trackNumber': trackNumber,
    'name': name,
    'isAvailable': isAvailable,
    'assignedTimingDeviceId': assignedTimingDeviceId,
  };

  factory TrackConfiguration.fromJson(Map<String, dynamic> json) => TrackConfiguration(
    id: json['id'] as String,
    eventId: json['eventId'] as String,
    trackNumber: json['trackNumber'] as int,
    name: json['name'] as String? ?? 'Track ${json['trackNumber']}',
    isAvailable: json['isAvailable'] as bool? ?? true,
    assignedTimingDeviceId: json['assignedTimingDeviceId'] as String?,
  );
}

enum QualificationType {
  topNPerHeat,
  fastestOverall,
  topNPlusFastestRemaining,
  directFinal,
  manualJudge,
}

class QualificationRule {
  final QualificationType type;
  final int qualifiersPerHeat; // e.g. Top 2 (Q)
  final int fastestAdditionalCount; // e.g. Next 4 fastest (q)
  final int totalTargetFinalists;

  const QualificationRule({
    this.type = QualificationType.topNPlusFastestRemaining,
    this.qualifiersPerHeat = 2,
    this.fastestAdditionalCount = 4,
    this.totalTargetFinalists = 8,
  });

  Map<String, dynamic> toJson() => {
    'type': type.name,
    'qualifiersPerHeat': qualifiersPerHeat,
    'fastestAdditionalCount': fastestAdditionalCount,
    'totalTargetFinalists': totalTargetFinalists,
  };

  factory QualificationRule.fromJson(Map<String, dynamic> json) => QualificationRule(
    type: QualificationType.values.byName(json['type'] as String? ?? 'topNPlusFastestRemaining'),
    qualifiersPerHeat: json['qualifiersPerHeat'] as int? ?? 2,
    fastestAdditionalCount: json['fastestAdditionalCount'] as int? ?? 4,
    totalTargetFinalists: json['totalTargetFinalists'] as int? ?? 8,
  );
}

enum RoundType {
  preliminary,
  quarterFinal,
  semiFinal,
  finalRound,
  consolationFinal,
}

class RoundProgression {
  final String roundId;
  final String raceId;
  final RoundType roundType;
  final int roundNumber;
  final int heatsCount;
  final QualificationRule qualificationRule;
  final String status;

  const RoundProgression({
    required this.roundId,
    required this.raceId,
    required this.roundType,
    required this.roundNumber,
    required this.heatsCount,
    this.qualificationRule = const QualificationRule(),
    this.status = 'SCHEDULED',
  });

  Map<String, dynamic> toJson() => {
    'roundId': roundId,
    'raceId': raceId,
    'roundType': roundType.name,
    'roundNumber': roundNumber,
    'heatsCount': heatsCount,
    'qualificationRule': qualificationRule.toJson(),
    'status': status,
  };

  factory RoundProgression.fromJson(Map<String, dynamic> json) => RoundProgression(
    roundId: json['roundId'] as String,
    raceId: json['raceId'] as String,
    roundType: RoundType.values.byName(json['roundType'] as String? ?? 'preliminary'),
    roundNumber: json['roundNumber'] as int? ?? 1,
    heatsCount: json['heatsCount'] as int? ?? 1,
    qualificationRule: json['qualificationRule'] != null
        ? QualificationRule.fromJson(json['qualificationRule'] as Map<String, dynamic>)
        : const QualificationRule(),
    status: json['status'] as String? ?? 'SCHEDULED',
  );
}

enum DisplayScreenMode {
  welcome,
  upcomingRace,
  lineup,
  runningClock,
  heatResults,
  consolidatedResults,
  finalists,
  medalTable,
  teamLeaderboard,
  customBanner,
}

class DisplaySession {
  final String id;
  final String eventId;
  final String? activeRaceId;
  final String? activeHeatId;
  final DisplayScreenMode activeScreenMode;
  final bool autoRotate;
  final int rotationIntervalSeconds;
  final DateTime updatedAt;
  final String? operatorUserId;

  const DisplaySession({
    required this.id,
    required this.eventId,
    this.activeRaceId,
    this.activeHeatId,
    this.activeScreenMode = DisplayScreenMode.welcome,
    this.autoRotate = false,
    this.rotationIntervalSeconds = 15,
    required this.updatedAt,
    this.operatorUserId,
  });

  DisplaySession copyWith({
    String? activeRaceId,
    String? activeHeatId,
    DisplayScreenMode? activeScreenMode,
    bool? autoRotate,
    int? rotationIntervalSeconds,
    DateTime? updatedAt,
    String? operatorUserId,
  }) => DisplaySession(
    id: id,
    eventId: eventId,
    activeRaceId: activeRaceId ?? this.activeRaceId,
    activeHeatId: activeHeatId ?? this.activeHeatId,
    activeScreenMode: activeScreenMode ?? this.activeScreenMode,
    autoRotate: autoRotate ?? this.autoRotate,
    rotationIntervalSeconds: rotationIntervalSeconds ?? this.rotationIntervalSeconds,
    updatedAt: updatedAt ?? this.updatedAt,
    operatorUserId: operatorUserId ?? this.operatorUserId,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'eventId': eventId,
    'activeRaceId': activeRaceId,
    'activeHeatId': activeHeatId,
    'activeScreenMode': activeScreenMode.name,
    'autoRotate': autoRotate,
    'rotationIntervalSeconds': rotationIntervalSeconds,
    'updatedAt': updatedAt.toIso8601String(),
    'operatorUserId': operatorUserId,
  };

  factory DisplaySession.fromJson(Map<String, dynamic> json) => DisplaySession(
    id: json['id'] as String,
    eventId: json['eventId'] as String,
    activeRaceId: json['activeRaceId'] as String?,
    activeHeatId: json['activeHeatId'] as String?,
    activeScreenMode: DisplayScreenMode.values.byName(json['activeScreenMode'] as String? ?? 'welcome'),
    autoRotate: json['autoRotate'] as bool? ?? false,
    rotationIntervalSeconds: json['rotationIntervalSeconds'] as int? ?? 15,
    updatedAt: json['updatedAt'] != null
        ? DateTime.parse(json['updatedAt'] as String)
        : DateTime.now(),
    operatorUserId: json['operatorUserId'] as String?,
  );
}

class Participant {
  final String id;
  final String eventId;
  final String? organizationId;
  final String athleteId;
  final String name;
  final String gender;
  final String dob;
  final String teamName;
  final String? teamColorHex;
  final String bibNumber;
  final AthleteStatus status;
  final String? qrPayload;
  final double? seedTimeSeconds;
  final String? category;
  final String? contactPhone;
  final String? contactEmail;
  final String nominationSource; // 'manual' | 'csvImport' | 'excelImport' | 'onlinePortal'
  final String registrationStatus; // 'active' | 'pending' | 'withdrawn' | 'disqualified'

  const Participant({
    required this.id,
    required this.eventId,
    this.organizationId,
    this.athleteId = '',
    required this.name,
    required this.gender,
    required this.dob,
    required this.teamName,
    this.teamColorHex,
    required this.bibNumber,
    this.status = AthleteStatus.registered,
    this.qrPayload,
    this.seedTimeSeconds,
    this.category,
    this.contactPhone,
    this.contactEmail,
    this.nominationSource = 'manual',
    this.registrationStatus = 'active',
  });

  /// Returns the explicit unique athlete identifier, falling back to `id` if unset.
  String get effectiveAthleteId => athleteId.isNotEmpty ? athleteId : id;

  Participant copyWith({
    String? organizationId,
    String? athleteId,
    String? name,
    String? gender,
    String? dob,
    String? teamName,
    String? teamColorHex,
    String? bibNumber,
    AthleteStatus? status,
    double? seedTimeSeconds,
    String? qrPayload,
    String? category,
    String? contactPhone,
    String? contactEmail,
    String? nominationSource,
    String? registrationStatus,
  }) {
    return Participant(
      id: id,
      eventId: eventId,
      organizationId: organizationId ?? this.organizationId,
      athleteId: athleteId ?? this.athleteId,
      name: name ?? this.name,
      gender: gender ?? this.gender,
      dob: dob ?? this.dob,
      teamName: teamName ?? this.teamName,
      teamColorHex: teamColorHex ?? this.teamColorHex,
      bibNumber: bibNumber ?? this.bibNumber,
      status: status ?? this.status,
      qrPayload: qrPayload ?? this.qrPayload,
      seedTimeSeconds: seedTimeSeconds ?? this.seedTimeSeconds,
      category: category ?? this.category,
      contactPhone: contactPhone ?? this.contactPhone,
      contactEmail: contactEmail ?? this.contactEmail,
      nominationSource: nominationSource ?? this.nominationSource,
      registrationStatus: registrationStatus ?? this.registrationStatus,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'eventId': eventId,
    if (organizationId != null) 'organizationId': organizationId,
    if (athleteId.isNotEmpty) 'athleteId': athleteId,
    'name': name,
    'gender': gender,
    'dob': dob,
    'teamName': teamName,
    'teamColorHex': teamColorHex,
    'bibNumber': bibNumber,
    'status': status.name,
    'qrPayload': qrPayload,
    'seedTimeSeconds': seedTimeSeconds,
    if (category != null) 'category': category,
    if (contactPhone != null) 'contactPhone': contactPhone,
    if (contactEmail != null) 'contactEmail': contactEmail,
    'nominationSource': nominationSource,
    'registrationStatus': registrationStatus,
  };

  factory Participant.fromJson(Map<String, dynamic> json) => Participant(
    id: json['id'] as String,
    eventId: json['eventId'] as String? ?? '',
    organizationId: json['organizationId'] as String?,
    athleteId: json['athleteId'] as String? ?? '',
    name: json['name'] as String,
    gender: json['gender'] as String,
    dob: json['dob'] as String? ?? '',
    teamName: json['teamName'] as String,
    teamColorHex: json['teamColorHex'] as String?,
    bibNumber: json['bibNumber'] as String,
    status: AthleteStatus.values.byName(json['status'] as String? ?? 'registered'),
    qrPayload: json['qrPayload'] as String?,
    seedTimeSeconds: (json['seedTimeSeconds'] as num?)?.toDouble(),
    category: json['category'] as String?,
    contactPhone: json['contactPhone'] as String?,
    contactEmail: json['contactEmail'] as String?,
    nominationSource: json['nominationSource'] as String? ?? 'manual',
    registrationStatus: json['registrationStatus'] as String? ?? 'active',
  );
}

class Team {
  final String id;
  final String eventId;
  final String name;
  final String colorHex;
  final int totalPoints;
  final int goldCount;
  final int silverCount;
  final int bronzeCount;

  const Team({
    required this.id,
    required this.eventId,
    required this.name,
    required this.colorHex,
    this.totalPoints = 0,
    this.goldCount = 0,
    this.silverCount = 0,
    this.bronzeCount = 0,
  });

  Team copyWith({
    int? totalPoints,
    int? goldCount,
    int? silverCount,
    int? bronzeCount,
  }) => Team(
    id: id,
    eventId: eventId,
    name: name,
    colorHex: colorHex,
    totalPoints: totalPoints ?? this.totalPoints,
    goldCount: goldCount ?? this.goldCount,
    silverCount: silverCount ?? this.silverCount,
    bronzeCount: bronzeCount ?? this.bronzeCount,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'eventId': eventId,
    'name': name,
    'colorHex': colorHex,
    'totalPoints': totalPoints,
    'goldCount': goldCount,
    'silverCount': silverCount,
    'bronzeCount': bronzeCount,
  };

  factory Team.fromJson(Map<String, dynamic> json) => Team(
    id: json['id'] as String,
    eventId: json['eventId'] as String,
    name: json['name'] as String,
    colorHex: json['colorHex'] as String,
    totalPoints: (json['totalPoints'] as num?)?.toInt() ?? 0,
    goldCount: (json['goldCount'] as num?)?.toInt() ?? 0,
    silverCount: (json['silverCount'] as num?)?.toInt() ?? 0,
    bronzeCount: (json['bronzeCount'] as num?)?.toInt() ?? 0,
  );
}

class Race {
  final String id;
  final String eventId;
  final String sportType; // 'ATHLETICS', 'FUN_RACE', 'SWIMMING'
  final String category; // 'Boys U-16', 'Girls Open'
  final String discipline; // '100m', '400m', 'Sack Race'
  final int distanceMeters;
  final RaceLifecycleState state;
  final int attemptNumber;
  final String? activeHeatId;

  const Race({
    required this.id,
    required this.eventId,
    required this.sportType,
    required this.category,
    required this.discipline,
    required this.distanceMeters,
    this.state = RaceLifecycleState.draft,
    this.attemptNumber = 1,
    this.activeHeatId,
  });

  Race copyWith({
    RaceLifecycleState? state,
    int? attemptNumber,
    String? activeHeatId,
  }) => Race(
    id: id,
    eventId: eventId,
    sportType: sportType,
    category: category,
    discipline: discipline,
    distanceMeters: distanceMeters,
    state: state ?? this.state,
    attemptNumber: attemptNumber ?? this.attemptNumber,
    activeHeatId: activeHeatId ?? this.activeHeatId,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'eventId': eventId,
    'sportType': sportType,
    'category': category,
    'discipline': discipline,
    'distanceMeters': distanceMeters,
    'state': state.name,
    'attemptNumber': attemptNumber,
    'activeHeatId': activeHeatId,
  };

  factory Race.fromJson(Map<String, dynamic> json) => Race(
    id: json['id'] as String,
    eventId: json['eventId'] as String,
    sportType: json['sportType'] as String? ?? 'ATHLETICS',
    category: json['category'] as String? ?? '',
    discipline: json['discipline'] as String? ?? '',
    distanceMeters: (json['distanceMeters'] as num?)?.toInt() ?? 100,
    state: RaceLifecycleState.values.byName(json['state'] as String? ?? 'draft'),
    attemptNumber: (json['attemptNumber'] as num?)?.toInt() ?? 1,
    activeHeatId: json['activeHeatId'] as String?,
  );
}

class Heat {
  final String id;
  final String raceId;
  final int heatNumber;
  final List<Lane> lanes;
  final String status;
  final String? roundId;
  final RoundType? roundType;
  final int? totalHeats;
  final DateTime? scheduledStartTime;
  final bool isLocked;
  final String? workflowStatus;

  const Heat({
    required this.id,
    required this.raceId,
    required this.heatNumber,
    required this.lanes,
    this.status = 'SCHEDULED',
    this.roundId,
    this.roundType,
    this.totalHeats,
    this.scheduledStartTime,
    this.isLocked = false,
    this.workflowStatus,
  });

  Heat copyWith({
    String? id,
    List<Lane>? lanes,
    String? status,
    String? roundId,
    RoundType? roundType,
    int? totalHeats,
    DateTime? scheduledStartTime,
    bool? isLocked,
    String? workflowStatus,
  }) => Heat(
    id: id ?? this.id,
    raceId: raceId,
    heatNumber: heatNumber,
    lanes: lanes ?? this.lanes,
    status: status ?? this.status,
    roundId: roundId ?? this.roundId,
    roundType: roundType ?? this.roundType,
    totalHeats: totalHeats ?? this.totalHeats,
    scheduledStartTime: scheduledStartTime ?? this.scheduledStartTime,
    isLocked: isLocked ?? this.isLocked,
    workflowStatus: workflowStatus ?? this.workflowStatus,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'raceId': raceId,
    'heatNumber': heatNumber,
    'lanes': lanes.map((l) => l.toJson()).toList(),
    'status': status,
    if (roundId != null) 'roundId': roundId,
    if (roundType != null) 'roundType': roundType!.name,
    if (totalHeats != null) 'totalHeats': totalHeats,
    if (scheduledStartTime != null) 'scheduledStartTime': scheduledStartTime!.toIso8601String(),
    'isLocked': isLocked,
    if (workflowStatus != null) 'workflowStatus': workflowStatus,
  };

  factory Heat.fromJson(Map<String, dynamic> json) => Heat(
    id: json['id'] as String,
    raceId: json['raceId'] as String,
    heatNumber: (json['heatNumber'] as num?)?.toInt() ?? 1,
    lanes: (json['lanes'] as List<dynamic>?)
            ?.map((l) => Lane.fromJson(l as Map<String, dynamic>))
            .toList() ??
        const [],
    status: json['status'] as String? ?? 'SCHEDULED',
    roundId: json['roundId'] as String?,
    roundType: json['roundType'] != null ? RoundType.values.byName(json['roundType'] as String) : null,
    totalHeats: (json['totalHeats'] as num?)?.toInt(),
    scheduledStartTime: json['scheduledStartTime'] != null ? DateTime.parse(json['scheduledStartTime'] as String) : null,
    isLocked: json['isLocked'] as bool? ?? false,
    workflowStatus: json['workflowStatus'] as String?,
  );
}

class Lane {
  final int laneNumber;
  final String participantId;
  final String participantName;
  final String bibNumber;
  final String teamName;
  final String? teamColorHex;
  final AthleteStatus status;
  final int? finishTimeMillis;
  final int? finishRank;

  const Lane({
    required this.laneNumber,
    required this.participantId,
    required this.participantName,
    required this.bibNumber,
    required this.teamName,
    this.teamColorHex,
    this.status = AthleteStatus.checkedIn,
    this.finishTimeMillis,
    this.finishRank,
  });

  Lane copyWith({
    int? laneNumber,
    AthleteStatus? status,
    int? finishTimeMillis,
    int? finishRank,
  }) => Lane(
    laneNumber: laneNumber ?? this.laneNumber,
    participantId: participantId,
    participantName: participantName,
    bibNumber: bibNumber,
    teamName: teamName,
    teamColorHex: teamColorHex,
    status: status ?? this.status,
    finishTimeMillis: finishTimeMillis ?? this.finishTimeMillis,
    finishRank: finishRank ?? this.finishRank,
  );

  Map<String, dynamic> toJson() => {
    'laneNumber': laneNumber,
    'participantId': participantId,
    'participantName': participantName,
    'bibNumber': bibNumber,
    'teamName': teamName,
    'teamColorHex': teamColorHex,
    'status': status.name,
    'finishTimeMillis': finishTimeMillis,
    'finishRank': finishRank,
  };

  factory Lane.fromJson(Map<String, dynamic> json) => Lane(
    laneNumber: (json['laneNumber'] as num?)?.toInt() ?? 1,
    participantId: json['participantId'] as String? ?? '',
    participantName: json['participantName'] as String? ?? '',
    bibNumber: json['bibNumber'] as String? ?? '',
    teamName: json['teamName'] as String? ?? '',
    teamColorHex: json['teamColorHex'] as String?,
    status: AthleteStatus.values.byName(json['status'] as String? ?? 'checkedIn'),
    finishTimeMillis: (json['finishTimeMillis'] as num?)?.toInt(),
    finishRank: (json['finishRank'] as num?)?.toInt(),
  );
}

class DeviceSession {
  final String deviceId;
  final String modelName;
  final String? operatorName;
  final DeviceRole role;
  final double batteryLevel;
  final double clockOffsetMillis;
  final double uncertaintyMillis;
  final bool isReady;
  final DateTime lastHeartbeat;

  const DeviceSession({
    required this.deviceId,
    required this.modelName,
    this.operatorName,
    required this.role,
    required this.batteryLevel,
    this.clockOffsetMillis = 0.0,
    this.uncertaintyMillis = 0.0,
    this.isReady = false,
    required this.lastHeartbeat,
  });

  DeviceSession copyWith({
    String? operatorName,
    double? batteryLevel,
    double? clockOffsetMillis,
    double? uncertaintyMillis,
    bool? isReady,
    DateTime? lastHeartbeat,
  }) => DeviceSession(
    deviceId: deviceId,
    modelName: modelName,
    operatorName: operatorName ?? this.operatorName,
    role: role,
    batteryLevel: batteryLevel ?? this.batteryLevel,
    clockOffsetMillis: clockOffsetMillis ?? this.clockOffsetMillis,
    uncertaintyMillis: uncertaintyMillis ?? this.uncertaintyMillis,
    isReady: isReady ?? this.isReady,
    lastHeartbeat: lastHeartbeat ?? this.lastHeartbeat,
  );

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'modelName': modelName,
    if (operatorName != null) 'operatorName': operatorName,
    'role': role.name,
    'batteryLevel': batteryLevel,
    'clockOffsetMillis': clockOffsetMillis,
    'uncertaintyMillis': uncertaintyMillis,
    'isReady': isReady,
    'lastHeartbeat': lastHeartbeat.toIso8601String(),
  };

  factory DeviceSession.fromJson(Map<String, dynamic> json) => DeviceSession(
    deviceId: json['deviceId'] as String,
    modelName: json['modelName'] as String? ?? '',
    operatorName: json['operatorName'] as String?,
    role: DeviceRole.values.byName(json['role'] as String? ?? 'timekeeper'),
    batteryLevel: (json['batteryLevel'] as num?)?.toDouble() ?? 1.0,
    clockOffsetMillis: (json['clockOffsetMillis'] as num?)?.toDouble() ?? 0.0,
    uncertaintyMillis: (json['uncertaintyMillis'] as num?)?.toDouble() ?? 0.0,
    isReady: json['isReady'] as bool? ?? false,
    lastHeartbeat: DateTime.parse(json['lastHeartbeat'] as String),
  );
}

class TimingObservation {
  final String id;
  final String raceId;
  final String heatId;
  final int laneNumber;
  final String bibNumber;
  final TimingSourceType source;
  final int elapsedMillis;
  final double uncertaintyMillis;
  final DateTime recordedAt;

  const TimingObservation({
    required this.id,
    required this.raceId,
    required this.heatId,
    required this.laneNumber,
    required this.bibNumber,
    required this.source,
    required this.elapsedMillis,
    required this.uncertaintyMillis,
    required this.recordedAt,
  });

  bool overlapsWith(TimingObservation other) {
    final lowerA = elapsedMillis - uncertaintyMillis;
    final upperA = elapsedMillis + uncertaintyMillis;
    final lowerB = other.elapsedMillis - other.uncertaintyMillis;
    final upperB = other.elapsedMillis + other.uncertaintyMillis;

    return !(upperA < lowerB || upperB < lowerA);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'raceId': raceId,
    'heatId': heatId,
    'laneNumber': laneNumber,
    'bibNumber': bibNumber,
    'source': source.name,
    'elapsedMillis': elapsedMillis,
    'uncertaintyMillis': uncertaintyMillis,
    'recordedAt': recordedAt.toIso8601String(),
  };

  factory TimingObservation.fromJson(Map<String, dynamic> json) => TimingObservation(
    id: json['id'] as String,
    raceId: json['raceId'] as String,
    heatId: json['heatId'] as String,
    laneNumber: (json['laneNumber'] as num?)?.toInt() ?? 1,
    bibNumber: json['bibNumber'] as String? ?? '',
    source: TimingSourceType.values.byName(json['source'] as String? ?? 'manualJudgeTap'),
    elapsedMillis: (json['elapsedMillis'] as num?)?.toInt() ?? 0,
    uncertaintyMillis: (json['uncertaintyMillis'] as num?)?.toDouble() ?? 0.0,
    recordedAt: DateTime.parse(json['recordedAt'] as String),
  );
}

class RankedAthlete {
  final int rank;
  final int laneNumber;
  final String bibNumber;
  final String participantName;
  final String teamName;
  final int elapsedMillis;
  final String formattedTime;
  final AthleteStatus status;
  final int points;
  final String? qualificationMark;
  final String? remark;

  const RankedAthlete({
    required this.rank,
    required this.laneNumber,
    required this.bibNumber,
    required this.participantName,
    required this.teamName,
    required this.elapsedMillis,
    required this.formattedTime,
    this.status = AthleteStatus.finished,
    this.points = 0,
    this.qualificationMark,
    this.remark,
  });

  RankedAthlete copyWith({
    int? rank,
    int? laneNumber,
    String? bibNumber,
    String? participantName,
    String? teamName,
    int? elapsedMillis,
    String? formattedTime,
    AthleteStatus? status,
    int? points,
    String? qualificationMark,
    String? remark,
  }) => RankedAthlete(
    rank: rank ?? this.rank,
    laneNumber: laneNumber ?? this.laneNumber,
    bibNumber: bibNumber ?? this.bibNumber,
    participantName: participantName ?? this.participantName,
    teamName: teamName ?? this.teamName,
    elapsedMillis: elapsedMillis ?? this.elapsedMillis,
    formattedTime: formattedTime ?? this.formattedTime,
    status: status ?? this.status,
    points: points ?? this.points,
    qualificationMark: qualificationMark ?? this.qualificationMark,
    remark: remark ?? this.remark,
  );

  Map<String, dynamic> toJson() => {
    'rank': rank,
    'laneNumber': laneNumber,
    'bibNumber': bibNumber,
    'participantName': participantName,
    'teamName': teamName,
    'elapsedMillis': elapsedMillis,
    'formattedTime': formattedTime,
    'status': status.name,
    'points': points,
    if (qualificationMark != null) 'qualificationMark': qualificationMark,
    if (remark != null) 'remark': remark,
  };

  factory RankedAthlete.fromJson(Map<String, dynamic> json) => RankedAthlete(
    rank: (json['rank'] as num?)?.toInt() ?? 1,
    laneNumber: (json['laneNumber'] as num?)?.toInt() ?? 1,
    bibNumber: json['bibNumber'] as String? ?? '',
    participantName: json['participantName'] as String? ?? '',
    teamName: json['teamName'] as String? ?? '',
    elapsedMillis: (json['elapsedMillis'] as num?)?.toInt() ?? 0,
    formattedTime: json['formattedTime'] as String? ?? '',
    status: AthleteStatus.values.byName(json['status'] as String? ?? 'finished'),
    points: (json['points'] as num?)?.toInt() ?? 0,
    qualificationMark: json['qualificationMark'] as String?,
    remark: json['remark'] as String?,
  );
}

class OfficialResult {
  final String id;
  final String raceId;
  final String heatId;
  final int version;
  final List<RankedAthlete> rankings;
  final String refereeUserId;
  final String refereeSignature;
  final DateTime signedAt;
  final bool isPublished;

  const OfficialResult({
    required this.id,
    required this.raceId,
    required this.heatId,
    required this.version,
    required this.rankings,
    required this.refereeUserId,
    required this.refereeSignature,
    required this.signedAt,
    this.isPublished = false,
  });

  OfficialResult copyWith({
    int? version,
    List<RankedAthlete>? rankings,
    String? refereeUserId,
    String? refereeSignature,
    DateTime? signedAt,
    bool? isPublished,
  }) =>
      OfficialResult(
        id: id,
        raceId: raceId,
        heatId: heatId,
        version: version ?? this.version,
        rankings: rankings ?? this.rankings,
        refereeUserId: refereeUserId ?? this.refereeUserId,
        refereeSignature: refereeSignature ?? this.refereeSignature,
        signedAt: signedAt ?? this.signedAt,
        isPublished: isPublished ?? this.isPublished,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'raceId': raceId,
    'heatId': heatId,
    'version': version,
    'rankings': rankings.map((r) => r.toJson()).toList(),
    'refereeUserId': refereeUserId,
    'refereeSignature': refereeSignature,
    'signedAt': signedAt.toIso8601String(),
    'isPublished': isPublished,
  };

  factory OfficialResult.fromJson(Map<String, dynamic> json) => OfficialResult(
    id: json['id'] as String,
    raceId: json['raceId'] as String,
    heatId: json['heatId'] as String,
    version: (json['version'] as num?)?.toInt() ?? 1,
    rankings: (json['rankings'] as List<dynamic>?)
            ?.map((r) => RankedAthlete.fromJson(r as Map<String, dynamic>))
            .toList() ??
        const [],
    refereeUserId: json['refereeUserId'] as String? ?? '',
    refereeSignature: json['refereeSignature'] as String? ?? '',
    signedAt: DateTime.parse(json['signedAt'] as String),
    isPublished: json['isPublished'] as bool? ?? false,
  );
}
