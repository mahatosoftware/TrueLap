import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/notification_models.dart';
import 'package:truelap/core/services/notification_service.dart';
import 'package:truelap/core/services/organization_group_service.dart';

void main() {
  final now = DateTime(2026, 12, 19, 10, 0);

  Organization makeOrg({
    String id = 'org_1',
    String name = 'ABC Athletics Club',
    String ownerId = 'owner_1',
    List<String> adminIds = const ['owner_1', 'admin_2'],
    List<String> memberIds = const ['owner_1', 'admin_2'],
    List<String> pendingMemberIds = const ['applicant_1'],
  }) {
    return Organization(
      id: id,
      name: name,
      type: 'Sports Club',
      address: 'Stadium Rd',
      createdAt: now,
      createdBy: ownerId,
      adminIds: adminIds,
      memberIds: memberIds,
      pendingMemberIds: pendingMemberIds,
    );
  }

  OrganizationJoinRequest makePendingReq({
    String id = 'req_1',
    String orgId = 'org_1',
    String userId = 'applicant_1',
    String name = 'Rahul Kumar',
  }) {
    return OrganizationJoinRequest(
      id: id,
      organizationId: orgId,
      organizationName: 'ABC Athletics Club',
      userId: userId,
      applicantName: name,
      applicantEmail: 'rahul@example.com',
      status: JoinRequestStatus.pending,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('Join Request & Notification Workflow', () {
    test('notifies owner and each admin exactly once and confirms to applicant', () async {
      final notifService = NotificationService();
      final org = makeOrg(adminIds: const ['owner_1', 'admin_2', 'admin_2']);
      final req = makePendingReq();

      final firstCount = await notifService.notifyJoinRequestCreated(
        organization: org,
        request: req,
      );
      // owner_1 + admin_2 + applicant_1 = 3 unique notifications
      expect(firstCount, 3);

      // Re-invoking must deduplicate cleanly
      final secondCount = await notifService.notifyJoinRequestCreated(
        organization: org,
        request: req,
      );
      expect(secondCount, 0);

      final ownerNotifs = notifService.getLocalNotificationsForUser('owner_1');
      expect(ownerNotifs.length, 1);
      expect(
        ownerNotifs.first.body,
        'Rahul Kumar has requested to join ABC Athletics Club.',
      );
      expect(ownerNotifs.first.deepLink, contains('join-requests'));
    });

    test('blocks applicant self-approval and non-admin approval', () async {
      final notifService = NotificationService();
      final service = OrganizationGroupService(notificationService: notifService);
      final org = makeOrg();
      final req = makePendingReq();

      expect(
        () => service.approveJoinRequest(
          organization: org,
          request: req,
          reviewerUserId: 'applicant_1',
        ),
        throwsStateError,
      );

      expect(
        () => service.approveJoinRequest(
          organization: org,
          request: req,
          reviewerUserId: 'random_member',
        ),
        throwsStateError,
      );
    });

    test('approves pending request once, adds member without duplicate, and notifies applicant', () async {
      final notifService = NotificationService();
      final service = OrganizationGroupService(notificationService: notifService);
      final org = makeOrg();
      final req = makePendingReq();

      final approved = await service.approveJoinRequest(
        organization: org,
        request: req,
        reviewerUserId: 'admin_2',
      );
      expect(approved.request.status, JoinRequestStatus.approved);
      expect(approved.organization.memberIds, contains('applicant_1'));
      expect(approved.organization.pendingMemberIds, isNot(contains('applicant_1')));

      // Attempting second approval on already-approved request must fail
      expect(
        () => service.approveJoinRequest(
          organization: approved.organization,
          request: approved.request,
          reviewerUserId: 'owner_1',
        ),
        throwsStateError,
      );

      final applicantNotifs = notifService.getLocalNotificationsForUser('applicant_1');
      expect(applicantNotifs.length, 1);
      expect(applicantNotifs.first.type, NotificationType.joinRequestApproved);
      expect(
        applicantNotifs.first.body,
        contains('Your request to join ABC Athletics Club has been approved.'),
      );
    });

    test('rejects pending request with reason without adding membership and notifies applicant', () async {
      final notifService = NotificationService();
      final service = OrganizationGroupService(notificationService: notifService);
      final org = makeOrg();
      final req = makePendingReq();

      final rejected = await service.rejectJoinRequest(
        organization: org,
        request: req,
        reviewerUserId: 'owner_1',
        reason: 'Incomplete club verification',
      );
      expect(rejected.request.status, JoinRequestStatus.rejected);
      expect(rejected.organization.memberIds, isNot(contains('applicant_1')));

      final applicantNotifs = notifService.getLocalNotificationsForUser('applicant_1');
      expect(applicantNotifs.length, 1);
      expect(applicantNotifs.first.type, NotificationType.joinRequestRejected);
      expect(applicantNotifs.first.body, contains('Incomplete club verification'));

      await notifService.markAllAsRead('applicant_1');
      expect(notifService.getLocalUnreadCount('applicant_1'), 0);
    });
  });
}
