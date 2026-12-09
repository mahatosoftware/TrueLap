import 'package:flutter/foundation.dart';
import 'package:truelap/core/auth/hierarchical_rbac_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/organization_group_service.dart';

class MemberRemovalImpact {
  final List<TournamentMemberRecord> activeTournamentMemberships;
  final List<RaceAssignment> upcomingRaceAssignments;

  const MemberRemovalImpact({
    required this.activeTournamentMemberships,
    required this.upcomingRaceAssignments,
  });

  bool get hasImpact =>
      activeTournamentMemberships.isNotEmpty || upcomingRaceAssignments.isNotEmpty;
}

class RaceScheduleConflict {
  final RaceAssignment existingAssignment;
  final String conflictingRaceId;
  final String conflictingRaceName;
  final Duration timeDifference;

  const RaceScheduleConflict({
    required this.existingAssignment,
    required this.conflictingRaceId,
    required this.conflictingRaceName,
    required this.timeDifference,
  });
}

class RaceAssignmentResult {
  final RaceAssignment assignment;
  final List<RaceScheduleConflict> conflicts;

  const RaceAssignmentResult({
    required this.assignment,
    required this.conflicts,
  });
}

class RaceReadinessReport {
  final String raceId;
  final RaceReadinessState state;
  final List<RaceRole> missingRequiredRoles;
  final List<RaceScheduleConflict> conflicts;
  final bool hasResultsAwaitingApproval;

  const RaceReadinessReport({
    required this.raceId,
    required this.state,
    this.missingRequiredRoles = const [],
    this.conflicts = const [],
    this.hasResultsAwaitingApproval = false,
  });

  bool get isReady => state == RaceReadinessState.ready;
}

/// Centralized Hierarchical RBAC Service for TrueLap:
/// Organization (Membership & Governance) ->
/// Tournament (Competition Management) ->
/// Race (Operational Execution).
class HierarchicalRbacService extends ChangeNotifier {
  final List<OrgMemberRecord> _orgMembers = [];
  final List<OrgInvitation> _orgInvitations = [];
  final List<TournamentMemberRecord> _tournamentMembers = [];
  final List<RaceAssignment> _raceAssignments = [];
  final List<RbacAuditLog> _auditLogs = [];
  final List<RbacNotification> _notifications = [];

  List<OrgMemberRecord> get orgMembers => List.unmodifiable(_orgMembers);
  List<OrgInvitation> get orgInvitations => List.unmodifiable(_orgInvitations);
  List<TournamentMemberRecord> get tournamentMembers =>
      List.unmodifiable(_tournamentMembers);
  List<RaceAssignment> get raceAssignments => List.unmodifiable(_raceAssignments);
  List<RbacAuditLog> get auditLogs => List.unmodifiable(_auditLogs);
  List<RbacNotification> get notifications => List.unmodifiable(_notifications);

  void _logAudit({
    required String organizationId,
    String? tournamentId,
    String? raceId,
    required String performedBy,
    required String action,
    String? targetUserId,
    String? oldValue,
    String? newValue,
    String? reason,
  }) {
    _auditLogs.insert(
      0,
      RbacAuditLog(
        id: 'audit_${DateTime.now().microsecondsSinceEpoch}',
        organizationId: organizationId,
        tournamentId: tournamentId,
        raceId: raceId,
        performedBy: performedBy,
        action: action,
        targetUserId: targetUserId,
        oldValue: oldValue,
        newValue: newValue,
        reason: reason,
        createdAt: DateTime.now(),
      ),
    );
  }

  void _pushNotification({
    required String userId,
    required String organizationId,
    String? tournamentId,
    String? raceId,
    required String type,
    required String title,
    required String message,
  }) {
    _notifications.insert(
      0,
      RbacNotification(
        id: 'notif_${DateTime.now().microsecondsSinceEpoch}',
        userId: userId,
        organizationId: organizationId,
        tournamentId: tournamentId,
        raceId: raceId,
        type: type,
        title: title,
        message: message,
        createdAt: DateTime.now(),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PHASE 1: ORGANIZATION MEMBERSHIP, INVITATIONS, ROLES & OWNERSHIP TRANSFER
  // ---------------------------------------------------------------------------

  OrgMemberRecord registerOrganizationOwner({
    required String organizationId,
    required String userId,
    required String displayName,
    required String email,
    String? avatarUrl,
  }) {
    final existingIdx = _orgMembers.indexWhere(
      (m) => m.organizationId == organizationId && m.userId == userId,
    );
    final record = OrgMemberRecord(
      id: existingIdx >= 0
          ? _orgMembers[existingIdx].id
          : 'orgmem_${organizationId}_$userId',
      organizationId: organizationId,
      userId: userId,
      displayName: displayName,
      email: email,
      avatarUrl: avatarUrl,
      role: OrgRole.owner,
      status: OrgMembershipStatus.active,
      invitedBy: userId,
      joinedAt: DateTime.now(),
    );
    if (existingIdx >= 0) {
      _orgMembers[existingIdx] = record;
    } else {
      _orgMembers.add(record);
    }
    _logAudit(
      organizationId: organizationId,
      performedBy: userId,
      action: 'ORG_OWNER_REGISTERED',
      targetUserId: userId,
      newValue: OrgRole.owner.name,
    );
    notifyListeners();
    return record;
  }

  OrgMemberRecord? getOrgMember(String organizationId, String userId) {
    return _orgMembers
        .where(
          (m) =>
              m.organizationId == organizationId &&
              m.userId == userId &&
              m.isActive,
        )
        .firstOrNull;
  }

  List<OrgMemberRecord> getOrgMembers(String organizationId) {
    return _orgMembers
        .where((m) => m.organizationId == organizationId && m.isActive)
        .toList();
  }

  OrgInvitation inviteToOrganization({
    required String organizationId,
    required String actorUserId,
    required String email,
    OrgRole role = OrgRole.member,
    String? targetUserId,
    Duration ttl = const Duration(days: 7),
  }) {
    final actor = getOrgMember(organizationId, actorUserId);
    if (actor == null ||
        !(HierarchicalPermissions.orgRolePermissions[actor.role] ?? const {})
            .contains(HierarchicalPermissions.orgManageMembers)) {
      throw StateError('Only Organization Owner or Admin can invite members.');
    }
    if (role == OrgRole.owner) {
      throw StateError('Cannot invite directly as Owner; use ownership transfer.');
    }
    if (actor.role == OrgRole.admin && role == OrgRole.admin) {
      throw StateError('Organization Admin can assign Member and Viewer roles.');
    }

    final code = 'INV${OrganizationGroupService.generateJoinCode(length: 7)}';
    final inv = OrgInvitation(
      id: 'orginv_${DateTime.now().microsecondsSinceEpoch}',
      organizationId: organizationId,
      email: email.trim().toLowerCase(),
      invitationCode: code,
      role: role,
      invitedBy: actorUserId,
      expiresAt: DateTime.now().add(ttl),
    );
    _orgInvitations.add(inv);

    if (targetUserId != null && targetUserId.isNotEmpty) {
      _pushNotification(
        userId: targetUserId,
        organizationId: organizationId,
        type: 'ORG_INVITATION_RECEIVED',
        title: 'Organization Invitation',
        message: 'You have been invited as ${HierarchicalPermissions.orgRoleDisplayName(role)}.',
      );
    }
    _logAudit(
      organizationId: organizationId,
      performedBy: actorUserId,
      action: 'ORG_INVITATION_SENT',
      newValue: '${inv.email}:${inv.role.name}',
    );
    notifyListeners();
    return inv;
  }

  OrgMemberRecord acceptOrganizationInvitation({
    required String invitationIdOrCode,
    required String userId,
    required String displayName,
    required String email,
  }) {
    final idx = _orgInvitations.indexWhere(
      (i) =>
          i.id == invitationIdOrCode ||
          i.invitationCode.toUpperCase() == invitationIdOrCode.trim().toUpperCase(),
    );
    if (idx < 0) {
      throw StateError('Organization invitation not found.');
    }
    final inv = _orgInvitations[idx];
    if (inv.status == OrgInvitationStatus.revoked) {
      throw StateError('This invitation has been revoked.');
    }
    if (inv.isExpired) {
      _orgInvitations[idx] = inv.copyWith(status: OrgInvitationStatus.expired);
      throw StateError('This invitation has expired.');
    }
    if (inv.status != OrgInvitationStatus.pending) {
      throw StateError('This invitation has already been processed.');
    }

    _orgInvitations[idx] = inv.copyWith(status: OrgInvitationStatus.accepted);
    final member = OrgMemberRecord(
      id: 'orgmem_${inv.organizationId}_$userId',
      organizationId: inv.organizationId,
      userId: userId,
      displayName: displayName,
      email: email,
      role: inv.role,
      status: OrgMembershipStatus.active,
      invitedBy: inv.invitedBy,
      joinedAt: DateTime.now(),
    );
    final memIdx = _orgMembers.indexWhere(
      (m) => m.organizationId == inv.organizationId && m.userId == userId,
    );
    if (memIdx >= 0) {
      _orgMembers[memIdx] = member;
    } else {
      _orgMembers.add(member);
    }

    _pushNotification(
      userId: inv.invitedBy,
      organizationId: inv.organizationId,
      type: 'ORG_INVITATION_ACCEPTED',
      title: 'Invitation Accepted',
      message: '$displayName joined the organization as ${HierarchicalPermissions.orgRoleDisplayName(inv.role)}.',
    );
    _logAudit(
      organizationId: inv.organizationId,
      performedBy: userId,
      action: 'ORG_INVITATION_ACCEPTED',
      targetUserId: userId,
      newValue: inv.role.name,
    );
    notifyListeners();
    return member;
  }

  void revokeOrganizationInvitation({
    required String invitationId,
    required String actorUserId,
  }) {
    final idx = _orgInvitations.indexWhere((i) => i.id == invitationId);
    if (idx < 0) return;
    final inv = _orgInvitations[idx];
    final actor = getOrgMember(inv.organizationId, actorUserId);
    if (actor == null ||
        (actor.role != OrgRole.owner && actor.role != OrgRole.admin)) {
      throw StateError('Unauthorized to revoke organization invitation.');
    }
    _orgInvitations[idx] = inv.copyWith(status: OrgInvitationStatus.revoked);
    notifyListeners();
  }

  void assignOrganizationRole({
    required String organizationId,
    required String actorUserId,
    required String targetUserId,
    required OrgRole newRole,
  }) {
    final actor = getOrgMember(organizationId, actorUserId);
    if (actor == null ||
        (actor.role != OrgRole.owner && actor.role != OrgRole.admin)) {
      throw StateError('Unauthorized to change organization roles.');
    }
    if (newRole == OrgRole.owner) {
      throw StateError('Use transferOrganizationOwnership for ownership transfer.');
    }
    if (actor.role == OrgRole.admin &&
        (newRole == OrgRole.admin || newRole == OrgRole.owner)) {
      throw StateError('Admin can only assign Member and Viewer roles.');
    }
    final idx = _orgMembers.indexWhere(
      (m) =>
          m.organizationId == organizationId &&
          m.userId == targetUserId &&
          m.isActive,
    );
    if (idx < 0) throw StateError('Organization member not found.');
    final oldRole = _orgMembers[idx].role;
    if (oldRole == OrgRole.owner) {
      throw StateError('Cannot demote Owner without transferring ownership.');
    }
    _orgMembers[idx] = _orgMembers[idx].copyWith(role: newRole);
    _logAudit(
      organizationId: organizationId,
      performedBy: actorUserId,
      action: 'ORG_ROLE_UPDATED',
      targetUserId: targetUserId,
      oldValue: oldRole.name,
      newValue: newRole.name,
    );
    notifyListeners();
  }

  /// Explicit ownership transfer requiring confirmation and new owner's acceptance.
  void transferOrganizationOwnership({
    required String organizationId,
    required String currentOwnerUserId,
    required String newOwnerUserId,
    required bool confirmedByCurrentOwner,
    required bool acceptedByNewOwner,
  }) {
    if (!confirmedByCurrentOwner || !acceptedByNewOwner) {
      throw StateError(
        'Ownership transfer requires confirmation and new owner acceptance.',
      );
    }
    final currentIdx = _orgMembers.indexWhere(
      (m) =>
          m.organizationId == organizationId &&
          m.userId == currentOwnerUserId &&
          m.isActive,
    );
    final newIdx = _orgMembers.indexWhere(
      (m) =>
          m.organizationId == organizationId &&
          m.userId == newOwnerUserId &&
          m.isActive,
    );
    if (currentIdx < 0 || _orgMembers[currentIdx].role != OrgRole.owner) {
      throw StateError('Only the current Organization Owner can transfer ownership.');
    }
    if (newIdx < 0) {
      throw StateError('Target new owner must be an active organization member.');
    }

    _orgMembers[currentIdx] = _orgMembers[currentIdx].copyWith(role: OrgRole.admin);
    _orgMembers[newIdx] = _orgMembers[newIdx].copyWith(role: OrgRole.owner);

    _logAudit(
      organizationId: organizationId,
      performedBy: currentOwnerUserId,
      action: 'ORG_OWNERSHIP_TRANSFERRED',
      targetUserId: newOwnerUserId,
      oldValue: currentOwnerUserId,
      newValue: newOwnerUserId,
    );
    _pushNotification(
      userId: currentOwnerUserId,
      organizationId: organizationId,
      type: 'ORG_OWNERSHIP_TRANSFERRED',
      title: 'Ownership Transferred',
      message: 'Organization ownership transferred to ${_orgMembers[newIdx].displayName}.',
    );
    _pushNotification(
      userId: newOwnerUserId,
      organizationId: organizationId,
      type: 'ORG_OWNERSHIP_RECEIVED',
      title: 'You are now Organization Owner',
      message: 'You have accepted ownership of the organization.',
    );
    notifyListeners();
  }

  MemberRemovalImpact checkMemberRemovalImpact({
    required String organizationId,
    required String targetUserId,
  }) {
    final tMemberships = _tournamentMembers
        .where(
          (tm) =>
              tm.organizationId == organizationId &&
              tm.userId == targetUserId &&
              tm.isActive,
        )
        .toList();
    final rAssignments = _raceAssignments
        .where(
          (ra) =>
              ra.organizationId == organizationId &&
              ra.userId == targetUserId &&
              ra.isActive,
        )
        .toList();
    return MemberRemovalImpact(
      activeTournamentMemberships: tMemberships,
      upcomingRaceAssignments: rAssignments,
    );
  }

  void removeOrganizationMember({
    required String organizationId,
    required String actorUserId,
    required String targetUserId,
    bool forceConfirmWithActiveAssignments = false,
  }) {
    final actor = getOrgMember(organizationId, actorUserId);
    if (actor == null ||
        (actor.role != OrgRole.owner && actor.role != OrgRole.admin)) {
      throw StateError('Only Organization Owner or Admin can remove members.');
    }
    final targetIdx = _orgMembers.indexWhere(
      (m) =>
          m.organizationId == organizationId &&
          m.userId == targetUserId &&
          m.isActive,
    );
    if (targetIdx < 0) return;
    if (_orgMembers[targetIdx].role == OrgRole.owner) {
      throw StateError('Cannot remove Organization Owner.');
    }

    final impact = checkMemberRemovalImpact(
      organizationId: organizationId,
      targetUserId: targetUserId,
    );
    if (impact.hasImpact && !forceConfirmWithActiveAssignments) {
      throw StateError(
        'Member has ${impact.activeTournamentMemberships.length} active tournament(s) and ${impact.upcomingRaceAssignments.length} race assignment(s). Confirm removal to revoke access.',
      );
    }

    // Revoke org membership, tournament memberships, and race assignments immediately
    _orgMembers[targetIdx] =
        _orgMembers[targetIdx].copyWith(status: OrgMembershipStatus.removed);
    for (int i = 0; i < _tournamentMembers.length; i++) {
      if (_tournamentMembers[i].organizationId == organizationId &&
          _tournamentMembers[i].userId == targetUserId) {
        _tournamentMembers[i] =
            _tournamentMembers[i].copyWith(status: OrgMembershipStatus.removed);
      }
    }
    for (int i = 0; i < _raceAssignments.length; i++) {
      if (_raceAssignments[i].organizationId == organizationId &&
          _raceAssignments[i].userId == targetUserId &&
          _raceAssignments[i].isActive) {
        _raceAssignments[i] =
            _raceAssignments[i].copyWith(status: RaceAssignmentStatus.removed);
      }
    }

    _logAudit(
      organizationId: organizationId,
      performedBy: actorUserId,
      action: 'ORG_MEMBER_REMOVED',
      targetUserId: targetUserId,
      oldValue: _orgMembers[targetIdx].role.name,
      newValue: 'removed',
    );
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // PHASE 2: TOURNAMENT MEMBERSHIP & ROLES
  // ---------------------------------------------------------------------------

  TournamentMemberRecord registerTournamentOwner({
    required String tournamentId,
    required String organizationId,
    required String creatorUserId,
    required String displayName,
    required String email,
  }) {
    final record = TournamentMemberRecord(
      id: 'tmem_${tournamentId}_$creatorUserId',
      tournamentId: tournamentId,
      organizationId: organizationId,
      userId: creatorUserId,
      displayName: displayName,
      email: email,
      role: TournamentScopeRole.owner,
      assignedBy: creatorUserId,
      createdAt: DateTime.now(),
    );
    final idx = _tournamentMembers.indexWhere(
      (m) => m.tournamentId == tournamentId && m.userId == creatorUserId,
    );
    if (idx >= 0) {
      _tournamentMembers[idx] = record;
    } else {
      _tournamentMembers.add(record);
    }
    _logAudit(
      organizationId: organizationId,
      tournamentId: tournamentId,
      performedBy: creatorUserId,
      action: 'TOURNAMENT_OWNER_ASSIGNED',
      targetUserId: creatorUserId,
      newValue: TournamentScopeRole.owner.name,
    );
    notifyListeners();
    return record;
  }

  List<TournamentMemberRecord> addTournamentMembersBulk({
    required String tournamentId,
    required String organizationId,
    required String actorUserId,
    required List<OrgMemberRecord> orgMembersToAdd,
    required TournamentScopeRole role,
  }) {
    final canManage = evaluatePermission(
      userId: actorUserId,
      organizationId: organizationId,
      tournamentId: tournamentId,
      permission: HierarchicalPermissions.tournamentManageMembers,
    );
    if (!canManage) {
      throw StateError('Only Tournament Owner or Admin can add tournament members.');
    }

    final added = <TournamentMemberRecord>[];
    for (final orgMem in orgMembersToAdd) {
      if (orgMem.organizationId != organizationId || !orgMem.isActive) continue;
      final rec = TournamentMemberRecord(
        id: 'tmem_${tournamentId}_${orgMem.userId}',
        tournamentId: tournamentId,
        organizationId: organizationId,
        userId: orgMem.userId,
        displayName: orgMem.displayName,
        email: orgMem.email,
        role: role,
        assignedBy: actorUserId,
        createdAt: DateTime.now(),
      );
      final idx = _tournamentMembers.indexWhere(
        (m) => m.tournamentId == tournamentId && m.userId == orgMem.userId,
      );
      if (idx >= 0) {
        _tournamentMembers[idx] = rec;
      } else {
        _tournamentMembers.add(rec);
      }
      added.add(rec);
      _pushNotification(
        userId: orgMem.userId,
        organizationId: organizationId,
        tournamentId: tournamentId,
        type: 'ADDED_TO_TOURNAMENT',
        title: 'Added to Tournament',
        message: 'You were added as ${HierarchicalPermissions.tournamentRoleDisplayName(role)}.',
      );
    }
    notifyListeners();
    return added;
  }

  List<TournamentMemberRecord> getTournamentMembers(String tournamentId) {
    return _tournamentMembers
        .where((m) => m.tournamentId == tournamentId && m.isActive)
        .toList();
  }

  TournamentScopeRole? resolveTournamentRole({
    required String tournamentId,
    required String organizationId,
    required String userId,
    bool visibleToOrgMembers = true,
    bool isPrivate = false,
    String? tournamentOwnerId,
  }) {
    if (tournamentOwnerId != null && tournamentOwnerId == userId) {
      return TournamentScopeRole.owner;
    }

    final explicit = _tournamentMembers
        .where(
          (m) =>
              m.tournamentId == tournamentId &&
              m.userId == userId &&
              m.isActive,
        )
        .firstOrNull;
    if (explicit != null) return explicit.role;

    final orgMem = getOrgMember(organizationId, userId);
    if (orgMem == null) return null;
    if (orgMem.role == OrgRole.owner || orgMem.role == OrgRole.admin) {
      return TournamentScopeRole.admin;
    }
    if (isPrivate) return null;
    return visibleToOrgMembers ? TournamentScopeRole.viewer : null;
  }

  // ---------------------------------------------------------------------------
  // PHASE 3: RACE-LEVEL ROLE ASSIGNMENT & CONFLICT DETECTION
  // ---------------------------------------------------------------------------

  List<RaceScheduleConflict> detectSchedulingConflicts({
    required String userId,
    required String targetRaceId,
    DateTime? targetScheduledStart,
    Duration conflictWindow = const Duration(minutes: 15),
  }) {
    if (targetScheduledStart == null) return const [];
    final conflicts = <RaceScheduleConflict>[];
    for (final existing in _raceAssignments) {
      if (!existing.isActive) continue;
      if (existing.userId != userId) continue;
      if (existing.raceId == targetRaceId) continue;
      if (existing.scheduledStart == null) continue;
      final diff = existing.scheduledStart!.difference(targetScheduledStart).abs();
      if (diff <= conflictWindow) {
        conflicts.add(
          RaceScheduleConflict(
            existingAssignment: existing,
            conflictingRaceId: existing.raceId,
            conflictingRaceName: existing.raceName,
            timeDifference: diff,
          ),
        );
      }
    }
    return conflicts;
  }

  RaceAssignmentResult assignRaceOfficial({
    required String raceId,
    required String raceName,
    required String tournamentId,
    required String organizationId,
    required String actorUserId,
    required String targetUserId,
    required String targetDisplayName,
    String? targetAvatarUrl,
    required RaceRole role,
    DateTime? scheduledStart,
  }) {
    final canAssign = evaluatePermission(
      userId: actorUserId,
      organizationId: organizationId,
      tournamentId: tournamentId,
      permission: HierarchicalPermissions.tournamentAssignOfficials,
    );
    if (!canAssign) {
      throw StateError(
        'Only authorized Tournament Owners, Admins, Managers, or Coordinators can assign race officials.',
      );
    }

    // Prevent duplicate active assignment for the exact same (raceId, userId, role)
    final duplicate = _raceAssignments
        .where(
          (a) =>
              a.raceId == raceId &&
              a.userId == targetUserId &&
              a.role == role &&
              a.isActive,
        )
        .firstOrNull;
    if (duplicate != null) {
      return RaceAssignmentResult(assignment: duplicate, conflicts: const []);
    }

    final conflicts = detectSchedulingConflicts(
      userId: targetUserId,
      targetRaceId: raceId,
      targetScheduledStart: scheduledStart,
    );

    final now = DateTime.now();
    final assignment = RaceAssignment(
      id: 'ra_${raceId}_${targetUserId}_${role.name}_${now.microsecondsSinceEpoch}',
      raceId: raceId,
      raceName: raceName,
      tournamentId: tournamentId,
      organizationId: organizationId,
      userId: targetUserId,
      displayName: targetDisplayName,
      avatarUrl: targetAvatarUrl,
      role: role,
      status: RaceAssignmentStatus.active,
      assignedBy: actorUserId,
      assignedAt: now,
      updatedAt: now,
      scheduledStart: scheduledStart,
    );
    _raceAssignments.add(assignment);

    _logAudit(
      organizationId: organizationId,
      tournamentId: tournamentId,
      raceId: raceId,
      performedBy: actorUserId,
      action: 'RACE_OFFICIAL_ASSIGNED',
      targetUserId: targetUserId,
      newValue: '$raceName:${role.name}',
    );
    _pushNotification(
      userId: targetUserId,
      organizationId: organizationId,
      tournamentId: tournamentId,
      raceId: raceId,
      type: 'ASSIGNED_TO_RACE',
      title: 'Race Assignment',
      message: 'Assigned as ${HierarchicalPermissions.raceRoleDisplayName(role)} for $raceName.',
    );
    notifyListeners();
    return RaceAssignmentResult(assignment: assignment, conflicts: conflicts);
  }

  List<RaceAssignmentResult> bulkAssignRaceOfficials({
    required List<({String raceId, String raceName, DateTime? scheduledStart})> races,
    required String tournamentId,
    required String organizationId,
    required String actorUserId,
    required List<({String userId, String displayName, String? avatarUrl})> officials,
    required RaceRole role,
  }) {
    final results = <RaceAssignmentResult>[];
    for (final race in races) {
      for (final official in officials) {
        results.add(
          assignRaceOfficial(
            raceId: race.raceId,
            raceName: race.raceName,
            tournamentId: tournamentId,
            organizationId: organizationId,
            actorUserId: actorUserId,
            targetUserId: official.userId,
            targetDisplayName: official.displayName,
            targetAvatarUrl: official.avatarUrl,
            role: role,
            scheduledStart: race.scheduledStart,
          ),
        );
      }
    }
    return results;
  }

  void removeRaceOfficial({
    required String assignmentId,
    required String actorUserId,
  }) {
    final idx = _raceAssignments.indexWhere((a) => a.id == assignmentId && a.isActive);
    if (idx < 0) return;
    final current = _raceAssignments[idx];
    final canAssign = evaluatePermission(
      userId: actorUserId,
      organizationId: current.organizationId,
      tournamentId: current.tournamentId,
      permission: HierarchicalPermissions.tournamentAssignOfficials,
    );
    if (!canAssign) {
      throw StateError('Unauthorized to remove race official.');
    }
    _raceAssignments[idx] = current.copyWith(status: RaceAssignmentStatus.removed);
    _logAudit(
      organizationId: current.organizationId,
      tournamentId: current.tournamentId,
      raceId: current.raceId,
      performedBy: actorUserId,
      action: 'RACE_OFFICIAL_REMOVED',
      targetUserId: current.userId,
      oldValue: current.role.name,
      newValue: 'removed',
    );
    _pushNotification(
      userId: current.userId,
      organizationId: current.organizationId,
      tournamentId: current.tournamentId,
      raceId: current.raceId,
      type: 'RACE_ASSIGNMENT_CHANGED',
      title: 'Race Assignment Removed',
      message: 'Removed from ${HierarchicalPermissions.raceRoleDisplayName(current.role)} in ${current.raceName}.',
    );
    notifyListeners();
  }

  List<RaceAssignment> getAssignmentsForRace(String raceId) {
    return _raceAssignments
        .where((a) => a.raceId == raceId && a.isActive)
        .toList();
  }

  List<RaceAssignment> getMyResponsibilities(String userId) {
    return _raceAssignments
        .where((a) => a.userId == userId && a.isActive)
        .toList();
  }

  // ---------------------------------------------------------------------------
  // PHASE 4: CENTRALIZED PERMISSION ENGINE
  // ---------------------------------------------------------------------------

  bool evaluatePermission({
    required String? userId,
    required String organizationId,
    String? tournamentId,
    String? raceId,
    required String permission,
    RaceLifecycleState? raceState,
    bool allowAdminOverride = false,
  }) {
    // 1. Authenticated?
    if (userId == null || userId.isEmpty) return false;

    // 2. Active organization member?
    final orgMem = getOrgMember(organizationId, userId);
    if (orgMem == null || !orgMem.isActive) return false;

    // Organization-level permissions
    if (permission.startsWith('org.')) {
      final grants =
          HierarchicalPermissions.orgRolePermissions[orgMem.role] ?? const {};
      return grants.contains(permission);
    }

    // 3. Tournament access & permission
    if (tournamentId == null || tournamentId.isEmpty) return false;
    final tRole = resolveTournamentRole(
      tournamentId: tournamentId,
      organizationId: organizationId,
      userId: userId,
    );
    if (tRole == null) return false;

    if (permission.startsWith('tournament.')) {
      final grants =
          HierarchicalPermissions.tournamentRolePermissions[tRole] ?? const {};
      return grants.contains(permission);
    }

    // 4. Race-level assignment & permission (never inherited from Org Admin unless explicit override)
    if (permission.startsWith('race.')) {
      if (raceId == null || raceId.isEmpty) return false;

      // State guard: approved results cannot be edited arbitrarily
      if (raceState == RaceLifecycleState.approved &&
          permission == HierarchicalPermissions.raceCaptureFinish) {
        return false;
      }

      final activeRaceAssignments = _raceAssignments
          .where(
            (a) =>
                a.raceId == raceId &&
                a.userId == userId &&
                a.isActive,
          )
          .toList();

      for (final assignment in activeRaceAssignments) {
        final grants =
            HierarchicalPermissions.raceRolePermissions[assignment.role] ??
                const {};
        if (grants.contains(permission)) {
          return true;
        }
      }

      // Viewing live race status is permitted for Tournament members (except blocked external)
      if (permission == HierarchicalPermissions.raceView) {
        return true;
      }

      if (allowAdminOverride &&
          (tRole == TournamentScopeRole.owner ||
              tRole == TournamentScopeRole.admin)) {
        return true;
      }
      return false;
    }

    return false;
  }

  // ---------------------------------------------------------------------------
  // PHASE 6: RACE READINESS VALIDATION & NOTIFICATIONS
  // ---------------------------------------------------------------------------

  RaceReadinessReport evaluateRaceReadiness({
    required String raceId,
    bool isLapBasedRace = false,
    bool requiresJudgeValidation = true,
    bool hasResultsAwaitingApproval = false,
  }) {
    final assignments = getAssignmentsForRace(raceId);
    final assignedRoles = assignments.map((a) => a.role).toSet();

    final missing = <RaceRole>[];
    if (!assignedRoles.contains(RaceRole.starter)) {
      missing.add(RaceRole.starter);
    }
    if (!assignedRoles.contains(RaceRole.finishLineRecorder)) {
      missing.add(RaceRole.finishLineRecorder);
    }
    if (isLapBasedRace && !assignedRoles.contains(RaceRole.lapRecorder)) {
      missing.add(RaceRole.lapRecorder);
    }
    if (requiresJudgeValidation && !assignedRoles.contains(RaceRole.raceJudge)) {
      missing.add(RaceRole.raceJudge);
    }

    final conflicts = <RaceScheduleConflict>[];
    for (final a in assignments) {
      conflicts.addAll(
        detectSchedulingConflicts(
          userId: a.userId,
          targetRaceId: raceId,
          targetScheduledStart: a.scheduledStart,
        ),
      );
    }

    final RaceReadinessState state;
    if (missing.isNotEmpty) {
      state = RaceReadinessState.missingOfficials;
    } else if (conflicts.isNotEmpty) {
      state = RaceReadinessState.assignmentConflict;
    } else if (hasResultsAwaitingApproval) {
      state = RaceReadinessState.awaitingApproval;
    } else {
      state = RaceReadinessState.ready;
    }

    return RaceReadinessReport(
      raceId: raceId,
      state: state,
      missingRequiredRoles: missing,
      conflicts: conflicts,
      hasResultsAwaitingApproval: hasResultsAwaitingApproval,
    );
  }

  void overrideReadinessWarning({
    required String organizationId,
    required String tournamentId,
    required String raceId,
    required String actorUserId,
    required String reason,
  }) {
    _logAudit(
      organizationId: organizationId,
      tournamentId: tournamentId,
      raceId: raceId,
      performedBy: actorUserId,
      action: 'RACE_READINESS_OVERRIDE',
      reason: reason,
    );
    notifyListeners();
  }

  List<RbacNotification> getNotificationsForUser(String userId) {
    return _notifications.where((n) => n.userId == userId).toList();
  }

  void acknowledgeNotification(String notificationId) {
    final idx = _notifications.indexWhere((n) => n.id == notificationId);
    if (idx >= 0) {
      _notifications[idx] = _notifications[idx].copyWith(isAcknowledged: true);
      notifyListeners();
    }
  }
}
