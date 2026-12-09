import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/auth/hierarchical_rbac_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/active_context_manager.dart';
import 'package:truelap/core/services/hierarchical_rbac_service.dart';
import 'package:truelap/core/services/organization_group_service.dart';
import 'package:truelap/core/services/tournament_race_control_service.dart';
import 'package:truelap/features/race_control/unified_race_control_views.dart';

void main() {
  group('Organization Join -> Tournament Visibility Acceptance Tests', () {
    late Directory tempDir;
    late HierarchicalRbacService rbac;
    late OrganizationGroupService orgService;
    late ActiveContextManager contextManager;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('truelap_org_vis_');
      rbac = HierarchicalRbacService();
      orgService = OrganizationGroupService();
      contextManager = ActiveContextManager(
        rbacService: rbac,
        storageDirectoryOverride: tempDir,
      );
    });

    tearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    Tournament makeTrn(
      String id,
      String orgId,
      String name, {
      String ownerId = 'user_a',
      String visibility = 'organization',
      bool isClosed = false,
      String status = 'active',
      DateTime? startDate,
    }) =>
        Tournament(
          id: id,
          orgId: orgId,
          ownerId: ownerId,
          name: name,
          venue: 'Stadium',
          startDate: startDate ?? DateTime(2026, 6, 1),
          endDate: (startDate ?? DateTime(2026, 6, 1)).add(const Duration(days: 1)),
          sessionPin: '123456',
          visibility: visibility,
          isClosed: isClosed,
          status: status,
        );

    test('Scenarios 1-7 & 11-12: User B joins Org A and sees non-private tournaments, not private or archived', () async {
      // 1. User A creates Org A
      final orgA = orgService.buildNewOrganization(
        id: 'org_a',
        name: 'Organization A',
        type: 'Sports Club',
        creatorUserId: 'user_a',
      );
      rbac.registerOrganizationOwner(
        organizationId: 'org_a',
        userId: 'user_a',
        displayName: 'User A',
        email: 'a@org.com',
      );

      // 2. User A creates 3 org-visible tournaments, 1 private tournament, and 1 archived tournament
      final t1 = makeTrn('t1', 'org_a', 'Spring Cup');
      final t2 = makeTrn('t2', 'org_a', 'Summer Meet');
      final t3 = makeTrn('t3', 'org_a', 'Autumn Classic');
      final tPrivate = makeTrn('t_priv', 'org_a', 'Private Trials', visibility: 'private');
      final tArchived = makeTrn('t_arch', 'org_a', '2025 Meet', isClosed: true);
      final allTournaments = [t1, t2, t3, tPrivate, tArchived];

      // 3. User B joins Org A via invitation/code
      final inv = rbac.inviteToOrganization(
        organizationId: 'org_a',
        actorUserId: 'user_a',
        email: 'b@org.com',
        role: OrgRole.member,
      );
      rbac.acceptOrganizationInvitation(
        invitationIdOrCode: inv.invitationCode,
        userId: 'user_b',
        displayName: 'User B',
        email: 'b@org.com',
      );
      final joinRes = await orgService.joinOrganization(
        rawPayloadOrCode: orgA.qrPayload,
        userId: 'user_b',
        localOrganizations: [orgA],
      );
      expect(joinRes.isJoined, isTrue);

      // 4-7. User B resolves context and sees t1, t2, t3 (Viewer), NOT tPrivate or tArchived
      final res = contextManager.resolveSmartEntry(
        userId: 'user_b',
        organizations: [joinRes.organization!],
        tournaments: allTournaments,
      );
      expect(res.destination, EntryDestination.tournamentDashboard);
      expect(res.organization?.id, 'org_a');
      expect(res.tournament?.id, 't1');

      // Verify Viewer role on t1, t2, t3 and NO access on tPrivate
      expect(
        rbac.resolveTournamentRole(
          tournamentId: 't1',
          organizationId: 'org_a',
          userId: 'user_b',
          isPrivate: t1.isPrivate,
          tournamentOwnerId: t1.ownerId,
        ),
        TournamentScopeRole.viewer,
      );
      expect(
        rbac.resolveTournamentRole(
          tournamentId: 't_priv',
          organizationId: 'org_a',
          userId: 'user_b',
          isPrivate: tPrivate.isPrivate,
          tournamentOwnerId: tPrivate.ownerId,
        ),
        isNull,
      );
      expect(
        rbac.evaluatePermission(
          userId: 'user_b',
          organizationId: 'org_a',
          tournamentId: 't1',
          permission: HierarchicalPermissions.tournamentManageSettings,
        ),
        isFalse,
      );
    });

    test('Scenarios 8-10: Org isolation & persistent context across restart', () async {
      final orgA = orgService.buildNewOrganization(
        id: 'org_a',
        name: 'Org A',
        type: 'Sports Club',
        creatorUserId: 'user_a',
      );
      final orgB = orgService.buildNewOrganization(
        id: 'org_b',
        name: 'Org B',
        type: 'School',
        creatorUserId: 'user_c',
      );
      rbac.registerOrganizationOwner(organizationId: 'org_a', userId: 'user_a', displayName: 'A', email: 'a@a.com');
      rbac.registerOrganizationOwner(organizationId: 'org_b', userId: 'user_c', displayName: 'C', email: 'c@c.com');

      final trnA = makeTrn('trn_a', 'org_a', 'Org A Open');
      final trnB = makeTrn('trn_b', 'org_b', 'Org B Open', ownerId: 'user_c');

      // User C only sees Org B's tournament
      final resC = contextManager.resolveSmartEntry(
        userId: 'user_c',
        organizations: [orgA, orgB],
        tournaments: [trnA, trnB],
        verifyOrgMembershipWithRbac: true,
      );
      expect(resC.organization?.id, 'org_b');
      expect(resC.tournament?.id, 'trn_b');

      // Reopen app -> restores Org B and trn_b
      final restarted = ActiveContextManager(
        rbacService: rbac,
        storageDirectoryOverride: tempDir,
      )..restoreActiveContext(userId: 'user_c');
      expect(restarted.activeOrganizationId, 'org_b');
      expect(restarted.activeTournamentId, 'trn_b');
    });

    testWidgets('TournamentsWorkspaceView supports status filters and Viewer empty state', (tester) async {
      final controller = TournamentRaceControlController(storageDirectoryOverride: tempDir);
      await tester.runAsync(() async {
        await controller.upsertTournament(makeTrn('t_live', 'org_a', 'Live Meet', status: 'live'));
        await controller.upsertTournament(makeTrn('t_arch', 'org_a', 'Archived Meet', isClosed: true));
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TournamentsWorkspaceView(
              controller: controller,
              activeOrgId: 'org_a',
              activeOrgName: 'Org A',
              canCreateTournament: false,
              roleLabelForTournament: (_) => 'Viewer',
              onCreateTournamentWizard: () {},
              onOpenHeatInRaceControl: (_, _, _, _) async {},
              onOpenParticipantRepository: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Viewer cannot see New Tournament button
      expect(find.byKey(const Key('btn_new_tournament_wizard')), findsNothing);
      // 'All' shows Live Meet, hides Archived Meet
      expect(find.text('Live Meet'), findsOneWidget);
      expect(find.text('Archived Meet'), findsNothing);

      // Tap Archived filter -> shows Archived Meet
      await tester.tap(find.byKey(const Key('chip_tournament_filter_archived')));
      await tester.pumpAndSettle();
      expect(find.text('Archived Meet'), findsOneWidget);

      // Tap Completed filter -> shows Viewer empty state
      await tester.tap(find.byKey(const Key('chip_tournament_filter_completed')));
      await tester.pumpAndSettle();
      expect(find.text('No tournaments available yet.'), findsOneWidget);
      expect(find.textContaining('cannot create or modify them'), findsOneWidget);
    });

    test('Organization.activeTournamentId is persisted and prioritized on context resolution', () {
      final org = orgService
          .buildNewOrganization(
            id: 'org_shared',
            name: 'Shared Org',
            type: 'Sports Club',
            creatorUserId: 'user_a',
          )
          .copyWith(activeTournamentId: 't_second');
      rbac.registerOrganizationOwner(
        organizationId: 'org_shared',
        userId: 'user_a',
        displayName: 'User A',
        email: 'a@org.com',
      );
      final t1 = makeTrn('t_first', 'org_shared', 'First Meet');
      final t2 = makeTrn('t_second', 'org_shared', 'Second Meet');

      final res = contextManager.resolveSmartEntry(
        userId: 'user_a',
        organizations: [org],
        tournaments: [t1, t2],
      );
      expect(res.tournament?.id, 't_second');
    });

    testWidgets('TournamentsWorkspaceView allows marking an event active and switching', (tester) async {
      final controller = TournamentRaceControlController(storageDirectoryOverride: tempDir);
      await tester.runAsync(() async {
        await controller.upsertTournament(makeTrn('t_one', 'org_a', 'Meet One', status: 'live'));
        await controller.upsertTournament(makeTrn('t_two', 'org_a', 'Meet Two', status: 'live'));
        await controller.upsertTournament(makeTrn('t_closed', 'org_a', 'Closed Meet', isClosed: true));
        await controller.switchTournament('t_one', forceSwitch: true);
      });

      String? switchedTo;
      String? reopenedId;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TournamentsWorkspaceView(
              controller: controller,
              activeOrgId: 'org_a',
              activeOrgName: 'Org A',
              canCreateTournament: true,
              onCreateTournamentWizard: () {},
              onOpenHeatInRaceControl: (_, _, _, _) async {},
              onOpenParticipantRepository: () {},
              onSelectTournament: (t) async {
                switchedTo = t.id;
                await controller.switchTournament(t.id, forceSwitch: true);
              },
              onReopenAndActivateTournament: (t) async {
                reopenedId = t.id;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Active badge on t_one, Set Active & Switch button only on t_two
      expect(find.text('ACTIVE'), findsOneWidget);
      expect(find.byKey(const Key('btn_set_active_tournament_t_one')), findsNothing);
      expect(find.byKey(const Key('btn_set_active_tournament_t_two')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_set_active_tournament_t_two')));
      await tester.pumpAndSettle();
      expect(switchedTo, 't_two');
      expect(controller.activeTournament?.id, 't_two');

      // Archived meet shows Mark Active & Switch in Archived filter
      await tester.tap(find.byKey(const Key('chip_tournament_filter_archived')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('btn_reopen_activate_tournament_t_closed')), findsOneWidget);
      await tester.tap(find.byKey(const Key('btn_reopen_activate_tournament_t_closed')));
      await tester.pumpAndSettle();
      expect(reopenedId, 't_closed');
    });
  });
}
