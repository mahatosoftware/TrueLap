import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:truelap/core/auth/tournament_rbac_models.dart';
import 'package:truelap/core/models/tournament_models.dart';

class TournamentAuthorizationException implements Exception {
  final String message;
  const TournamentAuthorizationException(this.message);
  @override
  String toString() => 'TournamentAuthorizationException: $message';
}

/// Centralized, tournament-scoped RBAC & Membership service.
/// Enforces:
/// - Single active primary Owner per tournament
/// - Default Viewer access for any user without an explicit active membership
/// - Validated single-use expiring invitations
/// - No privilege escalation or self-promotion
/// - Append-only audit trail
class TournamentRbacService extends ChangeNotifier {
  final Map<String, String> _tournamentOwners = {}; // tournamentId -> ownerId
  final Map<String, Map<String, TournamentMembership>> _membersByTournament = {};
  final Map<String, Map<String, TournamentInvitation>> _invitationsByTournament = {};
  final Map<String, List<TournamentAuditLog>> _auditLogsByTournament = {};

  static String hashToken(String rawToken) =>
      sha256.convert(utf8.encode(rawToken)).toString();

  /// Registers a tournament and automatically assigns [creatorUserId] as its primary Owner.
  Tournament registerTournamentOwner({
    required Tournament tournament,
    required String creatorUserId,
    required String creatorName,
    required String creatorEmail,
  }) {
    final now = DateTime.now();
    final owned = tournament.copyWith(ownerId: creatorUserId);
    _tournamentOwners[owned.id] = creatorUserId;
    _membersByTournament.putIfAbsent(owned.id, () => {})[creatorUserId] = TournamentMembership(
      membershipId: '${owned.id}__$creatorUserId',
      tournamentId: owned.id,
      userId: creatorUserId,
      displayName: creatorName,
      email: creatorEmail,
      role: TournamentRole.owner,
      membershipStatus: TournamentMembershipStatus.active,
      invitedBy: creatorUserId,
      acceptedAt: now,
      lastActiveAt: now,
      createdAt: now,
      updatedAt: now,
    );
    _recordAudit(
      tournamentId: owned.id,
      userId: creatorUserId,
      action: 'TOURNAMENT_CREATED',
      entityType: 'Tournament',
      entityId: owned.id,
      newData: 'owner=$creatorUserId',
    );
    notifyListeners();
    return owned;
  }

  /// Resolves the effective role for [userId] in [tournamentId].
  /// Any user without an explicit, active membership defaults to [TournamentRole.viewer].
  TournamentRole resolveEffectiveRole(String tournamentId, String? userId) {
    if (userId == null || userId.isEmpty) return TournamentRole.viewer;
    final member = _membersByTournament[tournamentId]?[userId];
    if (member == null || !member.isActive) {
      return TournamentRole.viewer;
    }
    return member.role;
  }

  TournamentMembership? getMembership(String tournamentId, String? userId) {
    if (userId == null) return null;
    return _membersByTournament[tournamentId]?[userId];
  }

  List<TournamentMembership> listMembers(String tournamentId) {
    return List.unmodifiable(_membersByTournament[tournamentId]?.values ?? const []);
  }

  List<TournamentInvitation> listInvitations(String tournamentId) {
    return List.unmodifiable(_invitationsByTournament[tournamentId]?.values ?? const []);
  }

  List<TournamentAuditLog> listAuditLogs(String tournamentId) {
    return List.unmodifiable(_auditLogsByTournament[tournamentId] ?? const []);
  }

  /// Evaluates whether [userId] holds [permission] in [tournamentId].
  /// Never infers administrative/operational access from authentication alone.
  bool hasPermission(String tournamentId, String? userId, String permission) {
    if (userId == null || userId.isEmpty) return false;
    final member = _membersByTournament[tournamentId]?[userId];
    if (member == null || !member.isActive) {
      return TournamentRoleMatrix.permissionsFor(TournamentRole.viewer).contains(permission);
    }
    return member.hasPermission(permission);
  }

  void requirePermission(String tournamentId, String? userId, String permission) {
    if (!hasPermission(tournamentId, userId, permission)) {
      throw TournamentAuthorizationException(
        'User ${userId ?? 'anonymous'} lacks permission "$permission" in tournament $tournamentId.',
      );
    }
  }

  /// Directly adds an active member (Owner or authorized Administrator).
  TournamentMembership addMember({
    required String tournamentId,
    required String actorUserId,
    required String targetUserId,
    required String displayName,
    required String email,
    required TournamentRole role,
    Set<String> customPermissions = const {},
  }) {
    requirePermission(tournamentId, actorUserId, TournamentPermissions.manageMembers);
    if (role == TournamentRole.owner) {
      throw const TournamentAuthorizationException(
        'Cannot assign Owner role directly. Use explicit ownership transfer.',
      );
    }
    _assertNoPrivilegeEscalation(
      tournamentId: tournamentId,
      actorUserId: actorUserId,
      targetRole: role,
      customPermissions: customPermissions,
    );

    final now = DateTime.now();
    final membership = TournamentMembership(
      membershipId: '${tournamentId}__$targetUserId',
      tournamentId: tournamentId,
      userId: targetUserId,
      displayName: displayName,
      email: email,
      role: role,
      customPermissions: Set<String>.from(customPermissions),
      membershipStatus: TournamentMembershipStatus.active,
      invitedBy: actorUserId,
      acceptedAt: now,
      lastActiveAt: now,
      createdAt: now,
      updatedAt: now,
    );
    _membersByTournament.putIfAbsent(tournamentId, () => {})[targetUserId] = membership;
    _recordAudit(
      tournamentId: tournamentId,
      userId: actorUserId,
      action: 'MEMBER_ADDED',
      entityType: 'TournamentMembership',
      entityId: membership.membershipId,
      newData: 'role=${role.name}',
    );
    notifyListeners();
    return membership;
  }

  /// Creates a pending single-use invitation. Receiving an invitation does NOT grant permissions.
  ({TournamentInvitation invitation, String rawToken}) inviteMember({
    required String tournamentId,
    required String actorUserId,
    required String emailOrUserId,
    required TournamentRole assignedRole,
    Set<String> customPermissions = const {},
    Duration ttl = const Duration(days: 7),
  }) {
    requirePermission(tournamentId, actorUserId, TournamentPermissions.manageMembers);
    if (assignedRole == TournamentRole.owner) {
      throw const TournamentAuthorizationException('Cannot invite a user as primary Owner.');
    }
    _assertNoPrivilegeEscalation(
      tournamentId: tournamentId,
      actorUserId: actorUserId,
      targetRole: assignedRole,
      customPermissions: customPermissions,
    );

    final now = DateTime.now();
    final rawToken = 'tl_inv_${tournamentId}_${now.microsecondsSinceEpoch}';
    final invitation = TournamentInvitation(
      invitationId: 'inv_${now.microsecondsSinceEpoch}',
      tournamentId: tournamentId,
      emailOrUserId: emailOrUserId,
      assignedRole: assignedRole,
      customPermissions: Set<String>.from(customPermissions),
      invitedBy: actorUserId,
      invitationTokenHash: hashToken(rawToken),
      status: TournamentInvitationStatus.pending,
      expiresAt: now.add(ttl),
      createdAt: now,
    );
    _invitationsByTournament.putIfAbsent(tournamentId, () => {})[invitation.invitationId] = invitation;
    _recordAudit(
      tournamentId: tournamentId,
      userId: actorUserId,
      action: 'INVITATION_SENT',
      entityType: 'TournamentInvitation',
      entityId: invitation.invitationId,
      newData: 'target=$emailOrUserId,role=${assignedRole.name}',
    );
    notifyListeners();
    return (invitation: invitation, rawToken: rawToken);
  }

  /// Accepts a pending invitation after validating token, expiration, and revocation.
  TournamentMembership acceptInvitation({
    required String tournamentId,
    required String invitationId,
    required String rawToken,
    required String acceptingUserId,
    required String displayName,
    required String email,
    DateTime? nowOverride,
  }) {
    final inv = _invitationsByTournament[tournamentId]?[invitationId];
    if (inv == null) {
      throw const TournamentAuthorizationException('Invitation not found.');
    }
    if (inv.status == TournamentInvitationStatus.revoked) {
      throw const TournamentAuthorizationException('Invitation has been revoked.');
    }
    if (inv.status == TournamentInvitationStatus.accepted) {
      throw const TournamentAuthorizationException('Invitation has already been used.');
    }
    final now = nowOverride ?? DateTime.now();
    if (inv.status == TournamentInvitationStatus.expired || inv.isExpiredAt(now)) {
      _invitationsByTournament[tournamentId]![invitationId] =
          inv.copyWith(status: TournamentInvitationStatus.expired);
      throw const TournamentAuthorizationException('Invitation has expired.');
    }
    if (inv.invitationTokenHash != hashToken(rawToken)) {
      throw const TournamentAuthorizationException('Invalid invitation token.');
    }

    _invitationsByTournament[tournamentId]![invitationId] = inv.copyWith(
      status: TournamentInvitationStatus.accepted,
      acceptedAt: now,
    );

    final membership = TournamentMembership(
      membershipId: '${tournamentId}__$acceptingUserId',
      tournamentId: tournamentId,
      userId: acceptingUserId,
      displayName: displayName,
      email: email,
      role: inv.assignedRole,
      customPermissions: inv.customPermissions,
      membershipStatus: TournamentMembershipStatus.active,
      invitedBy: inv.invitedBy,
      invitedAt: inv.createdAt,
      acceptedAt: now,
      lastActiveAt: now,
      createdAt: now,
      updatedAt: now,
    );
    _membersByTournament.putIfAbsent(tournamentId, () => {})[acceptingUserId] = membership;
    _recordAudit(
      tournamentId: tournamentId,
      userId: acceptingUserId,
      action: 'INVITATION_ACCEPTED',
      entityType: 'TournamentMembership',
      entityId: membership.membershipId,
      newData: 'role=${inv.assignedRole.name}',
    );
    notifyListeners();
    return membership;
  }

  void revokeInvitation({
    required String tournamentId,
    required String actorUserId,
    required String invitationId,
  }) {
    requirePermission(tournamentId, actorUserId, TournamentPermissions.manageMembers);
    final inv = _invitationsByTournament[tournamentId]?[invitationId];
    if (inv == null) return;
    _invitationsByTournament[tournamentId]![invitationId] =
        inv.copyWith(status: TournamentInvitationStatus.revoked);
    _recordAudit(
      tournamentId: tournamentId,
      userId: actorUserId,
      action: 'INVITATION_REVOKED',
      entityType: 'TournamentInvitation',
      entityId: invitationId,
      previousData: inv.status.name,
      newData: 'revoked',
    );
    notifyListeners();
  }

  TournamentMembership changeMemberRole({
    required String tournamentId,
    required String actorUserId,
    required String targetUserId,
    required TournamentRole newRole,
    Set<String>? customPermissions,
    String? reason,
  }) {
    requirePermission(tournamentId, actorUserId, TournamentPermissions.manageMembers);
    final existing = _membersByTournament[tournamentId]?[targetUserId];
    if (existing == null) {
      throw const TournamentAuthorizationException('Target member not found.');
    }
    if (existing.role == TournamentRole.owner) {
      throw const TournamentAuthorizationException('Cannot demote or modify the primary Owner.');
    }
    if (newRole == TournamentRole.owner) {
      throw const TournamentAuthorizationException('Cannot promote a member to Owner. Use ownership transfer.');
    }
    _assertNoPrivilegeEscalation(
      tournamentId: tournamentId,
      actorUserId: actorUserId,
      targetRole: newRole,
      customPermissions: customPermissions ?? existing.customPermissions,
    );

    final updated = existing.copyWith(
      role: newRole,
      customPermissions: customPermissions,
      updatedAt: DateTime.now(),
    );
    _membersByTournament[tournamentId]![targetUserId] = updated;
    _recordAudit(
      tournamentId: tournamentId,
      userId: actorUserId,
      action: 'ROLE_CHANGED',
      entityType: 'TournamentMembership',
      entityId: existing.membershipId,
      previousData: existing.role.name,
      newData: newRole.name,
      reason: reason,
    );
    notifyListeners();
    return updated;
  }

  /// Enrolls a user who joined via Tournament QR code or 7-char ID + PIN.
  /// Assigns [TournamentRole.viewer] initially so the Owner / Organizers can
  /// subsequently assign their operational role in [TournamentMembersScreen].
  TournamentMembership joinMemberViaQr({
    required String tournamentId,
    required String userId,
    required String displayName,
    required String email,
  }) {
    final map = _membersByTournament.putIfAbsent(tournamentId, () => {});
    final existing = map[userId];
    if (existing != null) {
      return existing;
    }
    final now = DateTime.now();
    final membership = TournamentMembership(
      membershipId: 'qr_${tournamentId}_$userId',
      tournamentId: tournamentId,
      userId: userId,
      displayName: displayName.isEmpty ? 'Joined Official' : displayName,
      email: email,
      role: TournamentRole.viewer,
      membershipStatus: TournamentMembershipStatus.active,
      invitedBy: 'qr_join',
      createdAt: now,
      updatedAt: now,
    );
    map[userId] = membership;
    _recordAudit(
      tournamentId: tournamentId,
      userId: userId,
      action: 'MEMBER_JOINED_VIA_QR',
      entityType: 'TournamentMembership',
      entityId: membership.membershipId,
      newData: '${membership.displayName} (${membership.role.name})',
    );
    notifyListeners();
    return membership;
  }

  void removeMember({
    required String tournamentId,
    required String actorUserId,
    required String targetUserId,
    String? reason,
  }) {
    requirePermission(tournamentId, actorUserId, TournamentPermissions.manageMembers);
    final existing = _membersByTournament[tournamentId]?[targetUserId];
    if (existing == null) return;
    if (existing.role == TournamentRole.owner || _tournamentOwners[tournamentId] == targetUserId) {
      throw const TournamentAuthorizationException('Cannot remove the primary tournament Owner.');
    }
    _membersByTournament[tournamentId]![targetUserId] = existing.copyWith(
      membershipStatus: TournamentMembershipStatus.removed,
      updatedAt: DateTime.now(),
    );
    _recordAudit(
      tournamentId: tournamentId,
      userId: actorUserId,
      action: 'MEMBER_REMOVED',
      entityType: 'TournamentMembership',
      entityId: existing.membershipId,
      previousData: existing.role.name,
      newData: 'removed',
      reason: reason,
    );
    notifyListeners();
  }

  void suspendMember({
    required String tournamentId,
    required String actorUserId,
    required String targetUserId,
    String? reason,
  }) {
    requirePermission(tournamentId, actorUserId, TournamentPermissions.manageMembers);
    final existing = _membersByTournament[tournamentId]?[targetUserId];
    if (existing == null) return;
    if (existing.role == TournamentRole.owner) {
      throw const TournamentAuthorizationException('Cannot suspend the primary tournament Owner.');
    }
    _membersByTournament[tournamentId]![targetUserId] = existing.copyWith(
      membershipStatus: TournamentMembershipStatus.suspended,
      updatedAt: DateTime.now(),
    );
    _recordAudit(
      tournamentId: tournamentId,
      userId: actorUserId,
      action: 'MEMBER_SUSPENDED',
      entityType: 'TournamentMembership',
      entityId: existing.membershipId,
      previousData: existing.membershipStatus.name,
      newData: 'suspended',
      reason: reason,
    );
    notifyListeners();
  }

  /// Transfers primary ownership to an existing active member.
  /// Requires [explicitConfirmation] == true and actor == current Owner.
  void transferOwnership({
    required String tournamentId,
    required String currentOwnerId,
    required String newOwnerId,
    required bool explicitConfirmation,
    String? reason,
  }) {
    if (!explicitConfirmation) {
      throw const TournamentAuthorizationException(
        'Ownership transfer requires explicit confirmation.',
      );
    }
    requirePermission(tournamentId, currentOwnerId, TournamentPermissions.transferOwnership);
    final actualOwner = _tournamentOwners[tournamentId];
    if (actualOwner != currentOwnerId) {
      throw const TournamentAuthorizationException('Only the current primary Owner can transfer ownership.');
    }
    final target = _membersByTournament[tournamentId]?[newOwnerId];
    if (target == null || !target.isActive) {
      throw const TournamentAuthorizationException('New owner must be an active tournament member.');
    }

    final now = DateTime.now();
    final oldOwnerMember = _membersByTournament[tournamentId]![currentOwnerId]!;
    _membersByTournament[tournamentId]![currentOwnerId] = oldOwnerMember.copyWith(
      role: TournamentRole.administrator,
      updatedAt: now,
    );
    _membersByTournament[tournamentId]![newOwnerId] = target.copyWith(
      role: TournamentRole.owner,
      updatedAt: now,
    );
    _tournamentOwners[tournamentId] = newOwnerId;

    _recordAudit(
      tournamentId: tournamentId,
      userId: currentOwnerId,
      action: 'OWNERSHIP_TRANSFERRED',
      entityType: 'Tournament',
      entityId: tournamentId,
      previousData: currentOwnerId,
      newData: newOwnerId,
      reason: reason ?? 'Explicit ownership transfer',
    );
    notifyListeners();
  }

  /// Records operational/race/participant/device audit entries from authorized callers.
  void logOperationAudit({
    required String tournamentId,
    required String actorUserId,
    required String requiredPermission,
    required String action,
    required String entityType,
    required String entityId,
    String? previousData,
    String? newData,
    String? reason,
  }) {
    requirePermission(tournamentId, actorUserId, requiredPermission);
    _recordAudit(
      tournamentId: tournamentId,
      userId: actorUserId,
      action: action,
      entityType: entityType,
      entityId: entityId,
      previousData: previousData,
      newData: newData,
      reason: reason,
    );
    notifyListeners();
  }

  void _assertNoPrivilegeEscalation({
    required String tournamentId,
    required String actorUserId,
    required TournamentRole targetRole,
    required Set<String> customPermissions,
  }) {
    final actor = _membersByTournament[tournamentId]?[actorUserId];
    if (actor == null || !actor.isActive) {
      throw const TournamentAuthorizationException('Actor is not an active member.');
    }
    if (actor.role == TournamentRole.owner) return;

    final actorPerms = actor.effectivePermissions;
    final targetPerms = {
      ...TournamentRoleMatrix.permissionsFor(targetRole),
      ...customPermissions,
    };
    final exceeding = targetPerms.difference(actorPerms);
    if (exceeding.isNotEmpty) {
      throw TournamentAuthorizationException(
        'Cannot grant permissions exceeding actor authority: ${exceeding.join(', ')}',
      );
    }
  }

  void _recordAudit({
    required String tournamentId,
    required String userId,
    required String action,
    required String entityType,
    required String entityId,
    String? previousData,
    String? newData,
    String? reason,
  }) {
    _auditLogsByTournament.putIfAbsent(tournamentId, () => []).add(
          TournamentAuditLog(
            auditId: 'aud_${DateTime.now().microsecondsSinceEpoch}',
            tournamentId: tournamentId,
            userId: userId,
            action: action,
            entityType: entityType,
            entityId: entityId,
            previousData: previousData,
            newData: newData,
            reason: reason,
            createdAt: DateTime.now(),
          ),
        );
  }
}
