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
  final DateTime createdAt;

  const Organization({
    required this.id,
    required this.name,
    required this.type,
    this.logoUrl,
    required this.address,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type,
    'logoUrl': logoUrl,
    'address': address,
    'createdAt': createdAt.toIso8601String(),
  };

  factory Organization.fromJson(Map<String, dynamic> json) => Organization(
    id: json['id'] as String,
    name: json['name'] as String,
    type: json['type'] as String,
    logoUrl: json['logoUrl'] as String?,
    address: json['address'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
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
  });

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
  );
}

class Participant {
  final String id;
  final String eventId;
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

  const Participant({
    required this.id,
    required this.eventId,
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
  });

  Participant copyWith({
    AthleteStatus? status,
    double? seedTimeSeconds,
    String? qrPayload,
    String? category,
  }) {
    return Participant(
      id: id,
      eventId: eventId,
      name: name,
      gender: gender,
      dob: dob,
      teamName: teamName,
      teamColorHex: teamColorHex,
      bibNumber: bibNumber,
      status: status ?? this.status,
      qrPayload: qrPayload ?? this.qrPayload,
      seedTimeSeconds: seedTimeSeconds ?? this.seedTimeSeconds,
      category: category ?? this.category,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'eventId': eventId,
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
  };

  factory Participant.fromJson(Map<String, dynamic> json) => Participant(
    id: json['id'] as String,
    eventId: json['eventId'] as String,
    name: json['name'] as String,
    gender: json['gender'] as String,
    dob: json['dob'] as String,
    teamName: json['teamName'] as String,
    teamColorHex: json['teamColorHex'] as String?,
    bibNumber: json['bibNumber'] as String,
    status: AthleteStatus.values.byName(json['status'] as String? ?? 'registered'),
    qrPayload: json['qrPayload'] as String?,
    seedTimeSeconds: (json['seedTimeSeconds'] as num?)?.toDouble(),
    category: json['category'] as String?,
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

  const Heat({
    required this.id,
    required this.raceId,
    required this.heatNumber,
    required this.lanes,
    this.status = 'SCHEDULED',
  });

  Heat copyWith({
    List<Lane>? lanes,
    String? status,
  }) => Heat(
    id: id,
    raceId: raceId,
    heatNumber: heatNumber,
    lanes: lanes ?? this.lanes,
    status: status ?? this.status,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'raceId': raceId,
    'heatNumber': heatNumber,
    'lanes': lanes.map((l) => l.toJson()).toList(),
    'status': status,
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
    AthleteStatus? status,
    int? finishTimeMillis,
    int? finishRank,
  }) => Lane(
    laneNumber: laneNumber,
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
  final DeviceRole role;
  final double batteryLevel;
  final double clockOffsetMillis;
  final double uncertaintyMillis;
  final bool isReady;
  final DateTime lastHeartbeat;

  const DeviceSession({
    required this.deviceId,
    required this.modelName,
    required this.role,
    required this.batteryLevel,
    this.clockOffsetMillis = 0.0,
    this.uncertaintyMillis = 0.0,
    this.isReady = false,
    required this.lastHeartbeat,
  });

  DeviceSession copyWith({
    double? batteryLevel,
    double? clockOffsetMillis,
    double? uncertaintyMillis,
    bool? isReady,
    DateTime? lastHeartbeat,
  }) => DeviceSession(
    deviceId: deviceId,
    modelName: modelName,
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
  });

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
