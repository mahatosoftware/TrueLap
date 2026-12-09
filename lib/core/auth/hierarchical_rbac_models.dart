/// Hierarchical Role-Based Access Control (RBAC) models for TrueLap.
///
/// Architectural principle:
/// - Organization = Membership and Governance
/// - Tournament = Competition Management
/// - Race = Operational Responsibility
library;

/// Organization-level governance roles.
/// Never include race-execution roles (Starter, Finish Line Recorder, Lap Recorder, Judge) here.
enum OrgRole {
  owner,
  admin,
  member,
  viewer,
}

enum OrgMembershipStatus {
  active,
  suspended,
  removed,
}

enum OrgInvitationStatus {
  pending,
  accepted,
  expired,
  revoked,
}

/// Tournament-level competition management roles.
enum TournamentScopeRole {
  owner,
  admin,
  manager,
  coordinator,
  displayOperator,
  viewer,
}

/// Race-level execution & officiating roles.
enum RaceRole {
  starter,
  finishLineRecorder,
  lapRecorder,
  raceJudge,
  raceOperator,
  raceViewer,
}

enum RaceAssignmentStatus {
  active,
  removed,
}

enum RaceReadinessState {
  ready,
  missingOfficials,
  assignmentConflict,
  awaitingApproval,
}

/// Granular permissions across Organization, Tournament, and Race scopes.
class HierarchicalPermissions {
  // Organization Governance
  static const String orgView = 'org.view';
  static const String orgEdit = 'org.edit';
  static const String orgManageMembers = 'org.members.manage';
  static const String orgAssignRoles = 'org.roles.assign';
  static const String orgCreateTournament = 'org.tournament.create';
  static const String orgManageSettings = 'org.settings.manage';
  static const String orgTransferOwnership = 'org.ownership.transfer';
  static const String orgDelete = 'org.delete';

  // Tournament Competition Management
  static const String tournamentView = 'tournament.view';
  static const String tournamentManageSettings = 'tournament.settings.manage';
  static const String tournamentManageCategories = 'tournament.categories.manage';
  static const String tournamentManageParticipants = 'tournament.participants.manage';
  static const String tournamentCreateRaces = 'tournament.races.create';
  static const String tournamentManageSchedule = 'tournament.schedule.manage';
  static const String tournamentManageMembers = 'tournament.members.manage';
  static const String tournamentAssignOfficials = 'tournament.officials.assign';
  static const String tournamentArchive = 'tournament.archive';
  static const String tournamentTransferOwnership = 'tournament.ownership.transfer';
  static const String tournamentOperateScoreboard = 'tournament.scoreboard.operate';
  static const String tournamentPublishResults = 'tournament.results.publish';
  static const String tournamentApproveResults = 'tournament.results.approve';

  // Race Operational Execution (must be scoped to specific raceId!)
  static const String raceView = 'race.view';
  static const String raceStart = 'race.start';
  static const String raceTriggerTiming = 'race.timing.trigger';
  static const String raceCaptureFinish = 'race.finish.capture';
  static const String raceRecordLaps = 'race.laps.record';
  static const String raceJudgeValidate = 'race.judge.validate';
  static const String raceJudgeApprove = 'race.judge.approve';
  static const String raceJudgeCorrect = 'race.judge.correct';
  static const String raceOperateConsole = 'race.console.operate';

  static const Map<OrgRole, Set<String>> orgRolePermissions = {
    OrgRole.owner: {
      orgView,
      orgEdit,
      orgManageMembers,
      orgAssignRoles,
      orgCreateTournament,
      orgManageSettings,
      orgTransferOwnership,
      orgDelete,
    },
    OrgRole.admin: {
      orgView,
      orgEdit,
      orgManageMembers,
      orgAssignRoles,
      orgCreateTournament,
      orgManageSettings,
    },
    OrgRole.member: {
      orgView,
    },
    OrgRole.viewer: {
      orgView,
    },
  };

  static const Map<TournamentScopeRole, Set<String>> tournamentRolePermissions = {
    TournamentScopeRole.owner: {
      tournamentView,
      tournamentManageSettings,
      tournamentManageCategories,
      tournamentManageParticipants,
      tournamentCreateRaces,
      tournamentManageSchedule,
      tournamentManageMembers,
      tournamentAssignOfficials,
      tournamentArchive,
      tournamentTransferOwnership,
      tournamentOperateScoreboard,
      tournamentPublishResults,
      tournamentApproveResults,
    },
    TournamentScopeRole.admin: {
      tournamentView,
      tournamentManageSettings,
      tournamentManageCategories,
      tournamentManageParticipants,
      tournamentCreateRaces,
      tournamentManageSchedule,
      tournamentManageMembers,
      tournamentAssignOfficials,
      tournamentPublishResults,
      tournamentApproveResults,
    },
    TournamentScopeRole.manager: {
      tournamentView,
      tournamentManageCategories,
      tournamentManageParticipants,
      tournamentCreateRaces,
      tournamentManageSchedule,
      tournamentAssignOfficials,
    },
    TournamentScopeRole.coordinator: {
      tournamentView,
      tournamentManageSchedule,
      tournamentAssignOfficials,
    },
    TournamentScopeRole.displayOperator: {
      tournamentView,
      tournamentOperateScoreboard,
      tournamentPublishResults,
    },
    TournamentScopeRole.viewer: {
      tournamentView,
    },
  };

  static const Map<RaceRole, Set<String>> raceRolePermissions = {
    RaceRole.starter: {
      raceView,
      raceStart,
      raceTriggerTiming,
    },
    RaceRole.finishLineRecorder: {
      raceView,
      raceCaptureFinish,
    },
    RaceRole.lapRecorder: {
      raceView,
      raceRecordLaps,
    },
    RaceRole.raceJudge: {
      raceView,
      raceJudgeValidate,
      raceJudgeCorrect,
      raceJudgeApprove,
    },
    RaceRole.raceOperator: {
      raceView,
      raceOperateConsole,
    },
    RaceRole.raceViewer: {
      raceView,
    },
  };

  static String orgRoleDisplayName(OrgRole role) {
    switch (role) {
      case OrgRole.owner:
        return 'Owner';
      case OrgRole.admin:
        return 'Admin';
      case OrgRole.member:
        return 'Member';
      case OrgRole.viewer:
        return 'Viewer';
    }
  }

  static String tournamentRoleDisplayName(TournamentScopeRole role) {
    switch (role) {
      case TournamentScopeRole.owner:
        return 'Tournament Owner';
      case TournamentScopeRole.admin:
        return 'Tournament Admin';
      case TournamentScopeRole.manager:
        return 'Tournament Manager';
      case TournamentScopeRole.coordinator:
        return 'Coordinator';
      case TournamentScopeRole.displayOperator:
        return 'Display Operator';
      case TournamentScopeRole.viewer:
        return 'Viewer';
    }
  }

  static String raceRoleDisplayName(RaceRole role) {
    switch (role) {
      case RaceRole.starter:
        return 'Starter';
      case RaceRole.finishLineRecorder:
        return 'Finish Line Recorder';
      case RaceRole.lapRecorder:
        return 'Lap Recorder';
      case RaceRole.raceJudge:
        return 'Race Judge';
      case RaceRole.raceOperator:
        return 'Race Operator';
      case RaceRole.raceViewer:
        return 'Race Viewer';
    }
  }
}

class OrgMemberRecord {
  final String id;
  final String organizationId;
  final String userId;
  final String displayName;
  final String email;
  final String? avatarUrl;
  final OrgRole role;
  final OrgMembershipStatus status;
  final String invitedBy;
  final DateTime joinedAt;

  const OrgMemberRecord({
    required this.id,
    required this.organizationId,
    required this.userId,
    required this.displayName,
    required this.email,
    this.avatarUrl,
    required this.role,
    this.status = OrgMembershipStatus.active,
    required this.invitedBy,
    required this.joinedAt,
  });

  bool get isActive => status == OrgMembershipStatus.active;

  OrgMemberRecord copyWith({
    OrgRole? role,
    OrgMembershipStatus? status,
    String? displayName,
    String? email,
    String? avatarUrl,
  }) =>
      OrgMemberRecord(
        id: id,
        organizationId: organizationId,
        userId: userId,
        displayName: displayName ?? this.displayName,
        email: email ?? this.email,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        role: role ?? this.role,
        status: status ?? this.status,
        invitedBy: invitedBy,
        joinedAt: joinedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'organizationId': organizationId,
        'userId': userId,
        'displayName': displayName,
        'email': email,
        'avatarUrl': avatarUrl,
        'role': role.name,
        'status': status.name,
        'invitedBy': invitedBy,
        'joinedAt': joinedAt.toIso8601String(),
      };

  factory OrgMemberRecord.fromJson(Map<String, dynamic> json) => OrgMemberRecord(
        id: json['id'] as String? ?? '',
        organizationId: json['organizationId'] as String? ?? '',
        userId: json['userId'] as String? ?? '',
        displayName: json['displayName'] as String? ?? '',
        email: json['email'] as String? ?? '',
        avatarUrl: json['avatarUrl'] as String?,
        role: OrgRole.values.firstWhere(
          (r) => r.name == json['role'],
          orElse: () => OrgRole.member,
        ),
        status: OrgMembershipStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => OrgMembershipStatus.active,
        ),
        invitedBy: json['invitedBy'] as String? ?? '',
        joinedAt: DateTime.tryParse(json['joinedAt'] as String? ?? '') ?? DateTime.now(),
      );
}

class OrgInvitation {
  final String id;
  final String organizationId;
  final String email;
  final String invitationCode;
  final OrgRole role;
  final String invitedBy;
  final DateTime expiresAt;
  final OrgInvitationStatus status;

  const OrgInvitation({
    required this.id,
    required this.organizationId,
    required this.email,
    required this.invitationCode,
    this.role = OrgRole.member,
    required this.invitedBy,
    required this.expiresAt,
    this.status = OrgInvitationStatus.pending,
  });

  bool get isExpired =>
      status == OrgInvitationStatus.expired || DateTime.now().isAfter(expiresAt);

  bool get canAccept => status == OrgInvitationStatus.pending && !isExpired;

  String get inviteLink =>
      'truelap://org/invite?orgId=$organizationId&code=$invitationCode';

  OrgInvitation copyWith({OrgInvitationStatus? status}) => OrgInvitation(
        id: id,
        organizationId: organizationId,
        email: email,
        invitationCode: invitationCode,
        role: role,
        invitedBy: invitedBy,
        expiresAt: expiresAt,
        status: status ?? this.status,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'organizationId': organizationId,
        'email': email,
        'invitationCode': invitationCode,
        'role': role.name,
        'invitedBy': invitedBy,
        'expiresAt': expiresAt.toIso8601String(),
        'status': status.name,
      };

  factory OrgInvitation.fromJson(Map<String, dynamic> json) => OrgInvitation(
        id: json['id'] as String? ?? '',
        organizationId: json['organizationId'] as String? ?? '',
        email: json['email'] as String? ?? '',
        invitationCode: json['invitationCode'] as String? ?? '',
        role: OrgRole.values.firstWhere(
          (r) => r.name == json['role'],
          orElse: () => OrgRole.member,
        ),
        invitedBy: json['invitedBy'] as String? ?? '',
        expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? '') ??
            DateTime.now().add(const Duration(days: 7)),
        status: OrgInvitationStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => OrgInvitationStatus.pending,
        ),
      );
}

class TournamentMemberRecord {
  final String id;
  final String tournamentId;
  final String organizationId;
  final String userId;
  final String displayName;
  final String email;
  final TournamentScopeRole role;
  final OrgMembershipStatus status;
  final String assignedBy;
  final DateTime createdAt;

  const TournamentMemberRecord({
    required this.id,
    required this.tournamentId,
    required this.organizationId,
    required this.userId,
    required this.displayName,
    required this.email,
    required this.role,
    this.status = OrgMembershipStatus.active,
    required this.assignedBy,
    required this.createdAt,
  });

  bool get isActive => status == OrgMembershipStatus.active;

  TournamentMemberRecord copyWith({
    TournamentScopeRole? role,
    OrgMembershipStatus? status,
  }) =>
      TournamentMemberRecord(
        id: id,
        tournamentId: tournamentId,
        organizationId: organizationId,
        userId: userId,
        displayName: displayName,
        email: email,
        role: role ?? this.role,
        status: status ?? this.status,
        assignedBy: assignedBy,
        createdAt: createdAt,
      );
}

class RaceAssignment {
  final String id;
  final String raceId;
  final String raceName;
  final String tournamentId;
  final String organizationId;
  final String userId;
  final String displayName;
  final String? avatarUrl;
  final RaceRole role;
  final RaceAssignmentStatus status;
  final String assignedBy;
  final DateTime assignedAt;
  final DateTime updatedAt;
  final DateTime? scheduledStart;

  const RaceAssignment({
    required this.id,
    required this.raceId,
    required this.raceName,
    required this.tournamentId,
    required this.organizationId,
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    required this.role,
    this.status = RaceAssignmentStatus.active,
    required this.assignedBy,
    required this.assignedAt,
    required this.updatedAt,
    this.scheduledStart,
  });

  bool get isActive => status == RaceAssignmentStatus.active;

  RaceAssignment copyWith({
    RaceRole? role,
    RaceAssignmentStatus? status,
    DateTime? updatedAt,
    DateTime? scheduledStart,
  }) =>
      RaceAssignment(
        id: id,
        raceId: raceId,
        raceName: raceName,
        tournamentId: tournamentId,
        organizationId: organizationId,
        userId: userId,
        displayName: displayName,
        avatarUrl: avatarUrl,
        role: role ?? this.role,
        status: status ?? this.status,
        assignedBy: assignedBy,
        assignedAt: assignedAt,
        updatedAt: updatedAt ?? DateTime.now(),
        scheduledStart: scheduledStart ?? this.scheduledStart,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'raceId': raceId,
        'raceName': raceName,
        'tournamentId': tournamentId,
        'organizationId': organizationId,
        'userId': userId,
        'displayName': displayName,
        'avatarUrl': avatarUrl,
        'role': role.name,
        'status': status.name,
        'assignedBy': assignedBy,
        'assignedAt': assignedAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'scheduledStart': scheduledStart?.toIso8601String(),
      };

  factory RaceAssignment.fromJson(Map<String, dynamic> json) => RaceAssignment(
        id: json['id'] as String? ?? '',
        raceId: json['raceId'] as String? ?? '',
        raceName: json['raceName'] as String? ?? '',
        tournamentId: json['tournamentId'] as String? ?? '',
        organizationId: json['organizationId'] as String? ?? '',
        userId: json['userId'] as String? ?? '',
        displayName: json['displayName'] as String? ?? '',
        avatarUrl: json['avatarUrl'] as String?,
        role: RaceRole.values.firstWhere(
          (r) => r.name == json['role'],
          orElse: () => RaceRole.raceViewer,
        ),
        status: RaceAssignmentStatus.values.firstWhere(
          (s) => s.name == json['status'],
          orElse: () => RaceAssignmentStatus.active,
        ),
        assignedBy: json['assignedBy'] as String? ?? '',
        assignedAt: DateTime.tryParse(json['assignedAt'] as String? ?? '') ?? DateTime.now(),
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
        scheduledStart: json['scheduledStart'] != null
            ? DateTime.tryParse(json['scheduledStart'] as String)
            : null,
      );
}

class RbacAuditLog {
  final String id;
  final String organizationId;
  final String? tournamentId;
  final String? raceId;
  final String performedBy;
  final String action;
  final String? targetUserId;
  final String? oldValue;
  final String? newValue;
  final String? reason;
  final DateTime createdAt;

  const RbacAuditLog({
    required this.id,
    required this.organizationId,
    this.tournamentId,
    this.raceId,
    required this.performedBy,
    required this.action,
    this.targetUserId,
    this.oldValue,
    this.newValue,
    this.reason,
    required this.createdAt,
  });
}

class RbacNotification {
  final String id;
  final String userId;
  final String organizationId;
  final String? tournamentId;
  final String? raceId;
  final String type;
  final String title;
  final String message;
  final bool isAcknowledged;
  final DateTime createdAt;

  const RbacNotification({
    required this.id,
    required this.userId,
    required this.organizationId,
    this.tournamentId,
    this.raceId,
    required this.type,
    required this.title,
    required this.message,
    this.isAcknowledged = false,
    required this.createdAt,
  });

  RbacNotification copyWith({bool? isAcknowledged}) => RbacNotification(
        id: id,
        userId: userId,
        organizationId: organizationId,
        tournamentId: tournamentId,
        raceId: raceId,
        type: type,
        title: title,
        message: message,
        isAcknowledged: isAcknowledged ?? this.isAcknowledged,
        createdAt: createdAt,
      );
}
