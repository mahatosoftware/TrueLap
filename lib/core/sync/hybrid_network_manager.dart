import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

enum NetworkRoutingStrategy {
  autoWifiPreferred, // Use Wi-Fi if available; if not, use Internet (4G/5G)
  forceWifiOnly,      // Enforce local trackside Wi-Fi/Hotspot only
  forceInternetOnly,  // Enforce cellular mobile data (4G/5G) only
}

enum ActiveTransportChannel {
  localWifi,        // Direct local Wi-Fi / Local PTP Mesh (<1.5ms)
  cellularInternet, // Cellular Mobile Data (4G/5G) via Cloud Firestore Relay
  offline,          // Disconnected from all networks
}

class HybridNetworkManager with ChangeNotifier {
  final Connectivity _connectivity;
  NetworkRoutingStrategy _strategy;
  ActiveTransportChannel _activeChannel;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _isDisposed = false;

  // Track signal / failover metrics
  int _failoverCount = 0;
  DateTime _lastSwitchTime = DateTime.now();

  HybridNetworkManager({
    Connectivity? connectivity,
    NetworkRoutingStrategy initialStrategy = NetworkRoutingStrategy.autoWifiPreferred,
    ActiveTransportChannel initialChannel = ActiveTransportChannel.localWifi,
  })  : _connectivity = connectivity ?? Connectivity(),
        _strategy = initialStrategy,
        _activeChannel = initialChannel {
    _initConnectivityListener();
  }

  NetworkRoutingStrategy get strategy => _strategy;
  ActiveTransportChannel get activeChannel => _activeChannel;
  int get failoverCount => _failoverCount;
  DateTime get lastSwitchTime => _lastSwitchTime;

  bool get isWifiActive => _activeChannel == ActiveTransportChannel.localWifi;
  bool get isCellularActive => _activeChannel == ActiveTransportChannel.cellularInternet;
  bool get isOffline => _activeChannel == ActiveTransportChannel.offline;

  String get channelDisplayName {
    switch (_activeChannel) {
      case ActiveTransportChannel.localWifi:
        return 'Local Wi-Fi (Ultra-Low Latency)';
      case ActiveTransportChannel.cellularInternet:
        return '4G/5G Cellular Internet (Cloud Relay)';
      case ActiveTransportChannel.offline:
        return 'Offline / Local Hardware Clock';
    }
  }

  String get channelBadgeLabel {
    switch (_activeChannel) {
      case ActiveTransportChannel.localWifi:
        return 'WI-FI ACTIVE';
      case ActiveTransportChannel.cellularInternet:
        return '4G/5G ACTIVE';
      case ActiveTransportChannel.offline:
        return 'OFFLINE';
    }
  }

  Future<void> _initConnectivityListener() async {
    try {
      final initialResults = await _connectivity.checkConnectivity();
      _evaluateConnection(initialResults);

      _subscription = _connectivity.onConnectivityChanged.listen((results) {
        if (!_isDisposed) {
          _evaluateConnection(results);
        }
      });
    } catch (_) {
      // Graceful fallback for test environments or desktop headless
    }
  }

  /// Sets routing strategy (e.g. Auto Wi-Fi Preferred vs Force Internet)
  void setStrategy(NetworkRoutingStrategy strategy) {
    if (_strategy == strategy) return;
    _strategy = strategy;
    notifyListeners();
    // Re-evaluate immediately
    _connectivity.checkConnectivity().then((results) {
      if (!_isDisposed) _evaluateConnection(results);
    }).catchError((_) {});
  }

  /// Core logic: Evaluates results and applies "Wi-Fi first, fallback to Internet"
  void _evaluateConnection(List<ConnectivityResult> results) {
    final hasWifi = results.contains(ConnectivityResult.wifi);
    final hasCellular = results.contains(ConnectivityResult.mobile) ||
        results.contains(ConnectivityResult.ethernet);

    ActiveTransportChannel nextChannel;

    switch (_strategy) {
      case NetworkRoutingStrategy.autoWifiPreferred:
        if (hasWifi) {
          // Priority 1: Use Wi-Fi if available
          nextChannel = ActiveTransportChannel.localWifi;
        } else if (hasCellular) {
          // Priority 2: Failover to Cellular Internet if Wi-Fi not available
          nextChannel = ActiveTransportChannel.cellularInternet;
        } else {
          nextChannel = ActiveTransportChannel.offline;
        }
        break;

      case NetworkRoutingStrategy.forceWifiOnly:
        nextChannel = hasWifi ? ActiveTransportChannel.localWifi : ActiveTransportChannel.offline;
        break;

      case NetworkRoutingStrategy.forceInternetOnly:
        nextChannel = hasCellular
            ? ActiveTransportChannel.cellularInternet
            : (hasWifi ? ActiveTransportChannel.cellularInternet : ActiveTransportChannel.offline);
        break;
    }

    if (nextChannel != _activeChannel) {
      _activeChannel = nextChannel;
      _failoverCount++;
      _lastSwitchTime = DateTime.now();
      notifyListeners();
    }
  }

  /// Manually force a channel update (useful for automated testing and manual overrides)
  void manualOverrideChannel(ActiveTransportChannel channel) {
    if (_activeChannel == channel) return;
    _activeChannel = channel;
    _failoverCount++;
    _lastSwitchTime = DateTime.now();
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _subscription?.cancel();
    super.dispose();
  }
}
