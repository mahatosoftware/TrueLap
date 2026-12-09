import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/auth/hierarchical_rbac_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/hierarchical_rbac_service.dart';
import 'package:truelap/features/race_control/my_responsibilities_screen.dart';
import 'package:truelap/features/race_control/race_officials_screen.dart';

void main() {
  group('TrueLap Hierarchical RBAC (Org -> Tournament -> Race)', () {
    late HierarchicalRbacService rbac;

    setUp(() {
      rbac = HierarchicalRbacService();
    });

    test('Scenarios 1-6: Org Owner invites Member, creates Tournament, adds Org Members', () {
      // 1. User creates org -> becomes Owner
      final owner = rbac.registerOrganizationOwner(
        organizationId: 'org_1',
        userId: 'u_owner',
        displayName: 'Alice Owner',
        email: 'alice@org.com',
      );
      expect(owner.role, OrgRole.owner);

      // 2. Owner invites Bob
      final inv = rbac.inviteToOrganization(
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        email: 'bob@org.com',
        role: OrgRole.member,
        targetUserId: 'u_bob',
      );
      expect(inv.status, OrgInvitationStatus.pending);

      // 3. Bob accepts invitation -> joins as Member (no automatic race ops)
      final bob = rbac.acceptOrganizationInvitation(
        invitationIdOrCode: inv.invitationCode,
        userId: 'u_bob',
        displayName: 'Bob Official',
        email: 'bob@org.com',
      );
      expect(bob.role, OrgRole.member);

      // 4-5. Owner creates tournament -> becomes Tournament Owner
      final tOwner = rbac.registerTournamentOwner(
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        creatorUserId: 'u_owner',
        displayName: 'Alice Owner',
        email: 'alice@org.com',
      );
      expect(tOwner.role, TournamentScopeRole.owner);

      // Org Owner does NOT automatically get Starter permission on race_100m
      expect(
        rbac.evaluatePermission(
          userId: 'u_owner',
          organizationId: 'org_1',
          tournamentId: 'trn_1',
          raceId: 'race_100m',
          permission: HierarchicalPermissions.raceStart,
        ),
        isFalse,
      );

      // 6. Tournament Owner bulk-adds Bob as Tournament Manager
      final added = rbac.addTournamentMembersBulk(
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        orgMembersToAdd: [bob],
        role: TournamentScopeRole.manager,
      );
      expect(added.length, 1);
      expect(added.first.role, TournamentScopeRole.manager);
    });

    test('Scenarios 7-15: Race-level isolation, multi-race roles, & Viewer/Manager boundaries', () {
      rbac.registerOrganizationOwner(
        organizationId: 'org_1',
        userId: 'u_owner',
        displayName: 'Alice',
        email: 'alice@org.com',
      );
      final invBob = rbac.inviteToOrganization(
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        email: 'bob@org.com',
        role: OrgRole.member,
      );
      final bob = rbac.acceptOrganizationInvitation(
        invitationIdOrCode: invBob.invitationCode,
        userId: 'u_bob',
        displayName: 'Bob',
        email: 'bob@org.com',
      );
      final invViewer = rbac.inviteToOrganization(
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        email: 'viewer@org.com',
        role: OrgRole.viewer,
      );
      rbac.acceptOrganizationInvitation(
        invitationIdOrCode: invViewer.invitationCode,
        userId: 'u_viewer',
        displayName: 'Vik Viewer',
        email: 'viewer@org.com',
      );

      rbac.registerTournamentOwner(
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        creatorUserId: 'u_owner',
        displayName: 'Alice',
        email: 'alice@org.com',
      );
      rbac.addTournamentMembersBulk(
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        orgMembersToAdd: [bob],
        role: TournamentScopeRole.manager,
      );

      // Bob is Starter in 100m and Finish Line Recorder in 200m
      rbac.assignRaceOfficial(
        raceId: 'race_100m',
        raceName: '100m Final',
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        targetUserId: 'u_bob',
        targetDisplayName: 'Bob',
        role: RaceRole.starter,
      );
      rbac.assignRaceOfficial(
        raceId: 'race_200m',
        raceName: '200m Final',
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        targetUserId: 'u_bob',
        targetDisplayName: 'Bob',
        role: RaceRole.finishLineRecorder,
      );

      // Scenario 9 & 11-12: Bob can start 100m, CANNOT capture 100m finish; can capture 200m finish, CANNOT start 200m
      expect(
        rbac.evaluatePermission(
          userId: 'u_bob',
          organizationId: 'org_1',
          tournamentId: 'trn_1',
          raceId: 'race_100m',
          permission: HierarchicalPermissions.raceStart,
        ),
        isTrue,
      );
      expect(
        rbac.evaluatePermission(
          userId: 'u_bob',
          organizationId: 'org_1',
          tournamentId: 'trn_1',
          raceId: 'race_100m',
          permission: HierarchicalPermissions.raceCaptureFinish,
        ),
        isFalse,
      );
      expect(
        rbac.evaluatePermission(
          userId: 'u_bob',
          organizationId: 'org_1',
          tournamentId: 'trn_1',
          raceId: 'race_200m',
          permission: HierarchicalPermissions.raceCaptureFinish,
        ),
        isTrue,
      );
      expect(
        rbac.evaluatePermission(
          userId: 'u_bob',
          organizationId: 'org_1',
          tournamentId: 'trn_1',
          raceId: 'race_200m',
          permission: HierarchicalPermissions.raceStart,
        ),
        isFalse,
      );

      // Scenario 14: Viewer cannot start or capture finish
      expect(
        rbac.evaluatePermission(
          userId: 'u_viewer',
          organizationId: 'org_1',
          tournamentId: 'trn_1',
          raceId: 'race_100m',
          permission: HierarchicalPermissions.raceStart,
        ),
        isFalse,
      );

      // Scenario 15: Tournament Manager CANNOT transfer organization ownership
      expect(
        rbac.evaluatePermission(
          userId: 'u_bob',
          organizationId: 'org_1',
          permission: HierarchicalPermissions.orgTransferOwnership,
        ),
        isFalse,
      );

      // Approved results cannot be modified by Finish Line Recorder
      expect(
        rbac.evaluatePermission(
          userId: 'u_bob',
          organizationId: 'org_1',
          tournamentId: 'trn_1',
          raceId: 'race_200m',
          permission: HierarchicalPermissions.raceCaptureFinish,
          raceState: RaceLifecycleState.approved,
        ),
        isFalse,
      );
    });

    test('Scenarios 16-18: Conflict detection, safe member removal, & readiness validation', () {
      rbac.registerOrganizationOwner(
        organizationId: 'org_1',
        userId: 'u_owner',
        displayName: 'Alice',
        email: 'alice@org.com',
      );
      final invBob = rbac.inviteToOrganization(
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        email: 'bob@org.com',
        role: OrgRole.member,
      );
      rbac.acceptOrganizationInvitation(
        invitationIdOrCode: invBob.invitationCode,
        userId: 'u_bob',
        displayName: 'Bob',
        email: 'bob@org.com',
      );
      rbac.registerTournamentOwner(
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        creatorUserId: 'u_owner',
        displayName: 'Alice',
        email: 'alice@org.com',
      );

      final t0 = DateTime(2026, 6, 1, 10, 0);
      rbac.assignRaceOfficial(
        raceId: 'race_100m',
        raceName: '100m Final',
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        targetUserId: 'u_bob',
        targetDisplayName: 'Bob',
        role: RaceRole.starter,
        scheduledStart: t0,
      );

      // Scenario 16: Overlapping race within 5 mins triggers conflict warning
      final conflictRes = rbac.assignRaceOfficial(
        raceId: 'race_200m',
        raceName: '200m Final',
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        targetUserId: 'u_bob',
        targetDisplayName: 'Bob',
        role: RaceRole.starter,
        scheduledStart: t0.add(const Duration(minutes: 5)),
      );
      expect(conflictRes.conflicts, isNotEmpty);

      // Readiness check on 100m detects missing Finish Line Recorder & Judge
      final readiness = rbac.evaluateRaceReadiness(raceId: 'race_100m');
      expect(readiness.state, RaceReadinessState.missingOfficials);
      expect(readiness.missingRequiredRoles, contains(RaceRole.finishLineRecorder));
      expect(readiness.missingRequiredRoles, contains(RaceRole.raceJudge));

      // Scenario 17: Removing Bob without force warns about active assignments
      expect(
        () => rbac.removeOrganizationMember(
          organizationId: 'org_1',
          actorUserId: 'u_owner',
          targetUserId: 'u_bob',
        ),
        throwsStateError,
      );

      // Force removal revokes org, tournament, and race access immediately
      rbac.removeOrganizationMember(
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        targetUserId: 'u_bob',
        forceConfirmWithActiveAssignments: true,
      );
      expect(
        rbac.evaluatePermission(
          userId: 'u_bob',
          organizationId: 'org_1',
          tournamentId: 'trn_1',
          raceId: 'race_100m',
          permission: HierarchicalPermissions.raceStart,
        ),
        isFalse,
      );
    });

    test('Ownership transfer requires explicit confirmation & acceptance and logs audit', () {
      rbac.registerOrganizationOwner(
        organizationId: 'org_1',
        userId: 'u_owner',
        displayName: 'Alice',
        email: 'alice@org.com',
      );
      final inv = rbac.inviteToOrganization(
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        email: 'bob@org.com',
        role: OrgRole.admin,
      );
      rbac.acceptOrganizationInvitation(
        invitationIdOrCode: inv.invitationCode,
        userId: 'u_bob',
        displayName: 'Bob',
        email: 'bob@org.com',
      );

      rbac.transferOrganizationOwnership(
        organizationId: 'org_1',
        currentOwnerUserId: 'u_owner',
        newOwnerUserId: 'u_bob',
        confirmedByCurrentOwner: true,
        acceptedByNewOwner: true,
      );

      expect(rbac.getOrgMember('org_1', 'u_bob')!.role, OrgRole.owner);
      expect(rbac.getOrgMember('org_1', 'u_owner')!.role, OrgRole.admin);
      expect(
        rbac.auditLogs.any((l) => l.action == 'ORG_OWNERSHIP_TRANSFERRED'),
        isTrue,
      );
    });

    testWidgets('RaceOfficialsScreen & MyResponsibilitiesScreen render assignments cleanly', (tester) async {
      rbac.registerOrganizationOwner(
        organizationId: 'org_1',
        userId: 'u_owner',
        displayName: 'Alice',
        email: 'alice@org.com',
      );
      rbac.registerTournamentOwner(
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        creatorUserId: 'u_owner',
        displayName: 'Alice',
        email: 'alice@org.com',
      );
      final ev = TournamentEvent(
        id: 'ev_100m',
        tournamentId: 'trn_1',
        categoryId: 'cat_1',
        categoryName: 'Senior Men',
        discipline: '100m Final',
        distanceMeters: 100,
      );
      final trn = Tournament(
        id: 'trn_1',
        orgId: 'org_1',
        ownerId: 'u_owner',
        name: 'Metro Open',
        venue: 'Main Track',
        startDate: DateTime(2026, 6, 1),
        endDate: DateTime(2026, 6, 2),
        sessionPin: '123456',
        events: [ev],
      );

      rbac.assignRaceOfficial(
        raceId: 'ev_100m',
        raceName: 'Senior Men — 100m Final',
        tournamentId: 'trn_1',
        organizationId: 'org_1',
        actorUserId: 'u_owner',
        targetUserId: 'u_owner',
        targetDisplayName: 'Alice',
        role: RaceRole.starter,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: RaceOfficialsScreen(
            tournament: trn,
            raceEvent: ev,
            rbacService: rbac,
            currentUserId: 'u_owner',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Race Officials'), findsOneWidget);
      expect(find.text('Alice'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: MyResponsibilitiesScreen(
            currentUserId: 'u_owner',
            rbacService: rbac,
            tournaments: [trn],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('My Responsibilities'), findsOneWidget);
      expect(find.text('Senior Men — 100m Final – Starter'), findsOneWidget);
      expect(find.text('Metro Open'), findsOneWidget);
    });
  });
}
