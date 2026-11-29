import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/services/device_registration_service.dart';
import 'package:truelap/features/devices/device_hub_screen.dart';

DiscoveredDeviceInfo _makeDevice(String id, String name, {String model = 'Test Phone'}) {
  return DiscoveredDeviceInfo(
    deviceId: id,
    deviceName: name,
    deviceModel: model,
    platform: 'android',
    osVersion: 'Android 14',
    appVersion: '1.0.0-PROD',
  );
}

void main() {
  group('Device Registration & Role Management - All 12 Edge Cases', () {
    late InMemoryDeviceRegistrationBackend backend;
    late DeviceRegistrationService service;

    setUp(() {
      backend = InMemoryDeviceRegistrationBackend();
      service = DeviceRegistrationService(backend: backend);
    });

    test('1. First device registers as Starter successfully', () async {
      final res = await service.registerDevice(
        eventId: 'evt_1',
        raceId: 'race_100m',
        device: _makeDevice('dev_1', 'Samsung Tab A'),
        role: TrackDeviceRole.starterDevice,
        actorUserId: 'admin_1',
        operatorName: 'Starter A',
      );
      expect(res.alreadyExisted, isFalse);
      expect(res.registration.role, TrackDeviceRole.starterDevice);
      expect(res.registration.status, DeviceRegistrationStatus.active);
    });

    test('2. Second device attempts to register as Starter - rejected with exact message', () async {
      await service.registerDevice(
        eventId: 'evt_1',
        raceId: 'race_100m',
        device: _makeDevice('dev_1', 'Samsung Tab A'),
        role: TrackDeviceRole.starterDevice,
        actorUserId: 'admin_1',
      );

      await expectLater(
        () => service.registerDevice(
          eventId: 'evt_1',
          raceId: 'race_100m',
          device: _makeDevice('dev_2', 'Pixel 8'),
          role: TrackDeviceRole.starterDevice,
          actorUserId: 'user_2',
        ),
        throwsA(
          isA<StarterAlreadyAssignedException>().having(
            (e) => e.message,
            'message',
            'A Starter Device is already assigned to this race. Only one Starter Device is allowed. Contact the race administrator to replace the existing device.',
          ),
        ),
      );
    });

    test('3. Administrator replaces the Starter Device - successful & previous deactivated', () async {
      await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_1', 'Old Starter'),
        role: TrackDeviceRole.starterDevice,
        actorUserId: 'admin_1',
      );

      final replaced = await service.replaceStarterDevice(
        eventId: 'evt_1',
        newDevice: _makeDevice('dev_2', 'New Starter'),
        actorUserId: 'admin_1',
        isAuthorizedAdmin: true,
        operatorName: 'Chief Starter',
      );

      expect(replaced.deviceId, 'dev_2');
      expect(replaced.status, DeviceRegistrationStatus.active);

      final all = await service.fetchRegistrations('evt_1');
      final oldReg = all.firstWhere((r) => r.deviceId == 'dev_1');
      expect(oldReg.status, DeviceRegistrationStatus.replaced);
    });

    test('4. Two devices attempt simultaneous Starter registration - only one succeeds', () async {
      int successes = 0;
      int rejections = 0;

      await Future.wait([
        service
            .registerDevice(
              eventId: 'evt_1',
              device: _makeDevice('dev_a', 'Phone A'),
              role: TrackDeviceRole.starterDevice,
              actorUserId: 'u_a',
            )
            .then((_) {
          successes++;
        }).catchError((e) {
          if (e is StarterAlreadyAssignedException) rejections++;
        }),
        service
            .registerDevice(
              eventId: 'evt_1',
              device: _makeDevice('dev_b', 'Phone B'),
              role: TrackDeviceRole.starterDevice,
              actorUserId: 'u_b',
            )
            .then((_) {
          successes++;
        }).catchError((e) {
          if (e is StarterAlreadyAssignedException) rejections++;
        }),
      ]);

      expect(successes, 1);
      expect(rejections, 1);
    });

    test('5. Same device attempts duplicate registration - existing registration retrieved', () async {
      final first = await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_1', 'Pixel 8'),
        role: TrackDeviceRole.finishLineCamera,
        actorUserId: 'u_1',
      );
      final second = await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_1', 'Pixel 8'),
        role: TrackDeviceRole.finishLineCamera,
        actorUserId: 'u_1',
      );

      expect(first.alreadyExisted, isFalse);
      expect(second.alreadyExisted, isTrue);
      expect(second.registration.id, first.registration.id);
    });

    test('6. Device attempts to change its role without authorization - rejected', () async {
      await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_1', 'Scoreboard TV'),
        role: TrackDeviceRole.scoreboard,
        actorUserId: 'u_1',
      );

      await expectLater(
        () => service.changeDeviceRole(
          eventId: 'evt_1',
          deviceId: 'dev_1',
          newRole: TrackDeviceRole.starterDevice,
          actorUserId: 'u_1',
          isAuthorizedAdmin: false,
        ),
        throwsA(isA<DeviceAuthorizationException>()),
      );
    });

    test('7. Starter Device goes offline - its assignment remains reserved', () async {
      await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_1', 'Starter Phone'),
        role: TrackDeviceRole.starterDevice,
        actorUserId: 'admin_1',
      );

      final disconnected = await service.disconnectDevice(
        eventId: 'evt_1',
        deviceId: 'dev_1',
        actorUserId: 'admin_1',
        isAuthorizedAdmin: true,
      );
      expect(disconnected.status, DeviceRegistrationStatus.offline);

      await expectLater(
        () => service.registerDevice(
          eventId: 'evt_1',
          device: _makeDevice('dev_2', 'Second Phone'),
          role: TrackDeviceRole.starterDevice,
          actorUserId: 'u_2',
        ),
        throwsA(isA<StarterAlreadyAssignedException>()),
      );
    });

    test('8. Offline Starter Device is replaced by an authorized administrator', () async {
      await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_1', 'Offline Starter'),
        role: TrackDeviceRole.starterDevice,
        actorUserId: 'admin_1',
      );
      await service.disconnectDevice(
        eventId: 'evt_1',
        deviceId: 'dev_1',
        actorUserId: 'admin_1',
        isAuthorizedAdmin: true,
      );

      final replacement = await service.replaceStarterDevice(
        eventId: 'evt_1',
        newDevice: _makeDevice('dev_2', 'Backup Starter'),
        actorUserId: 'admin_1',
        isAuthorizedAdmin: true,
      );
      expect(replacement.deviceId, 'dev_2');
      expect(replacement.status, DeviceRegistrationStatus.active);
    });

    test('9. Device is removed and a new Starter Device is registered', () async {
      await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_1', 'Starter 1'),
        role: TrackDeviceRole.starterDevice,
        actorUserId: 'admin_1',
      );
      await service.removeRegistration(
        eventId: 'evt_1',
        deviceId: 'dev_1',
        actorUserId: 'admin_1',
        isAuthorizedAdmin: true,
      );

      final nextStarter = await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_2', 'Starter 2'),
        role: TrackDeviceRole.starterDevice,
        actorUserId: 'admin_1',
      );
      expect(nextStarter.registration.deviceId, 'dev_2');
    });

    test('10. Device is registered for one event and attempts to join another event', () async {
      await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_1', 'Pixel 8'),
        role: TrackDeviceRole.finishLineCamera,
        actorUserId: 'u_1',
      );

      await expectLater(
        () => service.registerDevice(
          eventId: 'evt_2',
          device: _makeDevice('dev_1', 'Pixel 8'),
          role: TrackDeviceRole.finishLineCamera,
          actorUserId: 'u_1',
        ),
        throwsA(isA<DeviceAlreadyActiveInAnotherEventException>()),
      );
    });

    test('11. Network failure during registration - no partial or inconsistent registration', () async {
      backend.simulateNetworkFailure = true;

      await expectLater(
        () => service.registerDevice(
          eventId: 'evt_1',
          device: _makeDevice('dev_1', 'Starter Phone'),
          role: TrackDeviceRole.starterDevice,
          actorUserId: 'admin_1',
        ),
        throwsA(isA<DeviceRegistrationException>()),
      );

      backend.simulateNetworkFailure = false;
      final list = await service.fetchRegistrations('evt_1');
      expect(list, isEmpty);

      // Starter slot must still be free after failed registration
      final ok = await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_2', 'Valid Starter'),
        role: TrackDeviceRole.starterDevice,
        actorUserId: 'admin_1',
      );
      expect(ok.registration.deviceId, 'dev_2');
    });

    test('12. Application restarts - registration and role assignment persist correctly', () async {
      await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_1', 'Starter Tab'),
        role: TrackDeviceRole.starterDevice,
        actorUserId: 'admin_1',
      );

      // Simulate app restart with a new service instance reading from same backend
      final restartedService = DeviceRegistrationService(backend: backend);
      final persisted = await restartedService.fetchRegistrations('evt_1');
      expect(persisted.length, 1);
      expect(persisted.first.deviceId, 'dev_1');
      expect(persisted.first.role, TrackDeviceRole.starterDevice);
    });

    test('13. App reinstall - if device ID changes, registration is migrated and presence accurately shown', () async {
      // Step 1: Device initially registered before reinstall
      await service.registerDevice(
        eventId: 'evt_1',
        device: _makeDevice('dev_old_install', 'Pixel 8 Pro'),
        role: TrackDeviceRole.starterDevice,
        actorUserId: 'user_ravi_01',
        operatorName: 'Coach Ravi',
      );

      var list = await service.fetchRegistrations('evt_1');
      expect(list.length, 1);
      expect(list.first.deviceId, 'dev_old_install');
      expect(list.first.status, DeviceRegistrationStatus.active);

      // Step 2: User reinstalls app -> gets brand new device ID
      final reinstalledDevice = _makeDevice('dev_new_install_after_wipe', 'Pixel 8 Pro');

      // Reconcile reinstalled device
      final migrated = await service.reconcileReinstalledDevice(
        eventId: 'evt_1',
        currentDevice: reinstalledDevice,
        actorUserId: 'user_ravi_01',
        operatorName: 'Coach Ravi',
      );

      expect(migrated, isNotNull);
      expect(migrated!.deviceId, 'dev_new_install_after_wipe');
      expect(migrated.role, TrackDeviceRole.starterDevice);
      expect(migrated.status, DeviceRegistrationStatus.active);

      // Verify the old device ID document was removed and replaced cleanly
      list = await service.fetchRegistrations('evt_1');
      expect(list.length, 1);
      expect(list.first.deviceId, 'dev_new_install_after_wipe');
      expect(list.any((r) => r.deviceId == 'dev_old_install'), isFalse);

      // Step 3: Starter lock is transferred so new install can operate and send heartbeats
      await service.sendHeartbeat(
        eventId: 'evt_1',
        deviceId: 'dev_new_install_after_wipe',
        batteryPercent: 88,
      );
      final refreshed = await service.fetchRegistrations('evt_1');
      expect(refreshed.first.batteryPercent, 88);
      expect(refreshed.first.healthAt(DateTime.now()), DeviceHealthState.online);
    });

    test('Heartbeat timeout detects stale offline devices accurately', () {
      final stale = DeviceRegistration(
        id: 'evt_1_dev_1',
        deviceId: 'dev_1',
        deviceName: 'Camera 1',
        deviceModel: 'Pixel 8',
        platform: 'android',
        osVersion: '14',
        appVersion: '1.0.0',
        eventId: 'evt_1',
        role: TrackDeviceRole.finishLineCamera,
        status: DeviceRegistrationStatus.active,
        registeredBy: 'u_1',
        registeredAt: DateTime(2026, 11, 28, 10, 0, 0),
        lastHeartbeatAt: DateTime(2026, 11, 28, 10, 0, 0),
        updatedAt: DateTime(2026, 11, 28, 10, 0, 0),
      );

      expect(stale.healthAt(DateTime(2026, 11, 28, 10, 0, 10)), DeviceHealthState.online);
      expect(stale.healthAt(DateTime(2026, 11, 28, 10, 2, 0)), DeviceHealthState.offline);
    });
  });

  group('Redesigned DeviceHubScreen Dashboard Widget Tests', () {
    testWidgets('Displays summary cards, starter spotlight, and 5-role registration flow', (tester) async {
      tester.view.physicalSize = const Size(1200, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final regService = DeviceRegistrationService(backend: InMemoryDeviceRegistrationBackend());

      await tester.pumpWidget(
        MaterialApp(
          home: DeviceHubScreen(
            sessionPin: '482910',
            eventId: 'evt_ui_test',
            registrationService: regService,
            currentUserName: 'Coach Ravi',
            onProceedToStarter: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DEVICE SUMMARY'), findsOneWidget);
      expect(find.text('Starter Device Not Assigned'), findsOneWidget);
      expect(find.byKey(const Key('btn_register_starter')), findsOneWidget);

      // Tap Register Starter -> opens Step 1-3 workflow with 5 role cards
      await tester.tap(find.byKey(const Key('btn_register_starter')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('role_card_starterDevice')), findsOneWidget);
      expect(find.byKey(const Key('role_card_finishLineCamera')), findsOneWidget);
      expect(find.byKey(const Key('role_card_chiefJudgeTablet')), findsOneWidget);
      expect(find.byKey(const Key('role_card_console')), findsOneWidget);
      expect(find.byKey(const Key('role_card_scoreboard')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_confirm_register_device')));
      await tester.pumpAndSettle();

      expect(find.text('ASSIGNED STARTER DEVICE (SINGLETON)'), findsOneWidget);
      expect(find.byKey(const Key('btn_replace_starter')), findsOneWidget);
    });
  });
}
