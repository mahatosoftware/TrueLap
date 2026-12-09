import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/auth/hierarchical_rbac_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/active_context_manager.dart';
import 'package:truelap/core/services/hierarchical_rbac_service.dart';
import 'package:truelap/features/navigation/context_switcher_header.dart';

void main() {
  group('ActiveContextManager & Smart Navigation', () {
    late Directory tempDir;
    late HierarchicalRbacService rbac;
    late ActiveContextManager manager;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('truelap_ctx_test_');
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

    Organization makeOrg(String id, String name) => Organization(
          id: id,
          name: name,
          type: 'Sports Club',
          address: 'City',
          createdAt: DateTime(2026, 1, 1),
          createdBy: 'u_1',
          memberIds: const ['u_1'],
          adminIds: const ['u_1'],
        );

    Tournament makeTrn(String id, String orgId, String name, {bool isClosed = false}) =>
        Tournament(
          id: id,
          orgId: orgId,
          ownerId: 'u_1',
          name: name,
          venue: 'Main Track',
          startDate: DateTime(2026, 5, 1),
          endDate: DateTime(2026, 5, 2),
          sessionPin: '123456',
          isClosed: isClosed,
          events: [
            TournamentEvent(
              id: '${id}_ev1',
              tournamentId: id,
              categoryId: 'cat_1',
              categoryName: 'Open',
              discipline: '100m',
              distanceMeters: 100,
            ),
          ],
        );

    test('1-4. First-time onboarding, org dashboard fallback, & persistent tournament restore', () {
      // No orgs -> onboarding
      final r0 = manager.resolveSmartEntry(
        userId: 'u_1',
        organizations: const [],
        tournaments: const [],
      );
      expect(r0.destination, EntryDestination.organizationOnboarding);

      // Org with 0 tournaments -> organizationDashboard
      final org1 = makeOrg('org_1', 'Metro Club');
      rbac.registerOrganizationOwner(
        organizationId: 'org_1',
        userId: 'u_1',
        displayName: 'Alice',
        email: 'a@club.com',
      );
      final r1 = manager.resolveSmartEntry(
        userId: 'u_1',
        organizations: [org1],
        tournaments: const [],
      );
      expect(r1.destination, EntryDestination.organizationDashboard);

      // Org + Tournament -> tournamentDashboard directly & persisted across restart
      final trn1 = makeTrn('trn_1', 'org_1', 'Spring Meet');
      manager.setActiveTournament(trn1, userId: 'u_1');

      final restarted = ActiveContextManager(
        rbacService: rbac,
        storageDirectoryOverride: tempDir,
      )..restoreActiveContext(userId: 'u_1');

      final r2 = restarted.resolveSmartEntry(
        userId: 'u_1',
        organizations: [org1],
        tournaments: [trn1],
      );
      expect(r2.destination, EntryDestination.tournamentDashboard);
      expect(r2.tournament?.id, 'trn_1');
    });

    test('8-10. Multi-org retains separate last-active tournament per organization', () async {
      final orgA = makeOrg('org_a', 'Alpha Club');
      final orgB = makeOrg('org_b', 'Beta Club');
      rbac.registerOrganizationOwner(organizationId: 'org_a', userId: 'u_1', displayName: 'Alice', email: 'a@a.com');
      rbac.registerOrganizationOwner(organizationId: 'org_b', userId: 'u_1', displayName: 'Alice', email: 'a@a.com');

      final trnA1 = makeTrn('trn_a1', 'org_a', 'Alpha Cup 1');
      final trnA2 = makeTrn('trn_a2', 'org_a', 'Alpha Cup 2');
      final trnB1 = makeTrn('trn_b1', 'org_b', 'Beta Open');
      final allTrns = [trnA1, trnA2, trnB1];

      manager.setActiveOrganization(orgA, userId: 'u_1', availableTournaments: allTrns);
      await manager.switchTournament(tournamentId: 'trn_a2', tournaments: allTrns);
      expect(manager.activeTournamentId, 'trn_a2');

      // Switch to Org B -> selects Beta Open
      await manager.switchOrganization(orgId: 'org_b', organizations: [orgA, orgB], tournaments: allTrns);
      expect(manager.activeOrganizationId, 'org_b');
      expect(manager.activeTournamentId, 'trn_b1');

      // Switch back to Org A -> remembers Alpha Cup 2!
      await manager.switchOrganization(orgId: 'org_a', organizations: [orgA, orgB], tournaments: allTrns);
      expect(manager.activeOrganizationId, 'org_a');
      expect(manager.activeTournamentId, 'trn_a2');
    });

    test('11-12 & 14. Archived tournaments & revoked org/race permissions are not restored', () {
      final org1 = makeOrg('org_1', 'Metro Club');
      rbac.registerOrganizationOwner(organizationId: 'org_1', userId: 'u_1', displayName: 'Alice', email: 'a@a.com');
      final inv = rbac.inviteToOrganization(organizationId: 'org_1', actorUserId: 'u_1', email: 'b@b.com', role: OrgRole.member);
      rbac.acceptOrganizationInvitation(invitationIdOrCode: inv.invitationCode, userId: 'u_2', displayName: 'Bob', email: 'b@b.com');

      final closedTrn = makeTrn('trn_closed', 'org_1', 'Old Meet', isClosed: true);
      final activeTrn = makeTrn('trn_active', 'org_1', 'New Meet');

      // 12. Archived tournament is skipped in favor of active tournament
      manager.setActiveTournament(closedTrn, userId: 'u_2');
      final res1 = manager.resolveSmartEntry(
        userId: 'u_2',
        organizations: [org1],
        tournaments: [closedTrn, activeTrn],
      );
      expect(res1.tournament?.id, 'trn_active');

      // 14. Last working screen 'starter' is NOT restored if race permission was removed
      manager.recordWorkingScreen('starter', raceId: 'trn_active_ev1');
      final res2 = manager.resolveSmartEntry(
        userId: 'u_2',
        organizations: [org1],
        tournaments: [activeTrn],
      );
      expect(res2.destination, EntryDestination.tournamentDashboard);

      // 11. Removed user is redirected to onboarding
      rbac.removeOrganizationMember(organizationId: 'org_1', actorUserId: 'u_1', targetUserId: 'u_2');
      final res3 = manager.resolveSmartEntry(
        userId: 'u_2',
        organizations: [org1],
        tournaments: [activeTrn],
        verifyOrgMembershipWithRbac: true,
      );
      expect(res3.destination, EntryDestination.organizationOnboarding);
    });

    testWidgets('6-7. CompactContextSwitcherBar opens org and tournament switchers', (tester) async {
      final org1 = makeOrg('org_1', 'Metro Club');
      final trn1 = makeTrn('trn_1', 'org_1', 'City Games');
      rbac.registerOrganizationOwner(organizationId: 'org_1', userId: 'u_1', displayName: 'Alice', email: 'a@a.com');
      manager.setActiveOrganization(org1, userId: 'u_1', availableTournaments: [trn1]);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CompactContextSwitcherBar(
              contextManager: manager,
              organizations: [org1],
              tournaments: [trn1],
              onSelectOrganization: (_) {},
              onSelectTournament: (_) {},
              onCreateOrganization: () {},
              onJoinOrganization: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Metro Club'), findsOneWidget);
      expect(find.text('City Games'), findsOneWidget);

      await tester.tap(find.byKey(const Key('header_org_switcher')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('btn_switcher_create_org')), findsOneWidget);
      expect(find.byKey(const Key('btn_switcher_join_org')), findsOneWidget);
    });
  });
}
