import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firestore_service.dart';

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

  OrganizationGroupService({FirebaseFirestore? firestore})
      : _injectedFirestore = firestore;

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
      createdAt: DateTime.now(),
      joinCode: code,
      memberIds: creatorUserId.isNotEmpty ? [creatorUserId] : const [],
      adminIds: creatorUserId.isNotEmpty ? [creatorUserId] : const [],
      createdBy: creatorUserId,
    );
  }

  /// Looks up an organization by ID, permanent joinCode, or one-time code,
  /// and executes the dual-tier join logic atomically.
  Future<OrganizationJoinResult> joinOrganization({
    required String rawPayloadOrCode,
    required String userId,
    required List<Organization> localOrganizations,
    bool requireAdminApprovalForGeneralCode = false,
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
      final result = await _joinInFirestore(
        firestore: firestore,
        orgIdQuery: orgIdQuery,
        codeQuery: codeQuery,
        userId: userId,
        requireAdminApprovalForGeneralCode: requireAdminApprovalForGeneralCode,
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
  }) async {
    final col = firestore.collection('organizations');
    DocumentReference<Map<String, dynamic>>? docRef;

    if (orgIdQuery != null) {
      final candidate = col.doc(orgIdQuery);
      final snap = await candidate.get();
      if (snap.exists) docRef = candidate;
    }
    if (docRef == null && codeQuery != null) {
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
    }

    if (docRef == null) {
      return const OrganizationJoinResult(
        outcome: OrganizationJoinOutcome.notFound,
        message: 'Organization not found.',
      );
    }

    final targetDocRef = docRef;
    return firestore.runTransaction((tx) async {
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
          (result.outcome == OrganizationJoinOutcome.joinedImmediately ||
              result.outcome == OrganizationJoinOutcome.pendingApproval)) {
        tx.set(targetDocRef, result.organization!.toJson(), SetOptions(merge: true));
      }
      return result;
    });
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
    String memberId,
  ) async {
    final updated = org.copyWith(
      pendingMemberIds:
          org.pendingMemberIds.where((id) => id != memberId).toList(),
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

  /// Rejects a pending member atomically.
  Future<Organization> rejectPendingMember(
    Organization org,
    String memberId,
  ) async {
    final updated = org.copyWith(
      pendingMemberIds:
          org.pendingMemberIds.where((id) => id != memberId).toList(),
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
}
