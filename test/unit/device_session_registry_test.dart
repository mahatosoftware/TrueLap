import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/sync/device_session_registry.dart';
import 'package:truelap/core/sync/hybrid_network_manager.dart';

void main() {
  group('DeviceSessionRegistry & Real-Time Sync Engine Tests', () {
    late DeviceSessionRegistry registry;

    setUp(() {
      registry = DeviceSessionRegistry();
      registry.clearAllDevices();
      registry.setSessionPin('482910');
    });

    test('Validates session PIN and registers device with PTP clock sync', () async {
      final device = await registry.joinDeviceSession(
        pin: '482910',
        role: 'STARTER_DEVICE',
        deviceName: 'Starter Phone Pixel 8 Pro',
        transport: ActiveTransportChannel.localWifi,
      );

      expect(device.deviceName, equals('Starter Phone Pixel 8 Pro'));
      expect(device.role, equals('STARTER_DEVICE'));
      expect(device.isSyncLocked, isTrue);
      expect(device.uncertaintyMillis, lessThanOrEqualTo(1.5));
      expect(registry.devices.length, equals(1));
    });

    test('Rejects invalid session PIN', () async {
      expect(
        () => registry.joinDeviceSession(
          pin: '999999', // Invalid PIN
          role: 'FINISH_CAMERA',
        ),
        throwsArgumentError,
      );
    });

    test('Tracks multiple trackside devices across stadium and activates allDevicesReady', () async {
      // 1. Starter at 400m curve joins over 4G/5G
      await registry.joinDeviceSession(
        pin: '482910',
        role: 'STARTER_DEVICE',
        deviceName: 'Starter Phone (400m Mark)',
        transport: ActiveTransportChannel.cellularInternet,
      );

      // 2. Finish Camera at finish line joins over Wi-Fi
      await registry.joinDeviceSession(
        pin: '482910',
        role: 'FINISH_CAMERA',
        deviceName: 'Finish Line High-Speed Camera',
        transport: ActiveTransportChannel.localWifi,
      );

      // 3. Scoreboard TV joins
      await registry.joinDeviceSession(
        pin: '482910',
        role: 'PUBLIC_SCOREBOARD',
        deviceName: 'Stadium TV Scoreboard',
        transport: ActiveTransportChannel.localWifi,
      );

      expect(registry.devices.length, equals(3));
      expect(registry.allDevicesReady, isTrue);

      // Device Hub listeners receive real-time updates
      expect(registry.devices.any((d) => d.role == 'STARTER_DEVICE'), isTrue);
      expect(registry.devices.any((d) => d.role == 'FINISH_CAMERA'), isTrue);
    });
  });
}
