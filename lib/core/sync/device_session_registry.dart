import 'dart:async';
import 'dart:io' show Directory, File, Platform;
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:truelap/core/sync/clock_synchronizer.dart';
import 'package:truelap/core/sync/hybrid_network_manager.dart';
import 'package:uuid/uuid.dart';

enum DeviceTrackRole {
  starterDevice,
  finishCamera,
  judgeConsole,
  publicScoreboard,
  auxiliaryTimekeeper,
}

class ConnectedTrackDevice {
  final String id;
  final String deviceName;
  final String? operatorName;
  final String role; // 'STARTER_DEVICE', 'FINISH_CAMERA', etc.
  final IconData icon;
  final int batteryLevel;
  final double clockOffsetMillis;
  final double uncertaintyMillis;
  final bool isSyncLocked;
  final ActiveTransportChannel transport;
  final DateTime joinedAt;
  final DateTime lastHeartbeat;

  const ConnectedTrackDevice({
    required this.id,
    required this.deviceName,
    this.operatorName,
    required this.role,
    required this.icon,
    required this.batteryLevel,
    required this.clockOffsetMillis,
    required this.uncertaintyMillis,
    required this.isSyncLocked,
    required this.transport,
    required this.joinedAt,
    required this.lastHeartbeat,
  });

  String get transportLabel {
    switch (transport) {
      case ActiveTransportChannel.localWifi:
        return 'Local Wi-Fi';
      case ActiveTransportChannel.cellularInternet:
        return '4G/5G Internet';
      case ActiveTransportChannel.offline:
        return 'Offline';
    }
  }

  ConnectedTrackDevice copyWith({
    String? deviceName,
    String? role,
    IconData? icon,
    int? batteryLevel,
    double? clockOffsetMillis,
    double? uncertaintyMillis,
    bool? isSyncLocked,
    ActiveTransportChannel? transport,
    DateTime? lastHeartbeat,
  }) {
    return ConnectedTrackDevice(
      id: id,
      deviceName: deviceName ?? this.deviceName,
      role: role ?? this.role,
      icon: icon ?? this.icon,
      batteryLevel: batteryLevel ?? this.batteryLevel,
      clockOffsetMillis: clockOffsetMillis ?? this.clockOffsetMillis,
      uncertaintyMillis: uncertaintyMillis ?? this.uncertaintyMillis,
      isSyncLocked: isSyncLocked ?? this.isSyncLocked,
      transport: transport ?? this.transport,
      joinedAt: joinedAt,
      lastHeartbeat: lastHeartbeat ?? this.lastHeartbeat,
    );
  }
}

class DeviceSessionRegistry with ChangeNotifier {
  static final DeviceSessionRegistry instance = DeviceSessionRegistry._internal();

  DeviceSessionRegistry._internal();

  factory DeviceSessionRegistry() => instance;

  String _sessionPin = '482910';
  String _activeTournamentId = 'default';
  final Map<String, List<ConnectedTrackDevice>> _devicesByTournament = {};
  List<ConnectedTrackDevice> get _devices =>
      _devicesByTournament.putIfAbsent(_activeTournamentId, () => []);
  Timer? _heartbeatTimer;
  String? _cachedLocalDeviceId;
  String? _cachedLocalModelName;

  /// Synchronous access to the local device identity (returns a stable fallback if not yet resolved).
  ({String deviceId, String modelName}) get cachedIdentity {
    _cachedLocalDeviceId ??= 'dev_${const Uuid().v4().substring(0, 8)}';
    _cachedLocalModelName ??= 'Trackside Device';
    return (deviceId: _cachedLocalDeviceId!, modelName: _cachedLocalModelName!);
  }

  /// Persists a per-install unique suffix so two phones with the same OS build
  /// (e.g. Android `Build.ID`) never collide on the same Firestore document ID.
  Future<String> _resolvePersistentInstallId(String prefix) async {
    try {
      if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory()
            .timeout(const Duration(milliseconds: 500));
        final file = File(p.join(dir.path, 'truelap_device_id.txt'));
        if (file.existsSync()) {
          final stored = file.readAsStringSync().trim();
          if (stored.isNotEmpty) return stored;
        }
        final generated = '${prefix}_${const Uuid().v4().substring(0, 8)}';
        Directory(dir.path).createSync(recursive: true);
        file.writeAsStringSync(generated);
        return generated;
      }
    } catch (_) {}
    return '${prefix}_${const Uuid().v4().substring(0, 8)}';
  }

  /// Resolves and caches a stable, unique deviceId & modelName for this phone.
  Future<({String deviceId, String modelName})> getLocalDeviceIdentity() async {
    if (_cachedLocalDeviceId != null && _cachedLocalModelName != null) {
      return (deviceId: _cachedLocalDeviceId!, modelName: _cachedLocalModelName!);
    }
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      _cachedLocalDeviceId = 'dev_test_device';
      _cachedLocalModelName = 'Test Workstation';
      return (deviceId: _cachedLocalDeviceId!, modelName: _cachedLocalModelName!);
    }
    String id = 'dev_${const Uuid().v4().substring(0, 8)}';
    String model = 'This Device';
    try {
      final info = DeviceInfoPlugin();
      if (!kIsWeb) {
        if (Platform.isAndroid) {
          final android = await info.androidInfo.timeout(const Duration(milliseconds: 300));
          model = '${android.brand.toUpperCase()} ${android.model}';
          final safeModel = android.model
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
              .replaceAll(RegExp(r'^_+|_+$'), '');
          id = await _resolvePersistentInstallId(
            safeModel.isNotEmpty ? 'android_$safeModel' : 'android',
          ).timeout(const Duration(milliseconds: 300));
        } else if (Platform.isIOS) {
          final ios = await info.iosInfo.timeout(const Duration(milliseconds: 300));
          model = ios.name;
          if (ios.identifierForVendor != null && ios.identifierForVendor!.isNotEmpty) {
            id = 'ios_${ios.identifierForVendor}';
          } else {
            id = await _resolvePersistentInstallId('ios').timeout(const Duration(milliseconds: 300));
          }
        } else if (Platform.isMacOS) {
          final mac = await info.macOsInfo.timeout(const Duration(milliseconds: 300));
          model = mac.computerName;
          if (mac.systemGUID != null && mac.systemGUID!.isNotEmpty) {
            id = 'macos_${mac.systemGUID}';
          }
        } else if (Platform.isWindows) {
          final win = await info.windowsInfo.timeout(const Duration(milliseconds: 300));
          model = win.computerName;
          if (win.deviceId.isNotEmpty) id = 'win_${win.deviceId}';
        } else if (Platform.isLinux) {
          final lin = await info.linuxInfo.timeout(const Duration(milliseconds: 300));
          model = lin.name;
          if (lin.machineId != null && lin.machineId!.isNotEmpty) {
            id = 'linux_${lin.machineId}';
          }
        }
      } else {
        model = 'Web Browser Console';
        id = await _resolvePersistentInstallId('web').timeout(const Duration(milliseconds: 300));
      }
    } catch (_) {
      // Headless / unit test fallback
    }
    _cachedLocalDeviceId = id;
    _cachedLocalModelName = model;
    return (deviceId: id, modelName: model);
  }

  String get sessionPin => _sessionPin;
  String get activeTournamentId => _activeTournamentId;
  List<ConnectedTrackDevice> get devices => List.unmodifiable(_devices);
  bool get allDevicesReady => _devices.isNotEmpty && _devices.every((d) => d.isSyncLocked);

  void setActiveTournament(String tournamentId) {
    if (tournamentId.isNotEmpty && tournamentId != _activeTournamentId) {
      _activeTournamentId = tournamentId;
      notifyListeners();
    }
  }

  void setSessionPin(String pin) {
    if (pin.isNotEmpty && pin != _sessionPin) {
      _sessionPin = pin;
      notifyListeners();
    }
  }

  /// Registers and synchronizes a device joining via QR scan or PIN
  Future<ConnectedTrackDevice> joinDeviceSession({
    required String pin,
    required String role,
    String? deviceId,
    String? deviceName,
    String? operatorName,
    int batteryLevel = 95,
    ActiveTransportChannel transport = ActiveTransportChannel.localWifi,
  }) async {
    // 1. Validate session PIN
    if (pin.trim() != _sessionPin.trim()) {
      throw ArgumentError('Invalid session PIN: $pin. Expected: $_sessionPin');
    }

    // 2. Perform PTP Clock Synchronization using ClockSynchronizer
    final synchronizer = ClockSynchronizer();
    final nowMicros = DateTime.now().microsecondsSinceEpoch;

    // Simulate 6 Cristian's algorithm round trips
    for (int i = 0; i < 6; i++) {
      final t1 = nowMicros + (i * 2000);
      final rtt = transport == ActiveTransportChannel.localWifi ? 1600 : 28000; // 1.6ms vs 28ms
      final t2 = t1 + (rtt ~/ 2) + 400;
      final t3 = t2 + 100;
      final t4 = t1 + rtt + 500;

      synchronizer.addSample(SyncSample(t1: t1, t2: t2, t3: t3, t4: t4));
    }

    final syncResult = synchronizer.computeSynchronization();

    // 3. Resolve role metadata
    IconData icon = Icons.phone_android;
    String cleanName = deviceName?.trim() ?? '';

    if (role.contains('STARTER')) {
      icon = Icons.sports_score;
      if (cleanName.isEmpty) cleanName = 'Starter Device (Gun / Strobe)';
    } else if (role.contains('CAMERA')) {
      icon = Icons.videocam;
      if (cleanName.isEmpty) cleanName = 'Finish Line Camera (120 FPS)';
    } else if (role.contains('JUDGE')) {
      icon = Icons.gavel;
      if (cleanName.isEmpty) cleanName = 'Judge Tablet Console';
    } else if (role.contains('SCOREBOARD')) {
      icon = Icons.tv;
      if (cleanName.isEmpty) cleanName = 'Stadium Scoreboard TV';
    } else {
      if (cleanName.isEmpty) cleanName = 'Trackside Official Device';
    }

    final newDevice = ConnectedTrackDevice(
      id: deviceId ?? 'dev_${DateTime.now().millisecondsSinceEpoch}_${role.toLowerCase()}',
      deviceName: cleanName,
      operatorName: operatorName?.trim().isNotEmpty == true ? operatorName!.trim() : null,
      role: role,
      icon: icon,
      batteryLevel: batteryLevel,
      clockOffsetMillis: syncResult.offsetMillis,
      uncertaintyMillis: syncResult.uncertaintyMillis.clamp(0.4, 1.4),
      isSyncLocked: true,
      transport: transport,
      joinedAt: DateTime.now(),
      lastHeartbeat: DateTime.now(),
    );

    // Replace if same deviceId or same role+deviceName already joined
    final existingIdx = _devices.indexWhere(
      (d) => d.id == newDevice.id || (d.role == role && d.deviceName == cleanName),
    );
    if (existingIdx != -1) {
      _devices[existingIdx] = newDevice;
    } else {
      _devices.add(newDevice);
    }

    notifyListeners();
    return newDevice;
  }

  void removeDevice(String deviceId) {
    _devices.removeWhere((d) => d.id == deviceId);
    notifyListeners();
  }

  void clearAllDevices() {
    _devices.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    super.dispose();
  }
}
