import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'dart:convert';

import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/notification_models.dart';
import 'package:truelap/core/services/firestore_service.dart';

/// Unified in-app notification repository with deterministic deduplication,
/// read/unread tracking, deep links, and FCM device token storage ready for
/// server-side Cloud Function push delivery.
class NotificationService extends ChangeNotifier {
  final FirebaseFirestore? _injectedFirestore;
  final Map<String, AppNotification> _localNotifications = {};

  NotificationService({FirebaseFirestore? firestore})
      : _injectedFirestore = firestore;

  FirebaseFirestore? get _firestore {
    if (_injectedFirestore != null) return _injectedFirestore;
    if (FirestoreService().isFirebaseInitialized) {
      return FirebaseFirestore.instance;
    }
    return null;
  }

  /// Returns all local in-memory notifications for [userId], newest first.
  List<AppNotification> getLocalNotificationsForUser(String userId) {
    final list = _localNotifications.values
        .where((n) => n.recipientUserId == userId)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  int getLocalUnreadCount(String userId) {
    return _localNotifications.values
        .where((n) => n.recipientUserId == userId && !n.isRead)
        .length;
  }

  /// Saves a notification idempotently using its deterministic [AppNotification.id].
  /// Duplicate IDs are ignored so recipients are never notified twice for the same event.
  Future<bool> createNotification(AppNotification notification) async {
    if (_localNotifications.containsKey(notification.id)) {
      return false;
    }
    _localNotifications[notification.id] = notification;
    notifyListeners();

    final firestore = _firestore;
    if (firestore != null) {
      try {
        // Write directly without a cross-user get(); deterministic IDs ensure
        // deduplication because rules reject updates from non-recipients.
        await firestore
            .collection('notifications')
            .doc(notification.id)
            .set(notification.toJson());
      } catch (e) {
        debugPrint('NotificationService.createNotification notice: $e');
      }
    }
    return true;
  }

  /// Notifies every unique organization Owner and Admin once (excluding the applicant)
  /// and sends a confirmation notification to the applicant.
  Future<int> notifyJoinRequestCreated({
    required Organization organization,
    required OrganizationJoinRequest request,
  }) async {
    final applicantLabel = request.applicantName.trim().isNotEmpty
        ? request.applicantName.trim()
        : (request.applicantEmail.trim().isNotEmpty
            ? request.applicantEmail.trim()
            : 'A user');

    final recipients = <String>{
      if (organization.createdBy.trim().isNotEmpty) organization.createdBy.trim(),
      ...organization.adminIds.map((e) => e.trim()).where((e) => e.isNotEmpty),
    }..remove(request.userId);

    int sent = 0;
    final now = DateTime.now();

    for (final adminUid in recipients) {
      final notif = AppNotification(
        id: AppNotification.deterministicId(
          type: NotificationType.joinRequestReceived,
          requestId: request.id,
          recipientUserId: adminUid,
        ),
        recipientUserId: adminUid,
        type: NotificationType.joinRequestReceived,
        title: 'New Join Request',
        body: '$applicantLabel has requested to join ${organization.name}.',
        organizationId: organization.id,
        organizationName: organization.name,
        requestId: request.id,
        deepLink: 'truelap://org/${organization.id}/join-requests?requestId=${request.id}',
        createdAt: now,
      );
      if (await createNotification(notif)) sent++;
    }

    // Confirmation notification to the applicant
    final applicantConfirm = AppNotification(
      id: AppNotification.deterministicId(
        type: NotificationType.joinRequestSubmitted,
        requestId: request.id,
        recipientUserId: request.userId,
      ),
      recipientUserId: request.userId,
      type: NotificationType.joinRequestSubmitted,
      title: 'Request Submitted',
      body: 'Your request to join ${organization.name} is awaiting approval.',
      organizationId: organization.id,
      organizationName: organization.name,
      requestId: request.id,
      deepLink: 'truelap://org/${organization.id}/join-requests?requestId=${request.id}',
      createdAt: now,
    );
    if (await createNotification(applicantConfirm)) sent++;

    return sent;
  }

  /// Notifies the applicant that their join request was approved.
  Future<bool> notifyJoinRequestApproved({
    required Organization organization,
    required OrganizationJoinRequest request,
  }) async {
    final notif = AppNotification(
      id: AppNotification.deterministicId(
        type: NotificationType.joinRequestApproved,
        requestId: request.id,
        recipientUserId: request.userId,
      ),
      recipientUserId: request.userId,
      type: NotificationType.joinRequestApproved,
      title: 'Request Approved',
      body:
          'Your request to join ${organization.name} has been approved. You can now access the organization.',
      organizationId: organization.id,
      organizationName: organization.name,
      requestId: request.id,
      deepLink: 'truelap://org/${organization.id}',
      createdAt: DateTime.now(),
    );
    return createNotification(notif);
  }

  /// Notifies the applicant that their join request was rejected (with optional reason).
  Future<bool> notifyJoinRequestRejected({
    required Organization organization,
    required OrganizationJoinRequest request,
    String? reason,
  }) async {
    final reasonSuffix = (reason != null && reason.trim().isNotEmpty)
        ? ' Reason: ${reason.trim()}'
        : '';
    final notif = AppNotification(
      id: AppNotification.deterministicId(
        type: NotificationType.joinRequestRejected,
        requestId: request.id,
        recipientUserId: request.userId,
      ),
      recipientUserId: request.userId,
      type: NotificationType.joinRequestRejected,
      title: 'Request Not Approved',
      body: 'Your request to join ${organization.name} was not approved.$reasonSuffix',
      organizationId: organization.id,
      organizationName: organization.name,
      requestId: request.id,
      deepLink: 'truelap://org/${organization.id}/join-requests?requestId=${request.id}',
      createdAt: DateTime.now(),
    );
    return createNotification(notif);
  }

  /// Marks a single notification as read.
  Future<void> markAsRead(String notificationId) async {
    final existing = _localNotifications[notificationId];
    final now = DateTime.now();
    if (existing != null && !existing.isRead) {
      _localNotifications[notificationId] = existing.copyWith(
        isRead: true,
        readAt: now,
      );
      notifyListeners();
    }
    final firestore = _firestore;
    if (firestore != null) {
      try {
        await firestore.collection('notifications').doc(notificationId).update({
          'isRead': true,
          'readAt': now.toIso8601String(),
        });
      } catch (e) {
        debugPrint('NotificationService.markAsRead notice: $e');
      }
    }
  }

  /// Marks all notifications for [userId] as read.
  Future<void> markAllAsRead(String userId) async {
    final now = DateTime.now();
    final unreadIds = <String>[];
    for (final entry in _localNotifications.entries) {
      if (entry.value.recipientUserId == userId && !entry.value.isRead) {
        _localNotifications[entry.key] = entry.value.copyWith(
          isRead: true,
          readAt: now,
        );
        unreadIds.add(entry.key);
      }
    }
    if (unreadIds.isNotEmpty) notifyListeners();

    final firestore = _firestore;
    if (firestore != null) {
      try {
        final snap = await firestore
            .collection('notifications')
            .where('recipientUserId', isEqualTo: userId)
            .where('isRead', isEqualTo: false)
            .get();
        final batch = firestore.batch();
        for (final doc in snap.docs) {
          batch.update(doc.reference, {
            'isRead': true,
            'readAt': now.toIso8601String(),
          });
        }
        if (snap.docs.isNotEmpty) await batch.commit();
      } catch (e) {
        debugPrint('NotificationService.markAllAsRead notice: $e');
      }
    }
  }

  /// Streams notifications for [userId] (falls back gracefully to local cache when offline).
  Stream<List<AppNotification>> streamUserNotifications(String userId) {
    final firestore = _firestore;
    if (firestore == null || userId.isEmpty) {
      return Stream.value(getLocalNotificationsForUser(userId));
    }
    return firestore
        .collection('notifications')
        .where('recipientUserId', isEqualTo: userId)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((d) => AppNotification.fromJson(d.data()))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      for (final n in list) {
        _localNotifications[n.id] = n;
      }
      return list;
    }).handleError((Object e) {
      debugPrint('streamUserNotifications notice: $e');
    });
  }

  /// Stores a user's FCM device token safely under `users/{userId}/fcmTokens/{tokenHash}`
  /// so a Cloud Function can dispatch push notifications without exposing raw tokens.
  Future<void> saveDevicePushToken({
    required String userId,
    required String token,
    String platform = 'unknown',
  }) async {
    final firestore = _firestore;
    if (firestore == null || userId.isEmpty || token.trim().isEmpty) return;
    final tokenHash = sha256.convert(utf8.encode(token.trim())).toString();
    try {
      await firestore
          .collection('users')
          .doc(userId)
          .collection('fcmTokens')
          .doc(tokenHash)
          .set({
        'token': token.trim(),
        'platform': platform,
        'updatedAt': DateTime.now().toIso8601String(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('NotificationService.saveDevicePushToken notice: $e');
    }
  }
}
