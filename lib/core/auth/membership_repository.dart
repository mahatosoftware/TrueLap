import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:truelap/core/auth/auth_models.dart';

class MembershipRepository {
  final FirebaseFirestore? _firestore;

  MembershipRepository({FirebaseFirestore? firestoreInstance})
      : _firestore = firestoreInstance;

  FirebaseFirestore? get firestore => _firestore;

  // In-memory offline cache for fast resolution and test environments
  final Map<String, OrganizationMembership> _orgMembershipsCache = {};
  final Map<String, EventMembership> _eventMembershipsCache = {};
  final Map<String, UserInvitation> _invitationsCache = {};
  final Map<String, CustomRole> _customRolesCache = {};
  final List<AuditLogRecord> _auditLogs = [];

  List<AuditLogRecord> get auditLogs => List.unmodifiable(_auditLogs);

  // -------------------------------------------------------------
  // ORGANIZATION MEMBERSHIP
  // -------------------------------------------------------------
  Future<OrganizationMembership?> getOrganizationMembership({
    required String organizationId,
    required String userId,
  }) async {
    final cacheKey = '${organizationId}_$userId';
    if (_orgMembershipsCache.containsKey(cacheKey)) {
      return _orgMembershipsCache[cacheKey];
    }

    final db = _firestore;
    if (db == null) return null;

    try {
      final doc = await db
          .collection('organizations')
          .doc(organizationId)
          .collection('members')
          .doc(userId)
          .get();

      if (!doc.exists || doc.data() == null) return null;
      final membership = OrganizationMembership.fromJson(doc.data()!);
      _orgMembershipsCache[cacheKey] = membership;
      return membership;
    } catch (e) {
      debugPrint('Error getting organization membership: $e');
      return null;
    }
  }

  Future<void> saveOrganizationMembership(OrganizationMembership membership) async {
    final cacheKey = '${membership.organizationId}_${membership.userId}';
    _orgMembershipsCache[cacheKey] = membership;

    final db = _firestore;
    if (db == null) return;

    await db
        .collection('organizations')
        .doc(membership.organizationId)
        .collection('members')
        .doc(membership.userId)
        .set(membership.toJson(), SetOptions(merge: true));
  }

  // -------------------------------------------------------------
  // EVENT MEMBERSHIP
  // -------------------------------------------------------------
  Future<EventMembership?> getEventMembership({
    required String organizationId,
    required String eventId,
    required String userId,
  }) async {
    final cacheKey = '${organizationId}_${eventId}_$userId';
    if (_eventMembershipsCache.containsKey(cacheKey)) {
      return _eventMembershipsCache[cacheKey];
    }

    final db = _firestore;
    if (db == null) return null;

    try {
      final doc = await db
          .collection('organizations')
          .doc(organizationId)
          .collection('events')
          .doc(eventId)
          .collection('members')
          .doc(userId)
          .get();

      if (!doc.exists || doc.data() == null) return null;
      final membership = EventMembership.fromJson(doc.data()!);
      _eventMembershipsCache[cacheKey] = membership;
      return membership;
    } catch (e) {
      debugPrint('Error getting event membership: $e');
      return null;
    }
  }

  Future<void> saveEventMembership(EventMembership membership) async {
    final cacheKey = '${membership.organizationId}_${membership.eventId}_${membership.userId}';
    _eventMembershipsCache[cacheKey] = membership;

    final db = _firestore;
    if (db == null) return;

    await db
        .collection('organizations')
        .doc(membership.organizationId)
        .collection('events')
        .doc(membership.eventId)
        .collection('members')
        .doc(membership.userId)
        .set(membership.toJson(), SetOptions(merge: true));
  }

  // -------------------------------------------------------------
  // INVITATIONS & ONBOARDING
  // -------------------------------------------------------------
  Future<void> createInvitation(UserInvitation invitation) async {
    _invitationsCache[invitation.invitationId] = invitation;

    await recordAuditLog(AuditLogRecord(
      auditId: 'aud_${DateTime.now().millisecondsSinceEpoch}',
      organizationId: invitation.organizationId,
      eventId: invitation.eventId,
      actorUserId: invitation.invitedBy,
      action: 'INVITATION_CREATED',
      resourceType: 'INVITATION',
      resourceId: invitation.invitationId,
      reason: 'Invited ${invitation.invitedUserEmail} with roles: ${invitation.roleIds}',
      timestamp: DateTime.now(),
    ));

    final db = _firestore;
    if (db == null) return;

    await db
        .collection('invitations')
        .doc(invitation.invitationId)
        .set(invitation.toJson(), SetOptions(merge: true));
  }

  Future<UserInvitation?> getInvitation(String invitationId) async {
    if (_invitationsCache.containsKey(invitationId)) {
      return _invitationsCache[invitationId];
    }

    final db = _firestore;
    if (db == null) return null;

    final doc = await db.collection('invitations').doc(invitationId).get();
    if (!doc.exists || doc.data() == null) return null;
    final inv = UserInvitation.fromJson(doc.data()!);
    _invitationsCache[invitationId] = inv;
    return inv;
  }

  /// Securely accepts an invitation, verifying email matches the authenticated user.
  Future<bool> acceptInvitation({
    required String invitationId,
    required String userId,
    required String userEmail,
  }) async {
    final invitation = await getInvitation(invitationId);
    if (invitation == null || !invitation.isPending) {
      return false; // Not found or already accepted/expired
    }

    // Verify invited identity against authenticated account
    if (invitation.invitedUserEmail.toLowerCase() != userEmail.toLowerCase()) {
      return false; // Email mismatch! Identity spoofing prevented
    }

    final acceptedInvitation = UserInvitation(
      invitationId: invitation.invitationId,
      organizationId: invitation.organizationId,
      eventId: invitation.eventId,
      invitedUserEmail: invitation.invitedUserEmail,
      invitedBy: invitation.invitedBy,
      roleIds: invitation.roleIds,
      resourceAssignments: invitation.resourceAssignments,
      secureTokenHash: invitation.secureTokenHash,
      invitationStatus: InvitationStatus.accepted,
      expiresAt: invitation.expiresAt,
      acceptedAt: DateTime.now(),
      createdAt: invitation.createdAt,
    );

    _invitationsCache[invitationId] = acceptedInvitation;

    // Activate membership
    if (invitation.eventId != null) {
      await saveEventMembership(EventMembership(
        userId: userId,
        organizationId: invitation.organizationId,
        eventId: invitation.eventId!,
        roleIds: invitation.roleIds,
        assignedResources: invitation.resourceAssignments,
        invitedBy: invitation.invitedBy,
        joinedAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
    } else {
      await saveOrganizationMembership(OrganizationMembership(
        userId: userId,
        organizationId: invitation.organizationId,
        roleIds: invitation.roleIds,
        invitedBy: invitation.invitedBy,
        joinedAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
    }

    await recordAuditLog(AuditLogRecord(
      auditId: 'aud_${DateTime.now().millisecondsSinceEpoch}',
      organizationId: invitation.organizationId,
      eventId: invitation.eventId,
      actorUserId: userId,
      action: 'INVITATION_ACCEPTED',
      resourceType: 'INVITATION',
      resourceId: invitationId,
      timestamp: DateTime.now(),
    ));

    return true;
  }

  // -------------------------------------------------------------
  // CUSTOM ROLES
  // -------------------------------------------------------------
  Future<void> saveCustomRole(CustomRole role) async {
    _customRolesCache[role.roleId] = role;

    final db = _firestore;
    if (db == null) return;

    await db
        .collection('organizations')
        .doc(role.organizationId)
        .collection('custom_roles')
        .doc(role.roleId)
        .set(role.toJson(), SetOptions(merge: true));
  }

  Future<List<CustomRole>> getCustomRoles(String organizationId) async {
    final cached = _customRolesCache.values
        .where((r) => r.organizationId == organizationId && r.isActive)
        .toList();
    if (cached.isNotEmpty) return cached;

    final db = _firestore;
    if (db == null) return [];

    try {
      final snapshot = await db
          .collection('organizations')
          .doc(organizationId)
          .collection('custom_roles')
          .where('isActive', isEqualTo: true)
          .get();

      final list = snapshot.docs.map((d) => CustomRole.fromJson(d.data())).toList();
      for (final r in list) {
        _customRolesCache[r.roleId] = r;
      }
      return list;
    } catch (e) {
      debugPrint('Error getting custom roles: $e');
      return [];
    }
  }

  // -------------------------------------------------------------
  // AUDIT LOGGING (APPEND-ONLY)
  // -------------------------------------------------------------
  Future<void> recordAuditLog(AuditLogRecord record) async {
    _auditLogs.add(record);

    final db = _firestore;
    if (db == null) return;

    try {
      await db.collection('audit_logs').doc(record.auditId).set(record.toJson());
    } catch (e) {
      debugPrint('Error writing audit log: $e');
    }
  }
}
