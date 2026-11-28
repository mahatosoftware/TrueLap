import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/auth/auth_models.dart';
import 'package:truelap/core/auth/membership_repository.dart';

void main() {
  group('TrueLap Invitations & Membership Lifecycle Tests', () {
    late MembershipRepository repository;

    setUp(() {
      repository = MembershipRepository();
    });

    test('Creates invitation, verifies token hash and pending state', () async {
      final invitation = UserInvitation(
        invitationId: 'inv_timer_01',
        organizationId: 'org_athletics_fed',
        eventId: 'evt_state_championship',
        invitedUserEmail: 'timer.john@gmail.com',
        invitedBy: 'usr_organizer_01',
        roleIds: const ['TIMING_OPERATOR'],
        resourceAssignments: const ResourceAssignments(
          raceIds: ['race_boys_100m'],
        ),
        secureTokenHash: 'hash_secret_12345',
        expiresAt: DateTime.now().add(const Duration(days: 3)),
        createdAt: DateTime.now(),
      );

      await repository.createInvitation(invitation);

      final fetched = await repository.getInvitation('inv_timer_01');
      expect(fetched, isNotNull);
      expect(fetched!.invitedUserEmail, equals('timer.john@gmail.com'));
      expect(fetched.isPending, isTrue);
      expect(fetched.roleIds, contains('TIMING_OPERATOR'));

      // Check audit log emitted
      expect(repository.auditLogs.any((a) => a.action == 'INVITATION_CREATED'), isTrue);
    });

    test('Rejects invitation acceptance if accepting user email does not match invited email (Identity Spoofing Prevention)', () async {
      final invitation = UserInvitation(
        invitationId: 'inv_judge_01',
        organizationId: 'org_athletics_fed',
        invitedUserEmail: 'referee.sarah@gmail.com',
        invitedBy: 'usr_owner_01',
        roleIds: const ['CHIEF_JUDGE'],
        secureTokenHash: 'hash_secret_999',
        expiresAt: DateTime.now().add(const Duration(days: 1)),
        createdAt: DateTime.now(),
      );

      await repository.createInvitation(invitation);

      // Attempt to accept using a different authenticated user email
      final accepted = await repository.acceptInvitation(
        invitationId: 'inv_judge_01',
        userId: 'usr_attacker',
        userEmail: 'attacker.impostor@gmail.com',
      );

      expect(accepted, isFalse, reason: 'Identity spoofing must be blocked when accepting invitations');

      final checkInv = await repository.getInvitation('inv_judge_01');
      expect(checkInv!.invitationStatus, equals(InvitationStatus.pending));
    });

    test('Successfully accepts invitation when identity matches and activates event membership', () async {
      final invitation = UserInvitation(
        invitationId: 'inv_camera_01',
        organizationId: 'org_athletics_fed',
        eventId: 'evt_state_championship',
        invitedUserEmail: 'camera.pro@truelap.io',
        invitedBy: 'usr_owner_01',
        roleIds: const ['CAMERA_OPERATOR'],
        secureTokenHash: 'hash_secret_777',
        expiresAt: DateTime.now().add(const Duration(days: 2)),
        createdAt: DateTime.now(),
      );

      await repository.createInvitation(invitation);

      final accepted = await repository.acceptInvitation(
        invitationId: 'inv_camera_01',
        userId: 'usr_camera_valid',
        userEmail: 'camera.pro@truelap.io',
      );

      expect(accepted, isTrue);

      final eventMembership = await repository.getEventMembership(
        organizationId: 'org_athletics_fed',
        eventId: 'evt_state_championship',
        userId: 'usr_camera_valid',
      );

      expect(eventMembership, isNotNull);
      expect(eventMembership!.roleIds, contains('CAMERA_OPERATOR'));
      expect(eventMembership.isActive, isTrue);

      // Verify audit log
      expect(repository.auditLogs.any((a) => a.action == 'INVITATION_ACCEPTED'), isTrue);
    });
  });
}
