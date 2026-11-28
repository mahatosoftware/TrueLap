import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/auth/access_guard.dart';
import 'package:truelap/core/auth/auth_models.dart';
import 'package:truelap/core/auth/authorization_service.dart';
import 'package:truelap/core/auth/membership_repository.dart';
import 'package:truelap/core/auth/permission_registry.dart';
import 'package:truelap/features/organization/members_and_access_screen.dart';

void main() {
  group('TrueLap RBAC UI Guard & Access Screen Tests', () {
    late MembershipRepository repository;
    late AuthorizationService authService;

    final testUser = UserProfile(
      userId: 'usr_official_01',
      email: 'judge.jane@truelap.io',
      displayName: 'Judge Jane',
      accountStatus: 'ACTIVE',
      createdAt: DateTime.utc(2026, 1, 1),
    );

    setUp(() {
      repository = MembershipRepository();
      authService = AuthorizationService(
        repo: repository,
        initialUser: testUser,
        initialOrganizationId: 'org_athletics_fed',
      );
    });

    testWidgets('PermissionGuard hides unauthorized button and shows when authorized', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PermissionGuard(
              permission: TrueLapPermissions.eventCreate,
              authorizationService: authService,
              child: const ElevatedButton(
                key: Key('btn_create_event'),
                onPressed: null,
                child: Text('Create Event'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially user has no roles in org_athletics_fed, button should be hidden
      expect(find.byKey(const Key('btn_create_event')), findsNothing);

      // Now grant ORGANIZATION_OWNER role
      await repository.saveOrganizationMembership(OrganizationMembership(
        userId: testUser.userId,
        organizationId: 'org_athletics_fed',
        roleIds: const ['ORGANIZATION_OWNER'],
        joinedAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
      ));

      // Refresh context
      authService.switchOrganization('org_athletics_fed');
      await tester.pumpAndSettle();

      // Now button should be visible
      expect(find.byKey(const Key('btn_create_event')), findsOneWidget);
    });

    testWidgets('PermissionGuard dims and absorbs pointer when disableInsteadOfHide is true', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PermissionGuard(
              permission: TrueLapPermissions.resultApprove, // separation of duties: not granted to owner
              authorizationService: authService,
              disableInsteadOfHide: true,
              child: const ElevatedButton(
                key: Key('btn_seal_result'),
                onPressed: null,
                child: Text('Seal Result'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Button is rendered inside AbsorbPointer with Opacity
      expect(find.byKey(const Key('btn_seal_result')), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is AbsorbPointer && w.absorbing == true), findsOneWidget);
      expect(find.byType(Tooltip), findsOneWidget);
    });

    testWidgets('AccessDeniedScreen renders explanatory UI and return button', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AccessDeniedScreen(
            requiredPermission: TrueLapPermissions.resultApprove,
            resourceName: 'Official Result Sealing',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('UNAUTHORIZED ACCESS'), findsOneWidget);
      expect(find.textContaining('Official Result Sealing'), findsOneWidget);
      expect(find.text('Required: result.approve'), findsOneWidget);
      expect(find.text('Return to Authorized Dashboard'), findsOneWidget);
    });

    testWidgets('MembersAndAccessScreen renders tabs and allows sending invitations and creating custom roles', (tester) async {
      tester.view.physicalSize = const Size(1200, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: MembersAndAccessScreen(
            organizationId: 'org_athletics_fed',
            organizationName: 'Athletics Federation',
            currentUserId: testUser.userId,
            membershipRepository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Athletics Federation — Access Control'), findsOneWidget);
      expect(find.text('Members'), findsOneWidget);
      expect(find.text('Invitations'), findsOneWidget);
      expect(find.text('Custom Roles'), findsOneWidget);

      // Verify active members
      expect(find.textContaining('User usr_official_01'), findsOneWidget);

      // Open Invite dialog
      await tester.tap(find.byTooltip('Invite Member'));
      await tester.pumpAndSettle();

      expect(find.text('Invite Member to Organization / Event'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Email Address'), 'invited.judge@gmail.com');
      await tester.tap(find.text('Send Invitation'));
      await tester.pumpAndSettle();

      // Switch to Invitations tab
      await tester.tap(find.text('Invitations'));
      await tester.pumpAndSettle();

      expect(find.text('invited.judge@gmail.com'), findsOneWidget);
      expect(find.text('PENDING'), findsOneWidget);

      // Switch to Custom Roles tab
      await tester.tap(find.text('Custom Roles'));
      await tester.pumpAndSettle();

      expect(find.text('Finish-Line Reviewer'), findsOneWidget);
    });
  });
}
