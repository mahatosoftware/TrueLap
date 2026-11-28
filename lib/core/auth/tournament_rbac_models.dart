import 'package:flutter/foundation.dart';

/// Tournament-scoped RBAC roles.
enum TournamentRole {
  owner,
  administrator,
  raceManager,
  starterOperator,
  finishLineOperator,
  chiefJudge,
  viewer,
}

enum TournamentMembershipStatus {
  active,
  suspended,
  removed,
}

enum TournamentInvitationStatus {
  pending,
  accepted,
  expired,
  revoked,
}

/// Centralized granular permission identifiers for Tournament RBAC.
class TournamentPermissions {
  static const String viewScoreboard = 'tournament.scoreboard.view';
  static const String viewPublishedResults = 'tournament.results.view_published';
  static const String viewAllResults = 'tournament.results.view_all';
  static const String manageDetails = 'tournament.manage.details';
  static const String archiveTournament = 'tournament.manage.archive';
  static const String transferOwnership = 'tournament.ownership.transfer';
  static const String manageCategoriesEvents = 'tournament.categories.manage';
  static const String manageParticipants = 'tournament.participants.manage';
  static const String generateHeats = 'tournament.heats.generate';
  static const String manageSchedule = 'tournament.schedule.manage';
  static const String accessRaceControl = 'tournament.race.control';
  static const String startRace = 'tournament.race.start';
  static const String capturePhotoFinish = 'tournament.photo.capture';
  static const String approveResults = 'tournament.results.approve';
  static const String publishResults = 'tournament.results.publish';
  static const String manageMembers = 'tournament.members.manage';
  static const String coordinateDevices = 'tournament.devices.coordinate';
  static const String adminDevices = 'tournament.devices.admin';
  static const String viewAuditLog = 'tournament.audit.view';

  static const List<String> allPermissions = [
    viewScoreboard,
    viewPublishedResults,
    viewAllResults,
    manageDetails,
    archiveTournament,
    transferOwnership,
    manageCategoriesEvents,
    manageParticipants,
    generateHeats,
    manageSchedule,
    accessRaceControl,
    startRace,
    capturePhotoFinish,
    approveResults,
    publishResults,
    manageMembers,
    coordinateDevices,
    adminDevices,
    viewAuditLog,
  ];
}

/// Centralized role templates and metadata (never hardcode role rules in UI).
class TournamentRoleMatrix {
  static const Map<TournamentRole, Set<String>> defaultRolePermissions = {
    TournamentRole.owner: {
      TournamentPermissions.viewScoreboard,
      TournamentPermissions.viewPublishedResults,
      TournamentPermissions.viewAllResults,
      TournamentPermissions.manageDetails,
      TournamentPermissions.archiveTournament,
      TournamentPermissions.transferOwnership,
      TournamentPermissions.manageCategoriesEvents,
      TournamentPermissions.manageParticipants,
      TournamentPermissions.generateHeats,
      TournamentPermissions.manageSchedule,
      TournamentPermissions.accessRaceControl,
      TournamentPermissions.startRace,
      TournamentPermissions.capturePhotoFinish,
      TournamentPermissions.approveResults,
      TournamentPermissions.publishResults,
      TournamentPermissions.manageMembers,
      TournamentPermissions.coordinateDevices,
      TournamentPermissions.adminDevices,
      TournamentPermissions.viewAuditLog,
    },
    TournamentRole.administrator: {
      TournamentPermissions.viewScoreboard,
      TournamentPermissions.viewPublishedResults,
      TournamentPermissions.viewAllResults,
      TournamentPermissions.manageDetails,
      TournamentPermissions.manageCategoriesEvents,
      TournamentPermissions.manageParticipants,
      TournamentPermissions.generateHeats,
      TournamentPermissions.manageSchedule,
      TournamentPermissions.viewAuditLog,
      TournamentPermissions.coordinateDevices,
    },
    TournamentRole.raceManager: {
      TournamentPermissions.viewScoreboard,
      TournamentPermissions.viewPublishedResults,
      TournamentPermissions.viewAllResults,
      TournamentPermissions.generateHeats,
      TournamentPermissions.manageSchedule,
      TournamentPermissions.accessRaceControl,
      TournamentPermissions.coordinateDevices,
    },
    TournamentRole.starterOperator: {
      TournamentPermissions.viewScoreboard,
      TournamentPermissions.viewPublishedResults,
      TournamentPermissions.viewAllResults,
      TournamentPermissions.startRace,
      TournamentPermissions.coordinateDevices,
    },
    TournamentRole.finishLineOperator: {
      TournamentPermissions.viewScoreboard,
      TournamentPermissions.viewPublishedResults,
      TournamentPermissions.viewAllResults,
      TournamentPermissions.capturePhotoFinish,
      TournamentPermissions.coordinateDevices,
    },
    TournamentRole.chiefJudge: {
      TournamentPermissions.viewScoreboard,
      TournamentPermissions.viewPublishedResults,
      TournamentPermissions.viewAllResults,
      TournamentPermissions.approveResults,
      TournamentPermissions.publishResults,
      TournamentPermissions.viewAuditLog,
    },
    TournamentRole.viewer: {
      TournamentPermissions.viewScoreboard,
      TournamentPermissions.viewPublishedResults,
    },
  };

  static String displayName(TournamentRole role) {
    switch (role) {
      case TournamentRole.owner:
        return 'Owner';
      case TournamentRole.administrator:
        return 'Administrator';
      case TournamentRole.raceManager:
        return 'Race Manager';
      case TournamentRole.starterOperator:
        return 'Starter Operator';
      case TournamentRole.finishLineOperator:
        return 'Finish Line Operator';
      case TournamentRole.chiefJudge:
        return 'Chief Judge';
      case TournamentRole.viewer:
        return 'Viewer';
    }
  }

  static Set<String> permissionsFor(TournamentRole role) {
    return Set<String>.from(defaultRolePermissions[role] ?? const <String>{});
  }
}

@immutable
class TournamentMembership {
  final String membershipId;
  final String tournamentId;
  final String userId;
  final String displayName;
  final String email;
  final String? photoUrl;
  final TournamentRole role;
  final Set<String> customPermissions;
  final Set<String> revokedPermissions;
  final TournamentMembershipStatus membershipStatus;
  final String invitedBy;
  final DateTime? invitedAt;
  final DateTime? acceptedAt;
  final DateTime? lastActiveAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  const TournamentMembership({
    required this.membershipId,
    required this.tournamentId,
    required this.userId,
    required this.displayName,
    required this.email,
    this.photoUrl,
    required this.role,
    this.customPermissions = const {},
    this.revokedPermissions = const {},
    this.membershipStatus = TournamentMembershipStatus.active,
    required this.invitedBy,
    this.invitedAt,
    this.acceptedAt,
    this.lastActiveAt,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isActive => membershipStatus == TournamentMembershipStatus.active;

  Set<String> get effectivePermissions {
    if (!isActive) return const {};
    final base = TournamentRoleMatrix.permissionsFor(role);
    base.addAll(customPermissions);
    base.removeAll(revokedPermissions);
    return base;
  }

  bool hasPermission(String permission) => effectivePermissions.contains(permission);

  TournamentMembership copyWith({
    TournamentRole? role,
    Set<String>? customPermissions,
    Set<String>? revokedPermissions,
    TournamentMembershipStatus? membershipStatus,
    DateTime? lastActiveAt,
    DateTime? updatedAt,
  }) {
    return TournamentMembership(
      membershipId: membershipId,
      tournamentId: tournamentId,
      userId: userId,
      displayName: displayName,
      email: email,
      photoUrl: photoUrl,
      role: role ?? this.role,
      customPermissions: customPermissions ?? this.customPermissions,
      revokedPermissions: revokedPermissions ?? this.revokedPermissions,
      membershipStatus: membershipStatus ?? this.membershipStatus,
      invitedBy: invitedBy,
      invitedAt: invitedAt,
      acceptedAt: acceptedAt,
      lastActiveAt: lastActiveAt ?? this.lastActiveAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

@immutable
class TournamentInvitation {
  final String invitationId;
  final String tournamentId;
  final String emailOrUserId;
  final TournamentRole assignedRole;
  final Set<String> customPermissions;
  final String invitedBy;
  final String invitationTokenHash;
  final TournamentInvitationStatus status;
  final DateTime expiresAt;
  final DateTime? acceptedAt;
  final DateTime createdAt;

  const TournamentInvitation({
    required this.invitationId,
    required this.tournamentId,
    required this.emailOrUserId,
    required this.assignedRole,
    this.customPermissions = const {},
    required this.invitedBy,
    required this.invitationTokenHash,
    this.status = TournamentInvitationStatus.pending,
    required this.expiresAt,
    this.acceptedAt,
    required this.createdAt,
  });

  bool isExpiredAt(DateTime now) => now.isAfter(expiresAt);

  TournamentInvitation copyWith({
    TournamentInvitationStatus? status,
    DateTime? acceptedAt,
  }) {
    return TournamentInvitation(
      invitationId: invitationId,
      tournamentId: tournamentId,
      emailOrUserId: emailOrUserId,
      assignedRole: assignedRole,
      customPermissions: customPermissions,
      invitedBy: invitedBy,
      invitationTokenHash: invitationTokenHash,
      status: status ?? this.status,
      expiresAt: expiresAt,
      acceptedAt: acceptedAt ?? this.acceptedAt,
      createdAt: createdAt,
    );
  }
}

@immutable
class TournamentAuditLog {
  final String auditId;
  final String tournamentId;
  final String userId;
  final String action;
  final String entityType;
  final String entityId;
  final String? previousData;
  final String? newData;
  final String? reason;
  final DateTime createdAt;

  const TournamentAuditLog({
    required this.auditId,
    required this.tournamentId,
    required this.userId,
    required this.action,
    required this.entityType,
    required this.entityId,
    this.previousData,
    this.newData,
    this.reason,
    required this.createdAt,
  });
}
