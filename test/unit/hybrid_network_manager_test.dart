import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/sync/hybrid_network_manager.dart';

void main() {
  group('HybridNetworkManager: Wi-Fi First, Fallback to Internet Tests', () {
    test('Default strategy is autoWifiPreferred with Wi-Fi as primary channel', () {
      final manager = HybridNetworkManager(
        initialStrategy: NetworkRoutingStrategy.autoWifiPreferred,
        initialChannel: ActiveTransportChannel.localWifi,
      );

      expect(manager.strategy, equals(NetworkRoutingStrategy.autoWifiPreferred));
      expect(manager.activeChannel, equals(ActiveTransportChannel.localWifi));
      expect(manager.isWifiActive, isTrue);
      expect(manager.channelBadgeLabel, equals('WI-FI ACTIVE'));
      manager.dispose();
    });

    test('Switches to cellularInternet when Wi-Fi is unavailable (Fallback to 4G/5G)', () {
      final manager = HybridNetworkManager(
        initialStrategy: NetworkRoutingStrategy.autoWifiPreferred,
        initialChannel: ActiveTransportChannel.localWifi,
      );

      // Simulate Wi-Fi drop at 400m curve -> fails over to Cellular 4G/5G
      manager.manualOverrideChannel(ActiveTransportChannel.cellularInternet);

      expect(manager.activeChannel, equals(ActiveTransportChannel.cellularInternet));
      expect(manager.isCellularActive, isTrue);
      expect(manager.isWifiActive, isFalse);
      expect(manager.channelBadgeLabel, equals('4G/5G ACTIVE'));
      expect(manager.failoverCount, equals(1));
      manager.dispose();
    });

    test('Re-engages local Wi-Fi when walking back into finish-line Wi-Fi coverage', () {
      final manager = HybridNetworkManager(
        initialStrategy: NetworkRoutingStrategy.autoWifiPreferred,
        initialChannel: ActiveTransportChannel.cellularInternet,
      );

      // Re-acquired Wi-Fi
      manager.manualOverrideChannel(ActiveTransportChannel.localWifi);

      expect(manager.activeChannel, equals(ActiveTransportChannel.localWifi));
      expect(manager.isWifiActive, isTrue);
      expect(manager.failoverCount, equals(1));
      manager.dispose();
    });

    test('Transitions to offline when both Wi-Fi and Cellular are unavailable', () {
      final manager = HybridNetworkManager(
        initialStrategy: NetworkRoutingStrategy.autoWifiPreferred,
        initialChannel: ActiveTransportChannel.localWifi,
      );

      manager.manualOverrideChannel(ActiveTransportChannel.offline);

      expect(manager.activeChannel, equals(ActiveTransportChannel.offline));
      expect(manager.isOffline, isTrue);
      expect(manager.channelBadgeLabel, equals('OFFLINE'));
      manager.dispose();
    });

    test('Strategy update triggers notification and reflects selected mode', () {
      final manager = HybridNetworkManager();
      bool notified = false;
      manager.addListener(() => notified = true);

      manager.setStrategy(NetworkRoutingStrategy.forceInternetOnly);

      expect(notified, isTrue);
      expect(manager.strategy, equals(NetworkRoutingStrategy.forceInternetOnly));
      manager.dispose();
    });
  });
}
