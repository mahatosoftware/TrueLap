import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/active_context_manager.dart';
import 'package:truelap/core/services/firebase_auth_service.dart';
import 'package:truelap/core/services/hierarchical_rbac_service.dart';
import 'package:truelap/core/services/organization_group_service.dart';
import 'package:truelap/features/organization/join_organization_screen.dart';
import 'package:truelap/features/organization/members_and_access_screen.dart';
import 'package:truelap/core/auth/membership_repository.dart';

void main() {
  group('Models: Organization, OrganizationJoinRequest, TrueLapUserProfile', () {
    test('Organization serializes description and allowReapplyAfterRejection with safe defaults', () {
      final org = Organization(
        id: 'org_1',
        name: 'Metro Track Club',
        type: 'Sports Club',
        address: 'Downtown Stadium',
        description: 'Premier athletics club for regional meets.',
        createdAt: DateTime(2026, 1, 1),
        joinCode: 'METRO26',
        allowReapplyAfterRejection: false,
      );

      final roundTrip = Organization.fromJson(org.toJson());
      expect(roundTrip.description, 'Premier athletics club for regional meets.');
      expect(roundTrip.allowReapplyAfterRejection, isFalse);
      expect(roundTrip.effectiveJoinCode, 'METRO26');

      final legacy = Organization.fromJson({
        'id': 'org_legacy',
        'name': 'Legacy Club',
        'type': 'School',
        'address': '',
        'createdAt': '2026-01-01T00:00:00.000',
      });
      expect(legacy.description, '');
      expect(legacy.allowReapplyAfterRejection, isTrue);
    });

    test('OrganizationJoinRequest round-trips all lifecycle states', () {
      for (final status in JoinRequestStatus.values) {
        final req = OrganizationJoinRequest(
          id: 'req_1',
          organizationId: 'org_1',
          organizationName: 'Metro Track Club',
          organizationCode: 'METRO26',
          organizationType: 'Sports Club',
          userId: 'u_1',
          applicantName: 'Jane Doe',
          applicantEmail: 'jane@example.com',
          status: status,
          createdAt: DateTime(2026, 5, 1),
          updatedAt: DateTime(2026, 5, 2),
          reviewedBy: status == JoinRequestStatus.pending ? null : 'admin_1',
        );
        final decoded = OrganizationJoinRequest.fromJson(req.toJson());
        expect(decoded.status, status);
        expect(decoded.applicantName, 'Jane Doe');
        expect(decoded.organizationCode, 'METRO26');
      }
    });

    test('TrueLapUserProfile persists lastActiveOrganizationId and lastActiveTournamentId', () {
      final profile = TrueLapUserProfile(
        uid: 'u_1',
        email: 'u1@truelap.app',
        displayName: 'Starter One',
        role: UserRole.starter,
        lastActiveOrganizationId: 'org_1',
        lastActiveTournamentId: 'trn_9',
        organizationIds: const ['org_1', 'org_2'],
        lastContextUpdatedAt: DateTime(2026, 6, 1, 10, 30),
      );
      final decoded = TrueLapUserProfile.fromJson(profile.toJson());
      expect(decoded.lastActiveOrganizationId, 'org_1');
      expect(decoded.lastActiveTournamentId, 'trn_9');
      expect(decoded.organizationIds, ['org_1', 'org_2']);
      expect(decoded.lastContextUpdatedAt, DateTime(2026, 6, 1, 10, 30));
    });
  });

  group('OrganizationGroupService Join Request Lifecycle', () {
    late OrganizationGroupService service;
    late Organization org;

    setUp(() {
      service = OrganizationGroupService();
      org = Organization(
        id: 'org_metro',
        name: 'Metro Athletics',
        type: 'Sports Club',
        address: 'City Arena',
        createdAt: DateTime(2026, 1, 1),
        joinCode: 'MET2026',
        adminIds: const ['admin_1'],
        createdBy: 'admin_1',
      );
    });

    test('submitJoinRequest creates pending request, prevents duplicates, and supports approve/reject/cancel', () async {
      // 1. Submit request
      final first = await service.submitJoinRequest(
        organization: org,
        userId: 'u_applicant',
        applicantName: 'Alex Runner',
        applicantEmail: 'alex@example.com',
      );
      expect(first.request, isNotNull);
      expect(first.request!.isPending, isTrue);
      expect(first.result.outcome, OrganizationJoinOutcome.pendingApproval);
      expect(first.result.organization!.pendingMemberIds, contains('u_applicant'));

      // 2. Duplicate active request is prevented
      final dup = await service.submitJoinRequest(
        organization: first.result.organization!,
        userId: 'u_applicant',
        applicantName: 'Alex Runner',
      );
      expect(dup.result.outcome, OrganizationJoinOutcome.alreadyPending);

      // 3. Cancel request
      final cancelled = await service.cancelJoinRequest(first.request!);
      expect(cancelled.isCancelled, isTrue);

      // 4. Re-submit after cancel succeeds
      final resubmitted = await service.submitJoinRequest(
        organization: org,
        userId: 'u_applicant',
        applicantName: 'Alex Runner',
      );
      expect(resubmitted.request, isNotNull);
      expect(resubmitted.request!.isPending, isTrue);

      // 5. Approve atomically
      final approved = await service.approveJoinRequest(
        organization: resubmitted.result.organization!,
        request: resubmitted.request!,
        reviewerUserId: 'admin_1',
      );
      expect(approved.request.isApproved, isTrue);
      expect(approved.request.reviewedBy, 'admin_1');
      expect(approved.organization.memberIds, contains('u_applicant'));
      expect(approved.organization.pendingMemberIds, isNot(contains('u_applicant')));
    });

    test('rejectJoinRequest enforces allowReapplyAfterRejection policy', () async {
      final strictOrg = org.copyWith(allowReapplyAfterRejection: false);
      final reqRes = await service.submitJoinRequest(
        organization: strictOrg,
        userId: 'u_2',
        applicantName: 'Sam',
      );
      final rejected = await service.rejectJoinRequest(
        organization: reqRes.result.organization!,
        request: reqRes.request!,
        reviewerUserId: 'admin_1',
        reason: 'Not affiliated',
      );
      expect(rejected.request.isRejected, isTrue);
      expect(rejected.request.rejectionReason, 'Not affiliated');

      // Blocked when allowReapplyAfterRejection is false
      final retryBlocked = await service.submitJoinRequest(
        organization: rejected.organization,
        userId: 'u_2',
      );
      expect(retryBlocked.request, isNull);
      expect(retryBlocked.result.message, contains('does not allow re-requests'));

      // Allowed when allowReapplyAfterRejection is true
      final retryAllowed = await service.submitJoinRequest(
        organization: rejected.organization.copyWith(allowReapplyAfterRejection: true),
        userId: 'u_2',
      );
      expect(retryAllowed.request, isNotNull);
      expect(retryAllowed.request!.isPending, isTrue);
    });
  });

  group('ActiveContextManager Cases A, B, C & Revoked Membership', () {
    late Directory tempDir;
    late HierarchicalRbacService rbac;
    late ActiveContextManager manager;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('truelap_smart_nav_');
      rbac = HierarchicalRbacService();
      manager = ActiveContextManager(
        rbacService: rbac,
        storageDirectoryOverride: tempDir,
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('Cases A, B, C and revoked membership resolution', () {
      // Case C: Never joined any organization
      final caseC = manager.resolveSmartEntry(
        userId: 'u_new',
        organizations: const [],
        tournaments: const [],
      );
      expect(caseC.destination, EntryDestination.organizationOnboarding);

      // Case B: Joined org, no active tournaments
      final org = Organization(
        id: 'org_1',
        name: 'Summit Club',
        type: 'Sports Academy',
        address: 'North',
        createdAt: DateTime(2026, 1, 1),
        memberIds: const ['u_1'],
        createdBy: 'u_1',
      );
      rbac.registerOrganizationOwner(
        organizationId: 'org_1',
        userId: 'u_1',
        displayName: 'Owner',
        email: 'owner@summit.org',
      );

      final caseB = manager.resolveSmartEntry(
        userId: 'u_1',
        organizations: [org],
        tournaments: const [],
      );
      expect(caseB.destination, EntryDestination.organizationDashboard);
      expect(caseB.organization?.id, 'org_1');

      // Case A: Org + Tournament -> restores tournamentDashboard
      final trn = Tournament(
        id: 'trn_1',
        orgId: 'org_1',
        ownerId: 'u_1',
        name: 'Winter Open',
        venue: 'Track',
        startDate: DateTime(2026, 2, 1),
        endDate: DateTime(2026, 2, 2),
        sessionPin: '654321',
      );
      manager.setActiveTournament(trn, userId: 'u_1');
      final caseA = manager.resolveSmartEntry(
        userId: 'u_1',
        organizations: [org],
        tournaments: [trn],
      );
      expect(caseA.destination, EntryDestination.tournamentDashboard);
      expect(caseA.tournament?.id, 'trn_1');

      // Revoked org membership -> clears context and redirects to onboarding
      final revoked = manager.resolveSmartEntry(
        userId: 'u_revoked',
        organizations: [org],
        tournaments: [trn],
        verifyOrgMembershipWithRbac: true,
      );
      expect(revoked.destination, EntryDestination.organizationOnboarding);
      expect(manager.hasActiveOrganization, isFalse);
      expect(manager.hasActiveTournament, isFalse);
    });
  });

  group('JoinOrganizationScreen & MembersAndAccessScreen Widget Tests', () {
    testWidgets('JoinOrganizationScreen displays org cards, filters by name/code, submits request & shows approved banner', (tester) async {
      tester.view.physicalSize = const Size(900, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final org1 = Organization(
        id: 'org_alpha',
        name: 'Alpha Athletics',
        type: 'Sports Club',
        address: 'East Track',
        description: 'Regional track and field club',
        createdAt: DateTime(2026, 1, 1),
        joinCode: 'ALPHA01',
      );
      final org2 = Organization(
        id: 'org_beta',
        name: 'Beta High School',
        type: 'School',
        address: 'West Campus',
        createdAt: DateTime(2026, 1, 1),
        joinCode: 'BETA002',
      );
      final approvedReq = OrganizationJoinRequest(
        id: 'req_approved',
        organizationId: 'org_beta',
        organizationName: 'Beta High School',
        organizationType: 'School',
        userId: 'u_test',
        status: JoinRequestStatus.approved,
        createdAt: DateTime(2026, 5, 1),
        updatedAt: DateTime(2026, 5, 1),
      );

      Organization? openedOrg;

      await tester.pumpWidget(
        MaterialApp(
          home: JoinOrganizationScreen(
            currentUserId: 'u_test',
            currentUserName: 'Test User',
            currentUserEmail: 'test@truelap.app',
            knownOrganizations: [org1, org2],
            userJoinRequests: [approvedReq],
            onOpenOrganization: (org) async {
              openedOrg = org;
            },
            onCreateOrganization: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Approved banner is visible
      expect(find.text('Organization Approved'), findsOneWidget);
      expect(find.byKey(const Key('btn_open_approved_org_org_beta')), findsOneWidget);

      // Org cards show name, type, code, description
      expect(find.text('Alpha Athletics'), findsOneWidget);
      expect(find.text('Regional track and field club'), findsOneWidget);
      expect(find.textContaining('ALPHA01'), findsOneWidget);

      // Search filters results
      await tester.enterText(find.byKey(const Key('field_search_organizations')), 'ALPHA01');
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('org_card_org_alpha')), findsOneWidget);
      expect(find.byKey(const Key('org_card_org_beta')), findsNothing);

      // Tap Request to Join on Alpha Athletics
      await tester.tap(find.byKey(const Key('btn_request_join_org_org_alpha')));
      await tester.pumpAndSettle();
      expect(find.text('Request Pending'), findsWidgets);

      // Tap Open Organization on approved banner
      await tester.tap(find.byKey(const Key('btn_open_approved_org_org_beta')));
      await tester.pumpAndSettle();
      expect(openedOrg?.id, 'org_beta');
    });

    testWidgets('MembersAndAccessScreen displays pending requests and approves them', (tester) async {
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final groupService = OrganizationGroupService();
      final org = Organization(
        id: 'org_admin_test',
        name: 'Apex Track',
        type: 'Sports Club',
        address: 'Arena',
        createdAt: DateTime(2026, 1, 1),
        adminIds: const ['owner_1'],
        createdBy: 'owner_1',
      );
      final reqRes = await groupService.submitJoinRequest(
        organization: org,
        userId: 'u_pending_1',
        applicantName: 'Jordan Sprinter',
        applicantEmail: 'jordan@track.org',
      );

      Organization? updatedOrg;
      await tester.pumpWidget(
        MaterialApp(
          home: MembersAndAccessScreen(
            organizationId: org.id,
            organizationName: org.name,
            currentUserId: 'owner_1',
            membershipRepository: MembershipRepository(),
            organization: reqRes.result.organization,
            groupService: groupService,
            onOrganizationUpdated: (o) => updatedOrg = o,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jordan Sprinter'), findsOneWidget);
      expect(find.text('jordan@track.org'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_approve_pending_u_pending_1')));
      await tester.pumpAndSettle();

      expect(updatedOrg?.memberIds, contains('u_pending_1'));
      expect(updatedOrg?.pendingMemberIds, isNot(contains('u_pending_1')));
    });
  });
}
