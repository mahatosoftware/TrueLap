import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/services/notification_service.dart';

enum OrganizationJoinOutcome {
  joinedImmediately,
  alreadyMember,
  pendingApproval,
  alreadyPending,
  notFound,
}

class OrganizationJoinResult {
  final OrganizationJoinOutcome outcome;
  final Organization? organization;
  final String message;

  const OrganizationJoinResult({
    required this.outcome,
    this.organization,
    required this.message,
  });

  bool get isJoined =>
      outcome == OrganizationJoinOutcome.joinedImmediately ||
      outcome == OrganizationJoinOutcome.alreadyMember;
}

class OrganizationLeaveResult {
  final bool success;
  final bool requiresAdminTransfer;
  final Organization? updatedOrganization;
  final String message;

  const OrganizationLeaveResult({
    required this.success,
    this.requiresAdminTransfer = false,
    this.updatedOrganization,
    required this.message,
  });
}

/// Manages Organization creation, QR/code joining, one-time invite codes,
/// admin approval workflows, and successor-protected leaving.
class OrganizationGroupService {
  static const String _codeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final FirebaseFirestore? _injectedFirestore;
  final NotificationService _notificationService;
  final Map<String, OrganizationJoinRequest> _localJoinRequests = {};

  OrganizationGroupService({
    FirebaseFirestore? firestore,
    NotificationService? notificationService,
  })  : _injectedFirestore = firestore,
        _notificationService = notificationService ?? NotificationService(firestore: firestore);

  NotificationService get notificationService => _notificationService;

  List<OrganizationJoinRequest> get localJoinRequests =>
      List.unmodifiable(_localJoinRequests.values);

  FirebaseFirestore? get _firestore {
    if (_injectedFirestore != null) return _injectedFirestore;
    if (FirestoreService().isFirebaseInitialized) {
      return FirebaseFirestore.instance;
    }
    return null;
  }

  /// Generates a collision-resistant 7-character uppercase join code
  /// avoiding ambiguous characters (I, 1, O, 0).
  static String generateJoinCode({int length = 7}) {
    final rnd = Random.secure();
    return String.fromCharCodes(
      Iterable.generate(
        length,
        (_) => _codeChars.codeUnitAt(rnd.nextInt(_codeChars.length)),
      ),
    );
  }

  /// Sanitizes a scanned QR payload, deep link, universal link, or raw code/ID.
  /// Supports:
  /// - `truelap://org/join?orgId=org_123&code=ABC1234&name=...`
  /// - `https://truelap.app/join/ABC1234?utm_source=qr`
  /// - Raw org ID (`org_12345`) or join code (`ABC1234`)
  static ({String? orgId, String? code, String? name}) parseJoinPayload(
    String raw,
  ) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return (orgId: null, code: null, name: null);
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null &&
        (uri.scheme == 'truelap' ||
            uri.scheme == 'http' ||
            uri.scheme == 'https')) {
      final qOrgId = uri.queryParameters['orgId']?.trim();
      final qCode = uri.queryParameters['code']?.trim().toUpperCase();
      final qName = uri.queryParameters['name']?.trim();
      if ((qOrgId != null && qOrgId.isNotEmpty) ||
          (qCode != null && qCode.isNotEmpty)) {
        return (
          orgId: (qOrgId != null && qOrgId.isNotEmpty) ? qOrgId : null,
          code: (qCode != null && qCode.isNotEmpty) ? qCode : null,
          name: (qName != null && qName.isNotEmpty) ? qName : null,
        );
      }

      // Handle path-based universal links like https://app.truelap.com/join/ABC1234/
      var pathToken = trimmed;
      if (pathToken.contains('/join/')) {
        pathToken = pathToken.split('/join/').last;
      } else if (pathToken.contains('/org/')) {
        pathToken = pathToken.split('/org/').last;
      }
      if (pathToken.contains('?')) pathToken = pathToken.split('?').first;
      if (pathToken.contains('#')) pathToken = pathToken.split('#').first;
      while (pathToken.endsWith('/')) {
        pathToken = pathToken.substring(0, pathToken.length - 1);
      }
      pathToken = pathToken.trim();
      if (pathToken.isNotEmpty) {
        final isOrgId = pathToken.toLowerCase().startsWith('org_');
        return (
          orgId: isOrgId ? pathToken : null,
          code: isOrgId ? null : pathToken.toUpperCase(),
          name: null,
        );
      }
    }

    // Raw string: strip query/fragment/trailing slashes if any
    var clean = trimmed;
    if (clean.contains('?')) clean = clean.split('?').first;
    if (clean.contains('#')) clean = clean.split('#').first;
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    clean = clean.trim();
    if (clean.isEmpty) return (orgId: null, code: null, name: null);

    final looksLikeOrgId = clean.toLowerCase().startsWith('org_');
    return (
      orgId: looksLikeOrgId ? clean : null,
      code: clean.toUpperCase(),
      name: null,
    );
  }

  /// Creates an [Organization] with unique ID, join code, and creator as owner/admin.
  Organization buildNewOrganization({
    required String name,
    required String type,
    required String creatorUserId,
    String address = '',
    String contactInfo = '',
    String? id,
    String? joinCode,
  }) {
    final orgId = id ?? 'org_${DateTime.now().millisecondsSinceEpoch}';
    final code = (joinCode != null && joinCode.trim().isNotEmpty)
        ? joinCode.trim().toUpperCase()
        : generateJoinCode();
    return Organization(
      id: orgId,
      name: name.trim(),
      type: type,
      address: address.trim(),
      contactInfo: contactInfo.trim(),
      createdAt: DateTime.now(),
      joinCode: code,
      memberIds: creatorUserId.isNotEmpty ? [creatorUserId] : const [],
      adminIds: creatorUserId.isNotEmpty ? [creatorUserId] : const [],
      createdBy: creatorUserId,
    );
  }

  Future<({String name, String email, String? photoUrl})> _resolveApplicantInfo({
    FirebaseFirestore? firestore,
    required String userId,
    String applicantName = '',
    String applicantEmail = '',
    String? applicantPhotoUrl,
  }) async {
    var name = applicantName.trim();
    var email = applicantEmail.trim();
    var photoUrl = applicantPhotoUrl;

    if ((name.isEmpty || email.isEmpty) && firestore != null && userId.isNotEmpty) {
      try {
        final userDoc = await firestore.collection('users').doc(userId).get();
        if (userDoc.exists && userDoc.data() != null) {
          final data = userDoc.data()!;
          if (name.isEmpty) {
            name = (data['displayName'] as String? ?? '').trim();
          }
          if (email.isEmpty) {
            email = (data['email'] as String? ?? '').trim();
          }
          photoUrl ??= data['photoUrl'] as String? ?? data['profilePhotoUrl'] as String?;
        }
      } catch (_) {}
    }

    if (name.isEmpty && email.isNotEmpty) {
      name = email.split('@').first;
    }
    return (name: name, email: email, photoUrl: photoUrl);
  }

  /// Looks up an organization by ID, permanent joinCode, or one-time code,
  /// and executes the dual-tier join logic atomically.
  Future<OrganizationJoinResult> joinOrganization({
    required String rawPayloadOrCode,
    required String userId,
    required List<Organization> localOrganizations,
    bool requireAdminApprovalForGeneralCode = false,
    String applicantName = '',
    String applicantEmail = '',
    String? applicantPhotoUrl,
  }) async {
    final parsed = parseJoinPayload(rawPayloadOrCode);
    final orgIdQuery = parsed.orgId;
    final codeQuery = parsed.code;

    if (orgIdQuery == null && codeQuery == null) {
      return const OrganizationJoinResult(
        outcome: OrganizationJoinOutcome.notFound,
        message: 'Please enter a valid Organization ID, Join Code, or QR link.',
      );
    }

    // 1. Try Firestore transaction if available
    final firestore = _firestore;
    if (firestore != null) {
      final info = await _resolveApplicantInfo(
        firestore: firestore,
        userId: userId,
        applicantName: applicantName,
        applicantEmail: applicantEmail,
        applicantPhotoUrl: applicantPhotoUrl,
      );
      final result = await _joinInFirestore(
        firestore: firestore,
        orgIdQuery: orgIdQuery,
        codeQuery: codeQuery,
        userId: userId,
        requireAdminApprovalForGeneralCode: requireAdminApprovalForGeneralCode,
        applicantName: info.name,
        applicantEmail: info.email,
        applicantPhotoUrl: info.photoUrl,
      );
      if (result.outcome != OrganizationJoinOutcome.notFound) {
        return result;
      }
    }

    // 2. Local / offline cache resolution
    final target = _findMatchingLocalOrg(
      localOrganizations,
      orgIdQuery: orgIdQuery,
      codeQuery: codeQuery,
    );
    if (target == null || target.isPendingDelete) {
      return OrganizationJoinResult(
        outcome: OrganizationJoinOutcome.notFound,
        message: 'Organization "${orgIdQuery ?? codeQuery}" not found.',
      );
    }

    return _applyJoinMutation(
      target: target,
      userId: userId,
      submittedCode: codeQuery,
      requireAdminApprovalForGeneralCode: requireAdminApprovalForGeneralCode,
    );
  }

  Organization? _findMatchingLocalOrg(
    List<Organization> orgs, {
    String? orgIdQuery,
    String? codeQuery,
  }) {
    for (final org in orgs) {
      if (orgIdQuery != null && org.id == orgIdQuery) return org;
      if (codeQuery != null &&
          (org.effectiveJoinCode == codeQuery ||
              org.id.toUpperCase() == codeQuery ||
              org.oneTimeCodes.contains(codeQuery))) {
        return org;
      }
    }
    return null;
  }

  OrganizationJoinResult _applyJoinMutation({
    required Organization target,
    required String userId,
    String? submittedCode,
    required bool requireAdminApprovalForGeneralCode,
  }) {
    if (target.memberIds.contains(userId) || target.adminIds.contains(userId)) {
      return OrganizationJoinResult(
        outcome: OrganizationJoinOutcome.alreadyMember,
        organization: target,
        message: 'You are already a member of ${target.name}.',
      );
    }

    final isOneTimeCode =
        submittedCode != null && target.oneTimeCodes.contains(submittedCode);
    if (isOneTimeCode) {
      final updated = target.copyWith(
        memberIds: [...target.memberIds, userId],
        pendingMemberIds:
            target.pendingMemberIds.where((id) => id != userId).toList(),
        oneTimeCodes:
            target.oneTimeCodes.where((c) => c != submittedCode).toList(),
      );
      return OrganizationJoinResult(
        outcome: OrganizationJoinOutcome.joinedImmediately,
        organization: updated,
        message: 'Joined ${target.name} with one-time invite code.',
      );
    }

    if (requireAdminApprovalForGeneralCode && target.adminIds.isNotEmpty) {
      if (target.pendingMemberIds.contains(userId)) {
        return OrganizationJoinResult(
          outcome: OrganizationJoinOutcome.alreadyPending,
          organization: target,
          message: 'Join request already pending admin approval.',
        );
      }
      final updated = target.copyWith(
        pendingMemberIds: [...target.pendingMemberIds, userId],
      );
      return OrganizationJoinResult(
        outcome: OrganizationJoinOutcome.pendingApproval,
        organization: updated,
        message: 'Join request sent to ${target.name} administrators.',
      );
    }

    final updated = target.copyWith(
      memberIds: [...target.memberIds, userId],
    );
    return OrganizationJoinResult(
      outcome: OrganizationJoinOutcome.joinedImmediately,
      organization: updated,
      message: 'Joined ${target.name} successfully!',
    );
  }

  Future<OrganizationJoinResult> _joinInFirestore({
    required FirebaseFirestore firestore,
    String? orgIdQuery,
    String? codeQuery,
    required String userId,
    required bool requireAdminApprovalForGeneralCode,
    String applicantName = '',
    String applicantEmail = '',
    String? applicantPhotoUrl,
  }) async {
    final col = firestore.collection('organizations');
    DocumentReference<Map<String, dynamic>>? docRef;

    if (orgIdQuery != null) {
      try {
        final candidate = col.doc(orgIdQuery);
        final snap = await candidate.get();
        if (snap.exists) docRef = candidate;
      } catch (e) {
        throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
          message: 'Lookup by orgId($orgIdQuery) failed: $e',
        );
      }
    }
    if (docRef == null && codeQuery != null) {
      try {
        final byCode = await col.where('joinCode', isEqualTo: codeQuery).limit(1).get();
        if (byCode.docs.isNotEmpty) {
          docRef = byCode.docs.first.reference;
        } else {
          final byOneTime =
              await col.where('oneTimeCodes', arrayContains: codeQuery).limit(1).get();
          if (byOneTime.docs.isNotEmpty) {
            docRef = byOneTime.docs.first.reference;
          }
        }
      } catch (e) {
        throw FirebaseException(
          plugin: 'cloud_firestore',
          code: 'permission-denied',
          message: 'Lookup by code($codeQuery) failed: $e',
        );
      }
    }

    if (docRef == null) {
      return const OrganizationJoinResult(
        outcome: OrganizationJoinOutcome.notFound,
        message: 'Organization not found.',
      );
    }

    final targetDocRef = docRef;
    try {
      return await firestore.runTransaction((tx) async {
        final snap = await tx.get(targetDocRef);
        if (!snap.exists || snap.data() == null) {
          return const OrganizationJoinResult(
            outcome: OrganizationJoinOutcome.notFound,
            message: 'Organization not found.',
          );
        }
        final org = Organization.fromJson(snap.data()!);
        if (org.isPendingDelete) {
          return const OrganizationJoinResult(
            outcome: OrganizationJoinOutcome.notFound,
            message: 'Organization is no longer active.',
          );
        }
        final result = _applyJoinMutation(
          target: org,
          userId: userId,
          submittedCode: codeQuery,
          requireAdminApprovalForGeneralCode: requireAdminApprovalForGeneralCode,
        );
        if (result.organization != null &&
            result.outcome == OrganizationJoinOutcome.pendingApproval) {
          tx.update(targetDocRef, {
            'pendingMemberIds': FieldValue.arrayUnion([userId]),
            'updatedAt': DateTime.now().toIso8601String(),
          });
          final now = DateTime.now();
          final reqId = 'req_${userId}_${now.millisecondsSinceEpoch}';
          final req = OrganizationJoinRequest(
            id: reqId,
            organizationId: org.id,
            organizationName: org.name,
            organizationCode: org.effectiveJoinCode,
            organizationType: org.type,
            userId: userId,
            applicantName: applicantName,
            applicantEmail: applicantEmail,
            applicantPhotoUrl: applicantPhotoUrl,
            status: JoinRequestStatus.pending,
            createdAt: now,
            updatedAt: now,
          );
          _localJoinRequests[reqId] = req;
          tx.set(
            targetDocRef.collection('joinRequests').doc(reqId),
            req.toJson(),
          );
        } else if (result.organization != null &&
            result.outcome == OrganizationJoinOutcome.joinedImmediately) {
          final updates = <String, dynamic>{
            'memberIds': FieldValue.arrayUnion([userId]),
            'updatedAt': DateTime.now().toIso8601String(),
          };
          if (result.organization!.pendingMemberIds.length !=
              org.pendingMemberIds.length) {
            updates['pendingMemberIds'] = FieldValue.arrayRemove([userId]);
          }
          if (result.organization!.oneTimeCodes.length !=
              org.oneTimeCodes.length) {
            updates['oneTimeCodes'] = result.organization!.oneTimeCodes;
          }
          tx.update(targetDocRef, updates);
          tx.set(
            targetDocRef.collection('members').doc(userId),
            {
              'id': 'orgmem_${org.id}_$userId',
              'organizationId': org.id,
              'userId': userId,
              'role': 'member',
              'status': 'active',
              'membershipStatus': 'active',
              'joinedAt': DateTime.now().toIso8601String(),
            },
            SetOptions(merge: true),
          );
        }
        return result;
      });
    } catch (e) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Join transaction failed for ${targetDocRef.id}: $e',
      );
    }
  }

  /// Generates a disposable single-use one-time invite code for [org].
  Future<({Organization organization, String code})> generateOneTimeInviteCode(
    Organization org,
  ) async {
    final code = generateJoinCode(length: 8);
    final updated = org.copyWith(
      oneTimeCodes: [...org.oneTimeCodes, code],
    );
    final firestore = _firestore;
    if (firestore != null) {
      await firestore
          .collection('organizations')
          .doc(org.id)
          .update({'oneTimeCodes': FieldValue.arrayUnion([code])});
    }
    return (organization: updated, code: code);
  }

  /// Approves a pending member atomically.
  Future<Organization> approvePendingMember(
    Organization org,
    String memberId, {
    String reviewerUserId = '',
  }) async {
    final updated = org.copyWith(
      pendingMemberIds:
          org.pendingMemberIds.where((id) => id != memberId).toList(),
      memberIds: org.memberIds.contains(memberId)
          ? org.memberIds
          : [...org.memberIds, memberId],
    );
    final now = DateTime.now();
    for (final entry in _localJoinRequests.entries.toList()) {
      if (entry.value.organizationId == org.id &&
          entry.value.userId == memberId &&
          entry.value.isPending) {
        _localJoinRequests[entry.key] = entry.value.copyWith(
          status: JoinRequestStatus.approved,
          reviewedBy: reviewerUserId.isNotEmpty ? reviewerUserId : null,
          reviewedAt: now,
          updatedAt: now,
        );
      }
    }
    final firestore = _firestore;
    if (firestore != null) {
      final orgRef = firestore.collection('organizations').doc(org.id);
      final pendingReqs = await orgRef
          .collection('joinRequests')
          .where('userId', isEqualTo: memberId)
          .where('status', isEqualTo: 'pending')
          .get();

      final firstReqData =
          pendingReqs.docs.isNotEmpty ? pendingReqs.docs.first.data() : null;
      final applicantName = (firstReqData?['applicantName'] as String?)?.trim() ?? '';
      final applicantEmail = (firstReqData?['applicantEmail'] as String?)?.trim() ?? '';

      final batch = firestore.batch();
      batch.set(orgRef, updated.toJson(), SetOptions(merge: true));
      batch.set(
        orgRef.collection('members').doc(memberId),
        {
          'id': 'orgmem_${org.id}_$memberId',
          'organizationId': org.id,
          'userId': memberId,
          if (applicantName.isNotEmpty) 'displayName': applicantName,
          if (applicantEmail.isNotEmpty) 'email': applicantEmail,
          'role': 'member',
          'roleIds': const ['MEMBER'],
          'status': 'active',
          'membershipStatus': 'active',
          'joinedAt': now.toIso8601String(),
          if (reviewerUserId.isNotEmpty) 'invitedBy': reviewerUserId,
        },
        SetOptions(merge: true),
      );
      for (final doc in pendingReqs.docs) {
        batch.update(doc.reference, {
          'status': JoinRequestStatus.approved.name,
          'updatedAt': now.toIso8601String(),
          'reviewedAt': now.toIso8601String(),
          if (reviewerUserId.isNotEmpty) 'reviewedBy': reviewerUserId,
        });
      }
      await batch.commit();
    }
    return updated;
  }

  /// Rejects a pending member atomically.
  Future<Organization> rejectPendingMember(
    Organization org,
    String memberId, {
    String reviewerUserId = '',
    String? reason,
  }) async {
    final updated = org.copyWith(
      pendingMemberIds:
          org.pendingMemberIds.where((id) => id != memberId).toList(),
    );
    final now = DateTime.now();
    for (final entry in _localJoinRequests.entries.toList()) {
      if (entry.value.organizationId == org.id &&
          entry.value.userId == memberId &&
          entry.value.isPending) {
        _localJoinRequests[entry.key] = entry.value.copyWith(
          status: JoinRequestStatus.rejected,
          reviewedBy: reviewerUserId.isNotEmpty ? reviewerUserId : null,
          reviewedAt: now,
          updatedAt: now,
          rejectionReason: reason,
        );
      }
    }
    final firestore = _firestore;
    if (firestore != null) {
      final orgRef = firestore.collection('organizations').doc(org.id);
      final pendingReqs = await orgRef
          .collection('joinRequests')
          .where('userId', isEqualTo: memberId)
          .where('status', isEqualTo: 'pending')
          .get();

      final batch = firestore.batch();
      batch.set(orgRef, updated.toJson(), SetOptions(merge: true));
      for (final doc in pendingReqs.docs) {
        batch.update(doc.reference, {
          'status': JoinRequestStatus.rejected.name,
          'updatedAt': now.toIso8601String(),
          'reviewedAt': now.toIso8601String(),
          if (reviewerUserId.isNotEmpty) 'reviewedBy': reviewerUserId,
          if (reason != null && reason.isNotEmpty) 'rejectionReason': reason,
        });
      }
      await batch.commit();
    }
    return updated;
  }

  /// Promotes a member to administrator.
  Future<Organization> promoteToAdmin(
    Organization org,
    String memberId,
  ) async {
    final updated = org.copyWith(
      adminIds: org.adminIds.contains(memberId)
          ? org.adminIds
          : [...org.adminIds, memberId],
      memberIds: org.memberIds.contains(memberId)
          ? org.memberIds
          : [...org.memberIds, memberId],
    );
    final firestore = _firestore;
    if (firestore != null) {
      await firestore.collection('organizations').doc(org.id).set(
            updated.toJson(),
            SetOptions(merge: true),
          );
    }
    return updated;
  }

  /// Enforces the Successor Rule before allowing a user to leave an organization:
  /// - Sole admin cannot leave while other members remain.
  /// - Last member leaving marks the organization as `isPendingDelete = true`.
  Future<OrganizationLeaveResult> leaveOrganization({
    required Organization org,
    required String userId,
  }) async {
    final isAdmin = org.adminIds.contains(userId);
    final otherAdmins = org.adminIds.where((id) => id != userId).toList();
    final remainingMembers = org.memberIds.where((id) => id != userId).toList();

    if (isAdmin && otherAdmins.isEmpty && remainingMembers.isNotEmpty) {
      return const OrganizationLeaveResult(
        success: false,
        requiresAdminTransfer: true,
        message:
            'You are the sole administrator of this organization. Promote another member to Admin before leaving.',
      );
    }

    final updated = org.copyWith(
      memberIds: remainingMembers,
      adminIds: otherAdmins,
      isPendingDelete: remainingMembers.isEmpty && otherAdmins.isEmpty,
    );

    final firestore = _firestore;
    if (firestore != null) {
      await firestore.collection('organizations').doc(org.id).set(
            updated.toJson(),
            SetOptions(merge: true),
          );
    }

    return OrganizationLeaveResult(
      success: true,
      updatedOrganization: updated,
      message: updated.isPendingDelete
          ? 'Left "${org.name}". Organization scheduled for cleanup.'
          : 'Left "${org.name}".',
    );
  }

  /// Submits a membership approval request in `organizations/{orgId}/joinRequests/{requestId}`.
  /// Prevents duplicate active (`pending`) requests for the same organization,
  /// and enforces [organization.allowReapplyAfterRejection] if previously rejected.
  Future<({OrganizationJoinRequest? request, OrganizationJoinResult result})>
      submitJoinRequest({
    required Organization organization,
    required String userId,
    String applicantName = '',
    String applicantEmail = '',
    String? applicantPhotoUrl,
  }) async {
    if (organization.memberIds.contains(userId) ||
        organization.adminIds.contains(userId) ||
        organization.createdBy == userId) {
      return (
        request: null,
        result: OrganizationJoinResult(
          outcome: OrganizationJoinOutcome.alreadyMember,
          organization: organization,
          message: 'You are already a member of ${organization.name}.',
        ),
      );
    }

    final firestore = _firestore;
    if (firestore != null) {
      final reqCol = firestore
          .collection('organizations')
          .doc(organization.id)
          .collection('joinRequests');
      final existingSnap =
          await reqCol.where('userId', isEqualTo: userId).get();
      final existingReqs = existingSnap.docs
          .map((d) => OrganizationJoinRequest.fromJson({
                ...d.data(),
                if ((d.data()['id'] as String?)?.isNotEmpty != true) 'id': d.id,
              }))
          .toList();

      final pending = existingReqs.where((r) => r.isPending).firstOrNull;
      if (pending != null) {
        _localJoinRequests[pending.id] = pending;
        return (
          request: pending,
          result: OrganizationJoinResult(
            outcome: OrganizationJoinOutcome.alreadyPending,
            organization: organization,
            message: 'Join request already pending admin approval.',
          ),
        );
      }

      final wasRejected = existingReqs.any((r) => r.isRejected);
      if (wasRejected && !organization.allowReapplyAfterRejection) {
        return (
          request: null,
          result: OrganizationJoinResult(
            outcome: OrganizationJoinOutcome.alreadyPending,
            organization: organization,
            message:
                'Your previous request was declined. ${organization.name} does not allow re-requests.',
          ),
        );
      }
    } else {
      final localPending = _localJoinRequests.values
          .where((r) =>
              r.organizationId == organization.id &&
              r.userId == userId &&
              r.isPending)
          .firstOrNull;
      if (localPending != null ||
          organization.pendingMemberIds.contains(userId)) {
        return (
          request: localPending,
          result: OrganizationJoinResult(
            outcome: OrganizationJoinOutcome.alreadyPending,
            organization: organization,
            message: 'Join request already pending admin approval.',
          ),
        );
      }
      final localRejected = _localJoinRequests.values.any((r) =>
          r.organizationId == organization.id &&
          r.userId == userId &&
          r.isRejected);
      if (localRejected && !organization.allowReapplyAfterRejection) {
        return (
          request: null,
          result: OrganizationJoinResult(
            outcome: OrganizationJoinOutcome.alreadyPending,
            organization: organization,
            message:
                'Your previous request was declined. ${organization.name} does not allow re-requests.',
          ),
        );
      }
    }

    final info = await _resolveApplicantInfo(
      firestore: firestore,
      userId: userId,
      applicantName: applicantName,
      applicantEmail: applicantEmail,
      applicantPhotoUrl: applicantPhotoUrl,
    );

    final now = DateTime.now();
    final reqId = 'req_${userId}_${now.millisecondsSinceEpoch}';
    final request = OrganizationJoinRequest(
      id: reqId,
      organizationId: organization.id,
      organizationName: organization.name,
      organizationCode: organization.effectiveJoinCode,
      organizationType: organization.type,
      userId: userId,
      applicantName: info.name,
      applicantEmail: info.email,
      applicantPhotoUrl: info.photoUrl,
      status: JoinRequestStatus.pending,
      createdAt: now,
      updatedAt: now,
    );
    _localJoinRequests[reqId] = request;

    final updatedOrg = organization.copyWith(
      pendingMemberIds: organization.pendingMemberIds.contains(userId)
          ? organization.pendingMemberIds
          : [...organization.pendingMemberIds, userId],
    );

    if (firestore != null) {
      final orgRef = firestore.collection('organizations').doc(organization.id);
      final batch = firestore.batch();
      batch.set(orgRef.collection('joinRequests').doc(reqId), request.toJson());
      batch.update(orgRef, {
        'pendingMemberIds': FieldValue.arrayUnion([userId]),
        'updatedAt': now.toIso8601String(),
      });
      await batch.commit();
    }

    await _notificationService.notifyJoinRequestCreated(
      organization: updatedOrg,
      request: request,
    );

    return (
      request: request,
      result: OrganizationJoinResult(
        outcome: OrganizationJoinOutcome.pendingApproval,
        organization: updatedOrg,
        message: 'Join request submitted to ${organization.name}.',
      ),
    );
  }

  /// Cancels a pending join request by the applicant.
  Future<OrganizationJoinRequest> cancelJoinRequest(
    OrganizationJoinRequest request, {
    Organization? organization,
  }) async {
    final now = DateTime.now();
    final cancelled = request.copyWith(
      status: JoinRequestStatus.cancelled,
      updatedAt: now,
    );
    _localJoinRequests[cancelled.id] = cancelled;

    final firestore = _firestore;
    if (firestore != null) {
      final orgRef =
          firestore.collection('organizations').doc(request.organizationId);
      final batch = firestore.batch();
      batch.update(orgRef.collection('joinRequests').doc(request.id), {
        'status': JoinRequestStatus.cancelled.name,
        'updatedAt': now.toIso8601String(),
      });
      batch.update(orgRef, {
        'pendingMemberIds': FieldValue.arrayRemove([request.userId]),
        'updatedAt': now.toIso8601String(),
      });
      await batch.commit();
    }
    return cancelled;
  }

  /// Atomically approves a [OrganizationJoinRequest], activates membership in
  void _assertCanReviewRequest({
    required Organization organization,
    required OrganizationJoinRequest request,
    required String reviewerUserId,
  }) {
    if (reviewerUserId.trim().isEmpty) {
      throw StateError('Reviewer user ID is required.');
    }
    if (reviewerUserId == request.userId) {
      throw StateError('Applicants cannot approve or reject their own join request.');
    }
    final isOwnerOrAdmin = organization.createdBy == reviewerUserId ||
        organization.adminIds.contains(reviewerUserId);
    if (!isOwnerOrAdmin) {
      throw StateError(
        'Only the organization owner or an authorized administrator can review join requests.',
      );
    }
    if (request.status != JoinRequestStatus.pending) {
      throw StateError('This join request is already ${request.status.name}.');
    }
  }

  /// Atomically approves an [OrganizationJoinRequest], creates the active membership
  /// at `organizations/{orgId}/members/{userId}` with default `member` role (never
  /// granting tournament roles), and notifies the applicant.
  Future<({Organization organization, OrganizationJoinRequest request})>
      approveJoinRequest({
    required Organization organization,
    required OrganizationJoinRequest request,
    required String reviewerUserId,
  }) async {
    _assertCanReviewRequest(
      organization: organization,
      request: request,
      reviewerUserId: reviewerUserId,
    );

    final now = DateTime.now();
    final approvedReq = request.copyWith(
      status: JoinRequestStatus.approved,
      reviewedBy: reviewerUserId,
      reviewedAt: now,
      updatedAt: now,
    );

    final firestore = _firestore;
    if (firestore != null) {
      final orgRef = firestore.collection('organizations').doc(organization.id);
      final reqRef = orgRef.collection('joinRequests').doc(request.id);
      final memRef = orgRef.collection('members').doc(request.userId);
      await firestore.runTransaction((tx) async {
        final reqSnap = await tx.get(reqRef);
        if (reqSnap.exists && reqSnap.data() != null) {
          final currentStatus = reqSnap.data()!['status']?.toString();
          if (currentStatus != null && currentStatus != JoinRequestStatus.pending.name) {
            throw StateError('This join request was already $currentStatus.');
          }
        }
        tx.update(reqRef, {
          'status': JoinRequestStatus.approved.name,
          'reviewedBy': reviewerUserId,
          'reviewedAt': now.toIso8601String(),
          'updatedAt': now.toIso8601String(),
        });
        // Always assign base organization 'member' role; never auto-grant tournament roles
        tx.set(
          memRef,
          {
            'id': 'orgmem_${organization.id}_${request.userId}',
            'organizationId': organization.id,
            'userId': request.userId,
            if (request.applicantName.trim().isNotEmpty)
              'displayName': request.applicantName.trim(),
            if (request.applicantEmail.trim().isNotEmpty)
              'email': request.applicantEmail.trim(),
            'role': 'member',
            'roleIds': const ['MEMBER'],
            'status': 'active',
            'membershipStatus': 'active',
            'invitedBy': reviewerUserId,
            'joinedAt': now.toIso8601String(),
          },
          SetOptions(merge: true),
        );
        tx.update(orgRef, {
          'memberIds': FieldValue.arrayUnion([request.userId]),
          'pendingMemberIds': FieldValue.arrayRemove([request.userId]),
          'updatedAt': now.toIso8601String(),
        });
      });
    }

    _localJoinRequests[approvedReq.id] = approvedReq;
    final updatedOrg = organization.copyWith(
      pendingMemberIds: organization.pendingMemberIds
          .where((id) => id != request.userId)
          .toList(),
      memberIds: organization.memberIds.contains(request.userId)
          ? organization.memberIds
          : [...organization.memberIds, request.userId],
    );

    await _notificationService.notifyJoinRequestApproved(
      organization: updatedOrg,
      request: approvedReq,
    );

    return (organization: updatedOrg, request: approvedReq);
  }

  /// Atomically rejects an [OrganizationJoinRequest], removes the user from
  /// `organizations/{orgId}.pendingMemberIds`, and notifies the applicant.
  Future<({Organization organization, OrganizationJoinRequest request})>
      rejectJoinRequest({
    required Organization organization,
    required OrganizationJoinRequest request,
    required String reviewerUserId,
    String? reason,
  }) async {
    _assertCanReviewRequest(
      organization: organization,
      request: request,
      reviewerUserId: reviewerUserId,
    );

    final now = DateTime.now();
    final rejectedReq = request.copyWith(
      status: JoinRequestStatus.rejected,
      reviewedBy: reviewerUserId,
      reviewedAt: now,
      updatedAt: now,
      rejectionReason: reason,
    );

    final firestore = _firestore;
    if (firestore != null) {
      final orgRef = firestore.collection('organizations').doc(organization.id);
      final reqRef = orgRef.collection('joinRequests').doc(request.id);
      await firestore.runTransaction((tx) async {
        final reqSnap = await tx.get(reqRef);
        if (reqSnap.exists && reqSnap.data() != null) {
          final currentStatus = reqSnap.data()!['status']?.toString();
          if (currentStatus != null && currentStatus != JoinRequestStatus.pending.name) {
            throw StateError('This join request was already $currentStatus.');
          }
        }
        tx.update(reqRef, {
          'status': JoinRequestStatus.rejected.name,
          'reviewedBy': reviewerUserId,
          'reviewedAt': now.toIso8601String(),
          'updatedAt': now.toIso8601String(),
          if (reason != null && reason.isNotEmpty) 'rejectionReason': reason,
        });
        tx.update(orgRef, {
          'pendingMemberIds': FieldValue.arrayRemove([request.userId]),
          'updatedAt': now.toIso8601String(),
        });
      });
    }

    _localJoinRequests[rejectedReq.id] = rejectedReq;
    final updatedOrg = organization.copyWith(
      pendingMemberIds: organization.pendingMemberIds
          .where((id) => id != request.userId)
          .toList(),
    );

    await _notificationService.notifyJoinRequestRejected(
      organization: updatedOrg,
      request: rejectedReq,
      reason: reason,
    );

    return (organization: updatedOrg, request: rejectedReq);
  }

  /// Streams all join requests for an organization (for admins/owners).
  Stream<List<OrganizationJoinRequest>> streamOrgJoinRequests(String orgId) {
    final firestore = _firestore;
    if (firestore == null || orgId.isEmpty) {
      return Stream.value(_localJoinRequests.values
          .where((r) => r.organizationId == orgId)
          .toList());
    }
    return firestore
        .collection('organizations')
        .doc(orgId)
        .collection('joinRequests')
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => OrganizationJoinRequest.fromJson({
                ...d.data(),
                if ((d.data()['id'] as String?)?.isNotEmpty != true) 'id': d.id,
              }))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  /// Fetches all join requests for an organization.
  Future<List<OrganizationJoinRequest>> fetchOrgJoinRequests(
      String orgId) async {
    final firestore = _firestore;
    if (firestore == null || orgId.isEmpty) {
      return _localJoinRequests.values
          .where((r) => r.organizationId == orgId)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    final snap = await firestore
        .collection('organizations')
        .doc(orgId)
        .collection('joinRequests')
        .get();
    return snap.docs
        .map((d) => OrganizationJoinRequest.fromJson({
              ...d.data(),
              if ((d.data()['id'] as String?)?.isNotEmpty != true) 'id': d.id,
            }))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// Streams all join requests submitted by [userId] across organizations.
  Stream<List<OrganizationJoinRequest>> streamUserJoinRequests(String userId) {
    final firestore = _firestore;
    if (firestore == null || userId.isEmpty) {
      return Stream.value(_localJoinRequests.values
          .where((r) => r.userId == userId)
          .toList());
    }
    return firestore
        .collectionGroup('joinRequests')
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => OrganizationJoinRequest.fromJson({
                ...d.data(),
                if ((d.data()['id'] as String?)?.isNotEmpty != true) 'id': d.id,
              }))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    });
  }

  /// Fetches all join requests submitted by [userId] across organizations.
  Future<List<OrganizationJoinRequest>> fetchUserJoinRequests(
      String userId) async {
    final firestore = _firestore;
    if (firestore == null || userId.isEmpty) {
      return _localJoinRequests.values
          .where((r) => r.userId == userId)
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }
    final snap = await firestore
        .collectionGroup('joinRequests')
        .where('userId', isEqualTo: userId)
        .get();
    return snap.docs
        .map((d) => OrganizationJoinRequest.fromJson({
              ...d.data(),
              if ((d.data()['id'] as String?)?.isNotEmpty != true) 'id': d.id,
            }))
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }
}
