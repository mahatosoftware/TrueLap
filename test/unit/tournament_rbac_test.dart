import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/auth/tournament_rbac_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/tournament_rbac_service.dart';
import 'package:truelap/features/events/tournament_members_screen.dart';

Tournament _makeTournament(String id, String name) => Tournament(
      id: id,
      orgId: 'org_1',
      name: name,
      venue: 'Track A',
      startDate: DateTime(2026, 11, 28),
      endDate: DateTime(2026, 11, 29),
    );

void main() {
  group('Tournament Ownership, Invitations & RBAC - All 30 Acceptance Scenarios', () {
    late TournamentRbacService rbac;
    late Tournament trn1;
    late Tournament trn2;

    setUp(() {
      rbac = TournamentRbacService();
      trn1 = rbac.registerTournamentOwner(
        tournament: _makeTournament('trn_1', 'Championship 2026'),
        creatorUserId: 'user_a',
        creatorName: 'User A',
        creatorEmail: 'a@truelap.app',
      );
      trn2 = rbac.registerTournamentOwner(
        tournament: _makeTournament('trn_2', 'Invitational 2026'),
        creatorUserId: 'user_other_owner',
        creatorName: 'Other Owner',
        creatorEmail: 'other@truelap.app',
      );
    });

    test('1-11: Owner, Admin (invite+accept), Race Manager, Starter, Finish Operator, Chief Judge roles', () {
      // 1. User A is Owner
      expect(trn1.ownerId, 'user_a');
      expect(rbac.resolveEffectiveRole(trn1.id, 'user_a'), TournamentRole.owner);
      expect(rbac.hasPermission(trn1.id, 'user_a', TournamentPermissions.transferOwnership), isTrue);

      // 2 & 3. Owner invites User B as Administrator -> pending grants nothing -> accept grants Admin
      final invB = rbac.inviteMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        emailOrUserId: 'b@truelap.app',
        assignedRole: TournamentRole.administrator,
      );
      expect(rbac.resolveEffectiveRole(trn1.id, 'user_b'), TournamentRole.viewer);
      rbac.acceptInvitation(
        tournamentId: trn1.id,
        invitationId: invB.invitation.invitationId,
        rawToken: invB.rawToken,
        acceptingUserId: 'user_b',
        displayName: 'User B',
        email: 'b@truelap.app',
      );
      expect(rbac.resolveEffectiveRole(trn1.id, 'user_b'), TournamentRole.administrator);
      expect(rbac.hasPermission(trn1.id, 'user_b', TournamentPermissions.manageCategoriesEvents), isTrue);
      expect(rbac.hasPermission(trn1.id, 'user_b', TournamentPermissions.transferOwnership), isFalse);

      // 4 & 5. Race Manager
      rbac.addMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        targetUserId: 'user_c',
        displayName: 'User C',
        email: 'c@truelap.app',
        role: TournamentRole.raceManager,
      );
      expect(rbac.hasPermission(trn1.id, 'user_c', TournamentPermissions.accessRaceControl), isTrue);
      expect(rbac.hasPermission(trn1.id, 'user_c', TournamentPermissions.transferOwnership), isFalse);

      // 6 & 7. Starter Operator
      rbac.addMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        targetUserId: 'user_d',
        displayName: 'User D',
        email: 'd@truelap.app',
        role: TournamentRole.starterOperator,
      );
      expect(rbac.hasPermission(trn1.id, 'user_d', TournamentPermissions.startRace), isTrue);
      expect(rbac.hasPermission(trn1.id, 'user_d', TournamentPermissions.approveResults), isFalse);

      // 8 & 9. Finish Line Operator
      rbac.addMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        targetUserId: 'user_e',
        displayName: 'User E',
        email: 'e@truelap.app',
        role: TournamentRole.finishLineOperator,
      );
      expect(rbac.hasPermission(trn1.id, 'user_e', TournamentPermissions.capturePhotoFinish), isTrue);
      expect(rbac.hasPermission(trn1.id, 'user_e', TournamentPermissions.approveResults), isFalse);

      // 10 & 11. Chief Judge
      rbac.addMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        targetUserId: 'user_f',
        displayName: 'User F',
        email: 'f@truelap.app',
        role: TournamentRole.chiefJudge,
      );
      expect(rbac.hasPermission(trn1.id, 'user_f', TournamentPermissions.approveResults), isTrue);
      expect(rbac.hasPermission(trn1.id, 'user_f', TournamentPermissions.transferOwnership), isFalse);
    });

    test('12-20: Default Viewer access & strict enforcement on all restricted operations', () {
      expect(rbac.resolveEffectiveRole(trn1.id, 'user_g'), TournamentRole.viewer);
      expect(rbac.hasPermission(trn1.id, 'user_g', TournamentPermissions.viewScoreboard), isTrue);
      expect(rbac.hasPermission(trn1.id, 'user_g', TournamentPermissions.viewPublishedResults), isTrue);

      for (final perm in [
        TournamentPermissions.startRace,
        TournamentPermissions.capturePhotoFinish,
        TournamentPermissions.manageParticipants,
        TournamentPermissions.generateHeats,
        TournamentPermissions.approveResults,
        TournamentPermissions.adminDevices,
        TournamentPermissions.manageMembers,
      ]) {
        expect(rbac.hasPermission(trn1.id, 'user_g', perm), isFalse);
        expect(
          () => rbac.requirePermission(trn1.id, 'user_g', perm),
          throwsA(isA<TournamentAuthorizationException>()),
        );
      }
    });

    test('21-25: No self-promotion, immediate removal revocation, expired/revoked invites, unauthorized role change', () {
      rbac.addMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        targetUserId: 'user_admin',
        displayName: 'Admin',
        email: 'admin@truelap.app',
        role: TournamentRole.administrator,
        customPermissions: {TournamentPermissions.manageMembers},
      );

      // 21. Admin cannot promote themselves to Owner
      expect(
        () => rbac.changeMemberRole(
          tournamentId: trn1.id,
          actorUserId: 'user_admin',
          targetUserId: 'user_admin',
          newRole: TournamentRole.owner,
        ),
        throwsA(isA<TournamentAuthorizationException>()),
      );

      // 22. Removed member immediately loses access
      rbac.addMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        targetUserId: 'user_temp',
        displayName: 'Temp',
        email: 'temp@truelap.app',
        role: TournamentRole.starterOperator,
      );
      expect(rbac.hasPermission(trn1.id, 'user_temp', TournamentPermissions.startRace), isTrue);
      rbac.removeMember(tournamentId: trn1.id, actorUserId: 'user_a', targetUserId: 'user_temp');
      expect(rbac.hasPermission(trn1.id, 'user_temp', TournamentPermissions.startRace), isFalse);
      expect(rbac.resolveEffectiveRole(trn1.id, 'user_temp'), TournamentRole.viewer);

      // 23. Expired invitation cannot be accepted
      final expiredInv = rbac.inviteMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        emailOrUserId: 'exp@truelap.app',
        assignedRole: TournamentRole.raceManager,
        ttl: const Duration(seconds: 1),
      );
      expect(
        () => rbac.acceptInvitation(
          tournamentId: trn1.id,
          invitationId: expiredInv.invitation.invitationId,
          rawToken: expiredInv.rawToken,
          acceptingUserId: 'user_exp',
          displayName: 'Exp',
          email: 'exp@truelap.app',
          nowOverride: DateTime.now().add(const Duration(minutes: 5)),
        ),
        throwsA(isA<TournamentAuthorizationException>()),
      );

      // 24. Revoked invitation cannot be reused
      final revokedInv = rbac.inviteMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        emailOrUserId: 'rev@truelap.app',
        assignedRole: TournamentRole.raceManager,
      );
      rbac.revokeInvitation(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        invitationId: revokedInv.invitation.invitationId,
      );
      expect(
        () => rbac.acceptInvitation(
          tournamentId: trn1.id,
          invitationId: revokedInv.invitation.invitationId,
          rawToken: revokedInv.rawToken,
          acceptingUserId: 'user_rev',
          displayName: 'Rev',
          email: 'rev@truelap.app',
        ),
        throwsA(isA<TournamentAuthorizationException>()),
      );

      // 25. Unauthorized member cannot modify another member's role
      rbac.addMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        targetUserId: 'user_starter',
        displayName: 'Starter',
        email: 's@truelap.app',
        role: TournamentRole.starterOperator,
      );
      expect(
        () => rbac.changeMemberRole(
          tournamentId: trn1.id,
          actorUserId: 'user_starter',
          targetUserId: 'user_admin',
          newRole: TournamentRole.viewer,
        ),
        throwsA(isA<TournamentAuthorizationException>()),
      );
    });

    test('26-29: Explicit ownership transfer, audit log, and cross-tournament isolation', () {
      rbac.addMember(
        tournamentId: trn1.id,
        actorUserId: 'user_a',
        targetUserId: 'user_b',
        displayName: 'User B',
        email: 'b@truelap.app',
        role: TournamentRole.administrator,
      );

      // 26. Ownership transfer requires explicit confirmation
      expect(
        () => rbac.transferOwnership(
          tournamentId: trn1.id,
          currentOwnerId: 'user_a',
          newOwnerId: 'user_b',
          explicitConfirmation: false,
        ),
        throwsA(isA<TournamentAuthorizationException>()),
      );
      rbac.transferOwnership(
        tournamentId: trn1.id,
        currentOwnerId: 'user_a',
        newOwnerId: 'user_b',
        explicitConfirmation: true,
        reason: 'Handover to Chief Director',
      );
      expect(rbac.resolveEffectiveRole(trn1.id, 'user_b'), TournamentRole.owner);
      expect(rbac.resolveEffectiveRole(trn1.id, 'user_a'), TournamentRole.administrator);

      // 27. All permission changes appear in audit log
      final logs = rbac.listAuditLogs(trn1.id);
      expect(logs.any((l) => l.action == 'TOURNAMENT_CREATED'), isTrue);
      expect(logs.any((l) => l.action == 'MEMBER_ADDED'), isTrue);
      expect(logs.any((l) => l.action == 'OWNERSHIP_TRANSFERRED'), isTrue);

      // 28 & 29. User B is Owner in trn1, but Viewer in trn2; User A is Owner in trn1, Viewer in trn2
      expect(rbac.resolveEffectiveRole(trn2.id, 'user_b'), TournamentRole.viewer);
      expect(rbac.resolveEffectiveRole(trn2.id, 'user_a'), TournamentRole.viewer);
    });

    testWidgets('Members & Permissions screen renders Owner badge and allows Add Member', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: TournamentMembersScreen(
            tournament: trn1,
            rbacService: rbac,
            currentUserId: 'user_a',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('OWNER'), findsOneWidget);
      expect(find.byKey(const Key('btn_add_member')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_add_member')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('input_invite_email')), 'judge@truelap.app');
      await tester.tap(find.byKey(const Key('btn_confirm_add_member')));
      await tester.pumpAndSettle();

      expect(find.textContaining('judge@truelap.app'), findsOneWidget);
    });
  });
}
