import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/auth/auth_models.dart';
import 'package:truelap/core/auth/permission_registry.dart';
import 'package:truelap/core/auth/permission_resolver.dart';

void main() {
  group('TrueLap Enterprise RBAC & PermissionResolver Tests', () {
    final activeUser = UserProfile(
      userId: 'usr_normal_01',
      email: 'timer@truelap.io',
      displayName: 'Alex Timer',
      accountStatus: 'ACTIVE',
      createdAt: DateTime.utc(2026, 1, 1),
    );

    final suspendedUser = UserProfile(
      userId: 'usr_suspended_01',
      email: 'bad@actor.com',
      displayName: 'Bad Actor',
      accountStatus: 'SUSPENDED',
      createdAt: DateTime.utc(2026, 1, 1),
    );

    final superAdminUser = UserProfile(
      userId: 'usr_super_admin',
      email: 'admin@truelap.com',
      displayName: 'Platform Admin',
      accountStatus: 'ACTIVE',
      platformRole: PlatformRole.platformSuperAdmin,
      createdAt: DateTime.utc(2026, 1, 1),
    );

    final orgOwnerMembership = OrganizationMembership(
      userId: 'usr_normal_01',
      organizationId: 'org_athletics_fed',
      roleIds: const ['ORGANIZATION_OWNER'],
      joinedAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

    test('Platform Super Admin has universal access', () {
      final allowed = PermissionResolver.evaluate(
        user: superAdminUser,
        orgMembership: null,
        permissionId: TrueLapPermissions.organizationUpdate,
      );
      expect(allowed, isTrue);
    });

    test('Suspended user is denied all actions regardless of role', () {
      final allowed = PermissionResolver.evaluate(
        user: suspendedUser,
        orgMembership: orgOwnerMembership,
        permissionId: TrueLapPermissions.eventRead,
      );
      expect(allowed, isFalse);
    });

    test('Organization Owner can manage events, participants, and races', () {
      expect(
        PermissionResolver.evaluate(
          user: activeUser,
          orgMembership: orgOwnerMembership,
          permissionId: TrueLapPermissions.eventCreate,
        ),
        isTrue,
      );

      expect(
        PermissionResolver.evaluate(
          user: activeUser,
          orgMembership: orgOwnerMembership,
          permissionId: TrueLapPermissions.participantImport,
        ),
        isTrue,
      );

      expect(
        PermissionResolver.evaluate(
          user: activeUser,
          orgMembership: orgOwnerMembership,
          permissionId: TrueLapPermissions.raceConfigure,
        ),
        isTrue,
      );
    });

    test('Separation of Duties: Organization Owner CANNOT approve official results without Chief Judge role', () {
      final canApproveResult = PermissionResolver.evaluate(
        user: activeUser,
        orgMembership: orgOwnerMembership,
        eventMembership: null, // No Chief Judge role
        permissionId: TrueLapPermissions.resultApprove,
      );

      expect(canApproveResult, isFalse, reason: 'Administrative authority must NOT bypass sporting adjudication integrity');
    });

    test('Chief Judge in an event CAN legally approve official results', () {
      final chiefJudgeMembership = EventMembership(
        userId: 'usr_normal_01',
        organizationId: 'org_athletics_fed',
        eventId: 'evt_olympics',
        roleIds: const ['CHIEF_JUDGE'],
        joinedAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      final canApproveResult = PermissionResolver.evaluate(
        user: activeUser,
        orgMembership: orgOwnerMembership,
        eventMembership: chiefJudgeMembership,
        permissionId: TrueLapPermissions.resultApprove,
      );

      expect(canApproveResult, isTrue);
    });

    test('Resource Scoping: Timing Operator assigned only to Race A cannot operate Race B', () {
      final scopedTimingMembership = EventMembership(
        userId: 'usr_normal_01',
        organizationId: 'org_athletics_fed',
        eventId: 'evt_olympics',
        roleIds: const ['TIMING_OPERATOR'],
        assignedResources: const ResourceAssignments(
          raceIds: ['race_100m_boys'],
        ),
        joinedAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      // Check Race A (Authorized)
      final canStartRaceA = PermissionResolver.evaluate(
        user: activeUser,
        orgMembership: orgOwnerMembership,
        eventMembership: scopedTimingMembership,
        resourceType: ResourceType.race,
        resourceId: 'race_100m_boys',
        permissionId: TrueLapPermissions.timingStart,
      );
      expect(canStartRaceA, isTrue);

      // Check Race B (Unauthorized out of scope)
      final canStartRaceB = PermissionResolver.evaluate(
        user: activeUser,
        orgMembership: orgOwnerMembership,
        eventMembership: scopedTimingMembership,
        resourceType: ResourceType.race,
        resourceId: 'race_400m_girls',
        permissionId: TrueLapPermissions.timingStart,
      );
      expect(canStartRaceB, isFalse, reason: 'Operator is restricted to assigned raceIds only');
    });

    test('Custom Role grants designated capabilities', () {
      final customRole = CustomRole(
        roleId: 'role_photo_assistant',
        organizationId: 'org_athletics_fed',
        roleName: 'Photo-Finish Assistant',
        description: 'Assists with hairlines',
        permissionIds: const {TrueLapPermissions.evidenceAnnotate},
        createdBy: 'usr_admin',
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      final customMembership = EventMembership(
        userId: 'usr_normal_01',
        organizationId: 'org_athletics_fed',
        eventId: 'evt_olympics',
        roleIds: const ['role_photo_assistant'],
        joinedAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      final canAnnotate = PermissionResolver.evaluate(
        user: activeUser,
        orgMembership: orgOwnerMembership,
        eventMembership: customMembership,
        customRoles: [customRole],
        permissionId: TrueLapPermissions.evidenceAnnotate,
      );
      expect(canAnnotate, isTrue);

      final viewerOrgMembership = OrganizationMembership(
        userId: 'usr_normal_01',
        organizationId: 'org_athletics_fed',
        roleIds: const ['ORGANIZATION_VIEWER'],
        joinedAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      final canDeleteEventAsViewer = PermissionResolver.evaluate(
        user: activeUser,
        orgMembership: viewerOrgMembership,
        eventMembership: customMembership,
        customRoles: [customRole],
        permissionId: TrueLapPermissions.eventDelete,
      );
      expect(canDeleteEventAsViewer, isFalse);
    });
  });
}
