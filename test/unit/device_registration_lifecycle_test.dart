import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/services/device_registration_service.dart';

class _FlakyRegistrationBackend extends InMemoryDeviceRegistrationBackend {
  int failWithTransientCount = 0;
  bool failWithPermissionDenied = false;
  int attempts = 0;

  @override
  Future<RegistrationOutcome> registerDeviceTransactional({
    required String eventId,
    String? raceId,
    required DiscoveredDeviceInfo device,
    required TrackDeviceRole role,
    required String actorUserId,
    String? operatorName,
    required EventDeviceRolePolicy policy,
  }) async {
    attempts++;
    if (failWithPermissionDenied) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'Missing or insufficient permissions.',
      );
    }
    if (failWithTransientCount > 0) {
      failWithTransientCount--;
      throw const SocketException('Temporary network outage');
    }
    return super.registerDeviceTransactional(
      eventId: eventId,
      raceId: raceId,
      device: device,
      role: role,
      actorUserId: actorUserId,
      operatorName: operatorName,
      policy: policy,
    );
  }
}

void main() {
  group('Device Registration Lifecycle, Auth Ownership & Retry Tests', () {
    const device = DiscoveredDeviceInfo(
      deviceId: 'dev_01',
      deviceName: 'Pixel 8',
      deviceModel: 'Pixel 8',
      platform: 'android',
      osVersion: '14',
      appVersion: '1.0.0',
      batteryPercent: 90,
    );

    test('Authenticated user registers device idempotently without duplicates', () async {
      final service = DeviceRegistrationService(
        backend: InMemoryDeviceRegistrationBackend(),
        authUidProvider: () => 'uid_user_1',
        initialRetryDelay: const Duration(milliseconds: 1),
      );

      final first = await service.registerDevice(
        eventId: 'evt_100',
        device: device,
        role: TrackDeviceRole.finishLineCamera,
        actorUserId: 'uid_user_1',
      );
      expect(first.alreadyExisted, isFalse);
      expect(first.registration.registeredBy, 'uid_user_1');

      final second = await service.registerDevice(
        eventId: 'evt_100',
        device: device,
        role: TrackDeviceRole.finishLineCamera,
        actorUserId: 'uid_user_1',
      );
      expect(second.alreadyExisted, isTrue);

      final all = await service.fetchRegistrations('evt_100');
      expect(all.length, 1);
    });

    test('Rejects registration before authentication or with mismatched UID', () async {
      String? currentUid;
      final service = DeviceRegistrationService(
        backend: InMemoryDeviceRegistrationBackend(),
        authUidProvider: () => currentUid,
        initialRetryDelay: const Duration(milliseconds: 1),
      );

      expect(
        () => service.registerDevice(
          eventId: 'evt_100',
          device: device,
          role: TrackDeviceRole.finishLineCamera,
          actorUserId: 'uid_user_1',
        ),
        throwsA(isA<DeviceAuthorizationException>()),
      );

      currentUid = 'uid_user_1';
      expect(
        () => service.registerDevice(
          eventId: 'evt_100',
          device: device,
          role: TrackDeviceRole.finishLineCamera,
          actorUserId: 'uid_other_user',
        ),
        throwsA(isA<DeviceAuthorizationException>()),
      );
    });

    test('Retries transient network failures with backoff and succeeds', () async {
      final backend = _FlakyRegistrationBackend()..failWithTransientCount = 2;
      final service = DeviceRegistrationService(
        backend: backend,
        authUidProvider: () => 'uid_user_1',
        maxRetries: 3,
        initialRetryDelay: const Duration(milliseconds: 1),
      );

      final outcome = await service.registerDevice(
        eventId: 'evt_100',
        device: device,
        role: TrackDeviceRole.finishLineCamera,
        actorUserId: 'uid_user_1',
      );
      expect(outcome.alreadyExisted, isFalse);
      expect(backend.attempts, 3);
    });

    test('Does not retry on PERMISSION_DENIED', () async {
      final backend = _FlakyRegistrationBackend()..failWithPermissionDenied = true;
      final service = DeviceRegistrationService(
        backend: backend,
        authUidProvider: () => 'uid_user_1',
        maxRetries: 3,
        initialRetryDelay: const Duration(milliseconds: 1),
      );

      await expectLater(
        () => service.registerDevice(
          eventId: 'evt_100',
          device: device,
          role: TrackDeviceRole.finishLineCamera,
          actorUserId: 'uid_user_1',
        ),
        throwsA(isA<FirebaseException>()),
      );
      expect(backend.attempts, 1);
    });
  });
}
