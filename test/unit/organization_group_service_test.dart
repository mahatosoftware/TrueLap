import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/services/organization_group_service.dart';

void main() {
  group('OrganizationGroupService (Circle-Group-Management)', () {
    final service = OrganizationGroupService();

    test('1. QR & Deep-link payload sanitization parses all formats cleanly', () {
      final p1 = OrganizationGroupService.parseJoinPayload(
        'truelap://org/join?orgId=org_123&code=ab23cd4&name=City%20Club',
      );
      expect(p1.orgId, 'org_123');
      expect(p1.code, 'AB23CD4');
      expect(p1.name, 'City Club');

      final p2 = OrganizationGroupService.parseJoinPayload(
        'https://truelap.app/join/xy78zw9/?utm_source=qr#frag',
      );
      expect(p2.orgId, isNull);
      expect(p2.code, 'XY78ZW9');

      final p3 = OrganizationGroupService.parseJoinPayload('  org_999/  ');
      expect(p3.orgId, 'org_999');

      final p4 = OrganizationGroupService.parseJoinPayload('k9m4p2q');
      expect(p4.code, 'K9M4P2Q');
    });

    test('2. One-time invite code grants immediate access and is consumed on first use', () async {
      final org = service.buildNewOrganization(
        id: 'org_1',
        name: 'Metro Track Club',
        type: 'Club',
        creatorUserId: 'admin_1',
        joinCode: 'MTR2026',
      );

      final gen = await service.generateOneTimeInviteCode(org);
      final oneTimeCode = gen.code;
      expect(gen.organization.oneTimeCodes, contains(oneTimeCode));

      // First redemption succeeds immediately
      final firstJoin = await service.joinOrganization(
        rawPayloadOrCode: oneTimeCode,
        userId: 'member_2',
        localOrganizations: [gen.organization],
        requireAdminApprovalForGeneralCode: true,
      );
      expect(firstJoin.outcome, OrganizationJoinOutcome.joinedImmediately);
      expect(firstJoin.organization!.memberIds, contains('member_2'));
      expect(firstJoin.organization!.oneTimeCodes, isNot(contains(oneTimeCode)));

      // Second attempt with the burned one-time code fails
      final secondJoin = await service.joinOrganization(
        rawPayloadOrCode: oneTimeCode,
        userId: 'member_3',
        localOrganizations: [firstJoin.organization!],
        requireAdminApprovalForGeneralCode: true,
      );
      expect(secondJoin.outcome, OrganizationJoinOutcome.notFound);
    });

    test('3. General code routes applicant to pendingMemberIds when approval is required', () async {
      final org = service.buildNewOrganization(
        id: 'org_2',
        name: 'State Federation',
        type: 'Federation',
        creatorUserId: 'admin_1',
        joinCode: 'FED2026',
      );

      final req = await service.joinOrganization(
        rawPayloadOrCode: org.qrPayload,
        userId: 'applicant_1',
        localOrganizations: [org],
        requireAdminApprovalForGeneralCode: true,
      );
      expect(req.outcome, OrganizationJoinOutcome.pendingApproval);
      expect(req.organization!.pendingMemberIds, contains('applicant_1'));
      expect(req.organization!.memberIds, isNot(contains('applicant_1')));

      // Admin approves applicant
      final approved = await service.approvePendingMember(req.organization!, 'applicant_1');
      expect(approved.pendingMemberIds, isNot(contains('applicant_1')));
      expect(approved.memberIds, contains('applicant_1'));
    });

    test('4. Successor Rule blocks sole admin from leaving until another member is promoted', () async {
      var org = service.buildNewOrganization(
        id: 'org_3',
        name: 'University Track',
        type: 'School / University',
        creatorUserId: 'admin_1',
        joinCode: 'UNI2026',
      );
      org = org.copyWith(memberIds: ['admin_1', 'member_2']);

      // Sole admin tries to leave while member_2 remains -> blocked
      final blocked = await service.leaveOrganization(org: org, userId: 'admin_1');
      expect(blocked.success, isFalse);
      expect(blocked.requiresAdminTransfer, isTrue);

      // Promote member_2 to admin, then admin_1 can leave cleanly
      final promoted = await service.promoteToAdmin(org, 'member_2');
      final allowed = await service.leaveOrganization(org: promoted, userId: 'admin_1');
      expect(allowed.success, isTrue);
      expect(allowed.updatedOrganization!.adminIds, ['member_2']);
      expect(allowed.updatedOrganization!.isPendingDelete, isFalse);
    });

    test('5. Last remaining member leaving marks organization isPendingDelete = true', () async {
      final org = service.buildNewOrganization(
        id: 'org_4',
        name: 'Solo Club',
        type: 'Club',
        creatorUserId: 'admin_1',
        joinCode: 'SOLO123',
      );

      final res = await service.leaveOrganization(org: org, userId: 'admin_1');
      expect(res.success, isTrue);
      expect(res.updatedOrganization!.isPendingDelete, isTrue);
    });
  });
}
