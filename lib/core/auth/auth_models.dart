import 'package:flutter/foundation.dart';

enum PlatformRole {
  platformSuperAdmin,
  platformSupportAdmin,
  platformAuditor,
}

enum OrgRole {
  owner,
  admin,
  manager,
  member,
  viewer,
}

enum EventRole {
  eventOwner,
  eventAdmin,
  eventOrganizer,
  raceManager,
  chiefJudge,
  judge,
  timingOperator,
  starter,
  cameraOperator,
  displayOperator,
  eventViewer,
}

enum MembershipStatus {
  active,
  invited,
  suspended,
  revoked,
}

enum InvitationStatus {
  pending,
  accepted,
  rejected,
  expired,
  revoked,
}

enum ResourceType {
  organization,
  event,
  category,
  race,
  round,
  heat,
  device,
  display,
  result,
  evidence,
}

/// Granular assignments that restrict an official to specific resources within an event.
@immutable
class ResourceAssignments {
  final List<String> categoryIds;
  final List<String> raceIds;
  final List<String> heatIds;
  final List<String> deviceIds;
  final List<String> displaySessionIds;

  const ResourceAssignments({
    this.categoryIds = const [],
    this.raceIds = const [],
    this.heatIds = const [],
    this.deviceIds = const [],
    this.displaySessionIds = const [],
  });

  bool get isEmpty =>
      categoryIds.isEmpty &&
      raceIds.isEmpty &&
      heatIds.isEmpty &&
      deviceIds.isEmpty &&
      displaySessionIds.isEmpty;

  bool isAuthorizedFor({
    required ResourceType type,
    required String resourceId,
  }) {
    if (isEmpty) return true; // Empty means unconstrained / applies to all within event

    switch (type) {
      case ResourceType.category:
        return categoryIds.isEmpty || categoryIds.contains(resourceId);
      case ResourceType.race:
        return raceIds.isEmpty || raceIds.contains(resourceId);
      case ResourceType.heat:
        return heatIds.isEmpty || heatIds.contains(resourceId);
      case ResourceType.device:
        return deviceIds.isEmpty || deviceIds.contains(resourceId);
      case ResourceType.display:
        return displaySessionIds.isEmpty || displaySessionIds.contains(resourceId);
      default:
        return true;
    }
  }

  Map<String, dynamic> toJson() => {
    'categoryIds': categoryIds,
    'raceIds': raceIds,
    'heatIds': heatIds,
    'deviceIds': deviceIds,
    'displaySessionIds': displaySessionIds,
  };

  factory ResourceAssignments.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ResourceAssignments();
    return ResourceAssignments(
      categoryIds: List<String>.from(json['categoryIds'] as List<dynamic>? ?? []),
      raceIds: List<String>.from(json['raceIds'] as List<dynamic>? ?? []),
      heatIds: List<String>.from(json['heatIds'] as List<dynamic>? ?? []),
      deviceIds: List<String>.from(json['deviceIds'] as List<dynamic>? ?? []),
      displaySessionIds: List<String>.from(json['displaySessionIds'] as List<dynamic>? ?? []),
    );
  }
}

/// Global user profile. Does not store an authoritative single role.
@immutable
class UserProfile {
  final String userId;
  final String email;
  final String displayName;
  final String? phoneNumber;
  final String? profilePhotoUrl;
  final String accountStatus; // ACTIVE, SUSPENDED, PENDING
  final PlatformRole? platformRole;
  final DateTime createdAt;
  final DateTime? lastLoginAt;

  const UserProfile({
    required this.userId,
    required this.email,
    required this.displayName,
    this.phoneNumber,
    this.profilePhotoUrl,
    this.accountStatus = 'ACTIVE',
    this.platformRole,
    required this.createdAt,
    this.lastLoginAt,
  });

  bool get isActive => accountStatus == 'ACTIVE';
  bool get isPlatformSuperAdmin => platformRole == PlatformRole.platformSuperAdmin;

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'email': email,
    'displayName': displayName,
    'phoneNumber': phoneNumber,
    'profilePhotoUrl': profilePhotoUrl,
    'accountStatus': accountStatus,
    if (platformRole != null) 'platformRole': platformRole!.name,
    'createdAt': createdAt.toIso8601String(),
    if (lastLoginAt != null) 'lastLoginAt': lastLoginAt!.toIso8601String(),
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    userId: json['userId'] as String? ?? json['uid'] as String? ?? '',
    email: json['email'] as String? ?? '',
    displayName: json['displayName'] as String? ?? '',
    phoneNumber: json['phoneNumber'] as String?,
    profilePhotoUrl: json['profilePhotoUrl'] as String? ?? json['photoUrl'] as String?,
    accountStatus: json['accountStatus'] as String? ?? 'ACTIVE',
    platformRole: json['platformRole'] != null
        ? PlatformRole.values.byName(json['platformRole'] as String)
        : null,
    createdAt: json['createdAt'] != null ? DateTime.parse(json['createdAt'] as String) : DateTime.now(),
    lastLoginAt: json['lastLoginAt'] != null ? DateTime.parse(json['lastLoginAt'] as String) : null,
  );
}

/// Membership in an organization.
@immutable
class OrganizationMembership {
  final String userId;
  final String organizationId;
  final List<String> roleIds; // e.g. ['ORGANIZATION_ADMINISTRATOR']
  final MembershipStatus membershipStatus;
  final DateTime joinedAt;
  final String? invitedBy;
  final DateTime updatedAt;

  const OrganizationMembership({
    required this.userId,
    required this.organizationId,
    required this.roleIds,
    this.membershipStatus = MembershipStatus.active,
    required this.joinedAt,
    this.invitedBy,
    required this.updatedAt,
  });

  bool get isActive => membershipStatus == MembershipStatus.active;

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'organizationId': organizationId,
    'roleIds': roleIds,
    'membershipStatus': membershipStatus.name,
    'joinedAt': joinedAt.toIso8601String(),
    if (invitedBy != null) 'invitedBy': invitedBy,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory OrganizationMembership.fromJson(Map<String, dynamic> json) => OrganizationMembership(
    userId: json['userId'] as String,
    organizationId: json['organizationId'] as String,
    roleIds: List<String>.from(json['roleIds'] as List<dynamic>? ?? []),
    membershipStatus: MembershipStatus.values.byName(json['membershipStatus'] as String? ?? 'active'),
    joinedAt: DateTime.parse(json['joinedAt'] as String),
    invitedBy: json['invitedBy'] as String?,
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );
}

/// Membership in an event with optional resource scoping.
@immutable
class EventMembership {
  final String userId;
  final String organizationId;
  final String eventId;
  final List<String> roleIds; // e.g. ['CHIEF_JUDGE', 'TIMING_OPERATOR']
  final MembershipStatus membershipStatus;
  final ResourceAssignments assignedResources;
  final String? invitedBy;
  final DateTime joinedAt;
  final DateTime updatedAt;

  const EventMembership({
    required this.userId,
    required this.organizationId,
    required this.eventId,
    required this.roleIds,
    this.membershipStatus = MembershipStatus.active,
    this.assignedResources = const ResourceAssignments(),
    this.invitedBy,
    required this.joinedAt,
    required this.updatedAt,
  });

  bool get isActive => membershipStatus == MembershipStatus.active;

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'organizationId': organizationId,
    'eventId': eventId,
    'roleIds': roleIds,
    'membershipStatus': membershipStatus.name,
    'assignedResources': assignedResources.toJson(),
    if (invitedBy != null) 'invitedBy': invitedBy,
    'joinedAt': joinedAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory EventMembership.fromJson(Map<String, dynamic> json) => EventMembership(
    userId: json['userId'] as String,
    organizationId: json['organizationId'] as String,
    eventId: json['eventId'] as String,
    roleIds: List<String>.from(json['roleIds'] as List<dynamic>? ?? []),
    membershipStatus: MembershipStatus.values.byName(json['membershipStatus'] as String? ?? 'active'),
    assignedResources: ResourceAssignments.fromJson(json['assignedResources'] as Map<String, dynamic>?),
    invitedBy: json['invitedBy'] as String?,
    joinedAt: DateTime.parse(json['joinedAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );
}

/// Invitation to an organization or event.
@immutable
class UserInvitation {
  final String invitationId;
  final String organizationId;
  final String? eventId;
  final String invitedUserEmail;
  final String invitedBy;
  final List<String> roleIds;
  final ResourceAssignments resourceAssignments;
  final String secureTokenHash;
  final InvitationStatus invitationStatus;
  final DateTime expiresAt;
  final DateTime? acceptedAt;
  final DateTime createdAt;

  const UserInvitation({
    required this.invitationId,
    required this.organizationId,
    this.eventId,
    required this.invitedUserEmail,
    required this.invitedBy,
    required this.roleIds,
    this.resourceAssignments = const ResourceAssignments(),
    required this.secureTokenHash,
    this.invitationStatus = InvitationStatus.pending,
    required this.expiresAt,
    this.acceptedAt,
    required this.createdAt,
  });

  bool get isPending => invitationStatus == InvitationStatus.pending && DateTime.now().isBefore(expiresAt);
  bool get isExpired => DateTime.now().isAfter(expiresAt);

  Map<String, dynamic> toJson() => {
    'invitationId': invitationId,
    'organizationId': organizationId,
    if (eventId != null) 'eventId': eventId,
    'invitedUserEmail': invitedUserEmail,
    'invitedBy': invitedBy,
    'roleIds': roleIds,
    'resourceAssignments': resourceAssignments.toJson(),
    'secureTokenHash': secureTokenHash,
    'invitationStatus': invitationStatus.name,
    'expiresAt': expiresAt.toIso8601String(),
    if (acceptedAt != null) 'acceptedAt': acceptedAt!.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
  };

  factory UserInvitation.fromJson(Map<String, dynamic> json) => UserInvitation(
    invitationId: json['invitationId'] as String,
    organizationId: json['organizationId'] as String,
    eventId: json['eventId'] as String?,
    invitedUserEmail: json['invitedUserEmail'] as String,
    invitedBy: json['invitedBy'] as String,
    roleIds: List<String>.from(json['roleIds'] as List<dynamic>? ?? []),
    resourceAssignments: ResourceAssignments.fromJson(json['resourceAssignments'] as Map<String, dynamic>?),
    secureTokenHash: json['secureTokenHash'] as String? ?? '',
    invitationStatus: InvitationStatus.values.byName(json['invitationStatus'] as String? ?? 'pending'),
    expiresAt: DateTime.parse(json['expiresAt'] as String),
    acceptedAt: json['acceptedAt'] != null ? DateTime.parse(json['acceptedAt'] as String) : null,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );
}

/// Custom role defined by an organization administrator.
@immutable
class CustomRole {
  final String roleId;
  final String organizationId;
  final String roleName;
  final String description;
  final Set<String> permissionIds;
  final String scope; // 'ORGANIZATION' | 'EVENT'
  final bool isSystemRole;
  final bool isActive;
  final String createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CustomRole({
    required this.roleId,
    required this.organizationId,
    required this.roleName,
    required this.description,
    required this.permissionIds,
    this.scope = 'EVENT',
    this.isSystemRole = false,
    this.isActive = true,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'roleId': roleId,
    'organizationId': organizationId,
    'roleName': roleName,
    'description': description,
    'permissionIds': permissionIds.toList(),
    'scope': scope,
    'isSystemRole': isSystemRole,
    'isActive': isActive,
    'createdBy': createdBy,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory CustomRole.fromJson(Map<String, dynamic> json) => CustomRole(
    roleId: json['roleId'] as String,
    organizationId: json['organizationId'] as String,
    roleName: json['roleName'] as String,
    description: json['description'] as String? ?? '',
    permissionIds: Set<String>.from(json['permissionIds'] as List<dynamic>? ?? []),
    scope: json['scope'] as String? ?? 'EVENT',
    isSystemRole: json['isSystemRole'] as bool? ?? false,
    isActive: json['isActive'] as bool? ?? true,
    createdBy: json['createdBy'] as String? ?? '',
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );
}

/// Immutable security and action audit record.
@immutable
class AuditLogRecord {
  final String auditId;
  final String organizationId;
  final String? eventId;
  final String actorUserId;
  final String action;
  final String resourceType;
  final String resourceId;
  final Map<String, dynamic>? previousValue;
  final Map<String, dynamic>? newValue;
  final String? reason;
  final DateTime timestamp;
  final String? sourceDeviceId;
  final String? correlationId;

  const AuditLogRecord({
    required this.auditId,
    required this.organizationId,
    this.eventId,
    required this.actorUserId,
    required this.action,
    required this.resourceType,
    required this.resourceId,
    this.previousValue,
    this.newValue,
    this.reason,
    required this.timestamp,
    this.sourceDeviceId,
    this.correlationId,
  });

  Map<String, dynamic> toJson() => {
    'auditId': auditId,
    'organizationId': organizationId,
    if (eventId != null) 'eventId': eventId,
    'actorUserId': actorUserId,
    'action': action,
    'resourceType': resourceType,
    'resourceId': resourceId,
    if (previousValue != null) 'previousValue': previousValue,
    if (newValue != null) 'newValue': newValue,
    if (reason != null) 'reason': reason,
    'timestamp': timestamp.toIso8601String(),
    if (sourceDeviceId != null) 'sourceDeviceId': sourceDeviceId,
    if (correlationId != null) 'correlationId': correlationId,
  };

  factory AuditLogRecord.fromJson(Map<String, dynamic> json) => AuditLogRecord(
    auditId: json['auditId'] as String,
    organizationId: json['organizationId'] as String,
    eventId: json['eventId'] as String?,
    actorUserId: json['actorUserId'] as String,
    action: json['action'] as String,
    resourceType: json['resourceType'] as String,
    resourceId: json['resourceId'] as String,
    previousValue: json['previousValue'] as Map<String, dynamic>?,
    newValue: json['newValue'] as Map<String, dynamic>?,
    reason: json['reason'] as String?,
    timestamp: DateTime.parse(json['timestamp'] as String),
    sourceDeviceId: json['sourceDeviceId'] as String?,
    correlationId: json['correlationId'] as String?,
  );
}
