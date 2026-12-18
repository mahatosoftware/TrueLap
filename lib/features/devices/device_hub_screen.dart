import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/device_registration_service.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/sync/device_session_registry.dart';
import 'package:truelap/core/sync/hybrid_network_manager.dart';
import 'package:truelap/core/theme/app_theme.dart';
import 'package:truelap/features/devices/qr_scanner_dialog.dart';
import 'package:truelap/features/devices/widgets/device_hub_components.dart';

enum DeviceConnectionType {
  cellularInternet, // 4G / 5G Mobile Data (for 400m, 800m, cross-stadium distances)
  localWifi, // Local Wi-Fi Router
  gpsSatellite, // Outdoor GPS hardware clock sync
}

class DeviceNode {
  final String id;
  final String title;
  final String? operatorName;
  final String role;
  final IconData icon;
  final int battery;
  final double syncErrorMs;
  final bool isReady;
  final bool isHost;
  final DeviceConnectionType connectionType;

  const DeviceNode({
    required this.id,
    required this.title,
    this.operatorName,
    required this.role,
    required this.icon,
    required this.battery,
    required this.syncErrorMs,
    required this.isReady,
    this.isHost = false,
    this.connectionType = DeviceConnectionType.cellularInternet,
  });

  String get roleLabel {
    final r = role.toUpperCase();
    if (r.contains('STARTER')) return 'Starter Device';
    if (r.contains('CAMERA') || r.contains('FINISH')) return 'Finish Line Camera';
    if (r.contains('SCOREBOARD')) return 'Scoreboard';
    if (r.contains('JUDGE') || r.contains('REFEREE')) return 'Chief Judge Tablet';
    if (r.contains('CONSOLE') || r.contains('CONTROLLER')) return 'Console';
    return role;
  }

  String get connectionLabel {
    switch (connectionType) {
      case DeviceConnectionType.cellularInternet:
        return '4G/5G Internet';
      case DeviceConnectionType.localWifi:
        return 'Local Wi-Fi';
      case DeviceConnectionType.gpsSatellite:
        return 'GPS Satellite';
    }
  }
}

class DeviceHubScreen extends StatefulWidget {
  final String sessionPin;
  final VoidCallback onProceedToStarter;
  final List<DeviceNode>? initialDevices;
  final String? eventId;
  final String? raceId;
  final FirestoreService? firestoreService;
  final DeviceRegistrationService? registrationService;
  final String? currentUserName;
  final String currentUserId;
  final bool isAuthorizedAdmin;

  const DeviceHubScreen({
    super.key,
    this.sessionPin = '482910',
    required this.onProceedToStarter,
    this.initialDevices,
    this.eventId,
    this.raceId,
    this.firestoreService,
    this.registrationService,
    this.currentUserName,
    this.currentUserId = 'user_director_01',
    this.isAuthorizedAdmin = true,
  });

  @override
  State<DeviceHubScreen> createState() => _DeviceHubScreenState();
}

class _DeviceHubScreenState extends State<DeviceHubScreen> {
  late final HybridNetworkManager _networkManager;
  late final DeviceRegistrationService _registrationService;
  late final List<DeviceNode> _manualLegacyDevices;

  StreamSubscription<List<DeviceRegistration>>? _regSub;
  Timer? _heartbeatTimer;
  Timer? _healthTickTimer;

  DiscoveredDeviceInfo? _discoveredDevice;
  List<DeviceRegistration> _registrations = [];
  bool _isRegistering = false;
  String? _registrationError;

  String get _effectiveUserId {
    if (widget.currentUserId != 'user_director_01' &&
        widget.currentUserId.trim().isNotEmpty) {
      return widget.currentUserId;
    }
    if (Firebase.apps.isNotEmpty) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && uid.isNotEmpty) return uid;
    }
    return widget.currentUserId;
  }

  String get _effectiveEventId =>
      (widget.eventId != null && widget.eventId!.isNotEmpty) ? widget.eventId! : 'evt_default_session';

  @override
  void initState() {
    super.initState();
    _networkManager = HybridNetworkManager();
    _networkManager.addListener(_onUpdate);
    DeviceSessionRegistry.instance.addListener(_onUpdate);

    _registrationService = widget.registrationService ?? DeviceRegistrationService();
    _manualLegacyDevices = List<DeviceNode>.from(widget.initialDevices ?? []);

    _regSub = _registrationService.streamRegistrations(_effectiveEventId).listen(
      (regs) {
        if (mounted) {
          setState(() {
            _registrations = regs;
            _registrationError = null;
          });
        }
      },
      onError: (e) {
        if (mounted) {
          setState(() => _registrationError = 'Registration sync error: $e');
        }
      },
    );

    _discoverLocalDevice();

    _heartbeatTimer = Timer.periodic(DeviceHeartbeatConfig.heartbeatInterval, (_) => _sendLocalHeartbeat());
    _healthTickTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) setState(() {});
    });
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _regSub?.cancel();
    _heartbeatTimer?.cancel();
    _healthTickTimer?.cancel();
    _networkManager.removeListener(_onUpdate);
    _networkManager.dispose();
    DeviceSessionRegistry.instance.removeListener(_onUpdate);
    super.dispose();
  }

  Future<void> _discoverLocalDevice() async {
    final info = await _registrationService.discoverCurrentDevice();
    if (mounted) {
      setState(() => _discoveredDevice = info);
    }
    try {
      await _registrationService.reconcileReinstalledDevice(
        eventId: _effectiveEventId,
        currentDevice: info,
        actorUserId: _effectiveUserId,
        operatorName: widget.currentUserName,
      );
    } catch (_) {}
    await _sendLocalHeartbeat();
  }

  Future<void> _sendLocalHeartbeat() async {
    final dev = _discoveredDevice;
    if (dev == null) return;
    final isExplicitlyInactive = _registrations.any(
      (r) => r.deviceId == dev.deviceId && (r.status == DeviceRegistrationStatus.removed || r.status == DeviceRegistrationStatus.replaced),
    );
    if (isExplicitlyInactive) return;
    try {
      await _registrationService.sendHeartbeat(
        eventId: _effectiveEventId,
        deviceId: dev.deviceId,
        batteryPercent: dev.batteryPercent,
      );
    } catch (_) {}
  }

  DeviceRegistration? get _activeStarter {
    final starters = _registrations
        .where((r) => r.role == TrackDeviceRole.starterDevice && r.status.isOccupyingRole)
        .toList();
    return starters.isEmpty ? null : starters.first;
  }

  Map<TrackDeviceRole, int> get _assignedRoleCounts {
    final map = <TrackDeviceRole, int>{};
    for (final r in _registrations) {
      if (r.status.isOccupyingRole) {
        map[r.role] = (map[r.role] ?? 0) + 1;
      }
    }
    return map;
  }

  int get _availableRolesCount {
    int count = 0;
    final counts = _assignedRoleCounts;
    for (final spec in DeviceRoleRegistry.allRoles) {
      final max = spec.maxAllowed(_registrationService.policy);
      if (max == null || (counts[spec.role] ?? 0) < max) {
        count++;
      }
    }
    return count;
  }

  List<DeviceRegistration> get _allDisplayRegistrations {
    final list = <DeviceRegistration>[..._registrations];
    // Include any legacy manual/initial DeviceNodes not already in _registrations
    for (final node in _manualLegacyDevices) {
      if (!list.any((r) => r.deviceId == node.id)) {
        list.add(_nodeToRegistration(node));
      }
    }
    return list;
  }

  DeviceRegistration _nodeToRegistration(DeviceNode node) {
    final now = DateTime.now();
    final r = node.role.toUpperCase();
    final role = r.contains('STARTER')
        ? TrackDeviceRole.starterDevice
        : r.contains('CAMERA') || r.contains('FINISH')
            ? TrackDeviceRole.finishLineCamera
            : r.contains('SCOREBOARD')
                ? TrackDeviceRole.scoreboard
                : r.contains('JUDGE') || r.contains('REFEREE')
                    ? TrackDeviceRole.chiefJudgeTablet
                    : TrackDeviceRole.console;
    return DeviceRegistration(
      id: '${_effectiveEventId}_${node.id}',
      deviceId: node.id,
      deviceName: node.title,
      deviceModel: node.title,
      operatorName: node.operatorName,
      platform: 'hardware',
      osVersion: '',
      appVersion: '1.0.0',
      eventId: _effectiveEventId,
      raceId: widget.raceId,
      role: role,
      status: node.isReady ? DeviceRegistrationStatus.active : DeviceRegistrationStatus.offline,
      registeredBy: _effectiveUserId,
      registeredAt: now,
      lastHeartbeatAt: now,
      updatedAt: now,
      batteryPercent: node.battery,
      syncUncertaintyMs: node.syncErrorMs,
    );
  }

  // --- STEP-BY-STEP REGISTRATION WORKFLOW SHEET ---
  void _openRegistrationWorkflow({TrackDeviceRole? preselectedRole}) {
    TrackDeviceRole? selectedRole = preselectedRole;
    final detectedName =
        _discoveredDevice?.deviceName ?? DeviceSessionRegistry.instance.cachedIdentity.modelName;
    final nameCtrl = TextEditingController(text: detectedName);
    if (_discoveredDevice == null) {
      _discoverLocalDevice().then((_) {
        if (mounted && _discoveredDevice != null && nameCtrl.text == detectedName) {
          nameCtrl.text = _discoveredDevice!.deviceName;
        }
      });
    }
    final operatorCtrl = TextEditingController(text: widget.currentUserName ?? '');
    bool submitting = false;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final theme = Theme.of(ctx);
          final colorScheme = theme.colorScheme;
          final isDark = theme.brightness == Brightness.dark;
          final dev = _discoveredDevice ??
              DiscoveredDeviceInfo(
                deviceId: DeviceSessionRegistry.instance.cachedIdentity.deviceId,
                deviceName: nameCtrl.text.trim(),
                deviceModel: 'Trackside Hardware',
                platform: 'device',
                osVersion: '',
                appVersion: '1.0.0-PROD',
              );

          final alreadyReg = _registrations
              .where((r) => r.deviceId == dev.deviceId && r.status.isOccupyingRole)
              .toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.85,
            maxChildSize: 0.95,
            builder: (_, scrollCtrl) => SingleChildScrollView(
              controller: scrollCtrl,
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 16,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Register Device to Race',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: colorScheme.onSurface),
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close, color: colorScheme.onSurfaceVariant),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // STEP 1: DISCOVER DEVICE
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? TrueLapColors.darkCard : colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colorScheme.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'STEP 1 • DISCOVER DEVICE',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: colorScheme.primary),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'ID: ${dev.deviceId} • ${dev.platform.toUpperCase()} ${dev.osVersion} • v${dev.appVersion}',
                          style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                        ),
                        if (alreadyReg.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Already registered as ${DeviceRoleRegistry.specFor(alreadyReg.first.role).displayName}.',
                            style: const TextStyle(fontSize: 12, color: TrueLapColors.amberWarning, fontWeight: FontWeight.bold),
                          ),
                        ],
                        const SizedBox(height: 10),
                        TextField(
                          key: const Key('input_reg_operator_name'),
                          controller: operatorCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Person / Official Name',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.person),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          key: const Key('input_reg_device_name'),
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Device Name',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.devices),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // STEP 2: SELECT ROLE
                  Text(
                    'STEP 2 • SELECT DEVICE ROLE (EXACTLY ONE)',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: colorScheme.primary),
                  ),
                  const SizedBox(height: 8),
                  DeviceRoleSelectorGrid(
                    selectedRole: selectedRole,
                    assignedCounts: _assignedRoleCounts,
                    policy: _registrationService.policy,
                    onSelectRole: (r) => setSheetState(() {
                      selectedRole = r;
                      errorMsg = null;
                    }),
                  ),

                  if (errorMsg != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: TrueLapColors.falseStartRed.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: TrueLapColors.falseStartRed),
                      ),
                      child: Text(
                        errorMsg!,
                        style: const TextStyle(color: TrueLapColors.falseStartRed, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),

                  // STEP 3: REGISTER DEVICE
                  ElevatedButton.icon(
                    key: const Key('btn_confirm_register_device'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: TrueLapColors.emeraldVerified,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: submitting
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.verified_user),
                    label: Text(
                      submitting ? 'REGISTERING WITH BACKEND...' : 'STEP 3 • CONFIRM & REGISTER DEVICE',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed: selectedRole == null || submitting
                        ? null
                        : () async {
                            setSheetState(() {
                              submitting = true;
                              errorMsg = null;
                            });
                            try {
                              final customDev = DiscoveredDeviceInfo(
                                deviceId: dev.deviceId,
                                deviceName: nameCtrl.text.trim().isEmpty ? dev.deviceName : nameCtrl.text.trim(),
                                deviceModel: dev.deviceModel,
                                platform: dev.platform,
                                osVersion: dev.osVersion,
                                appVersion: dev.appVersion,
                                batteryPercent: dev.batteryPercent,
                              );
                              final outcome = await _registrationService.registerDevice(
                                eventId: _effectiveEventId,
                                raceId: widget.raceId,
                                device: customDev,
                                role: selectedRole!,
                                actorUserId: _effectiveUserId,
                                operatorName: operatorCtrl.text.trim(),
                              );
                              if (widget.firestoreService != null) {
                                try {
                                  await widget.firestoreService!.upsertDeviceSession(
                                    _effectiveEventId,
                                    DeviceSession(
                                      deviceId: customDev.deviceId,
                                      modelName: customDev.deviceName,
                                      operatorName: operatorCtrl.text.trim().isEmpty
                                          ? null
                                          : operatorCtrl.text.trim(),
                                      role: selectedRole == TrackDeviceRole.starterDevice
                                          ? DeviceRole.starter
                                          : (selectedRole == TrackDeviceRole.scoreboard
                                              ? DeviceRole.scoreboard
                                              : DeviceRole.finishCamera),
                                      batteryLevel: customDev.batteryPercent.toDouble(),
                                      isReady: true,
                                      lastHeartbeat: DateTime.now(),
                                    ),
                                  );
                                } catch (_) {}
                              }
                              if (!ctx.mounted) return;
                              Navigator.pop(ctx);
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      outcome.alreadyExisted
                                          ? 'Retrieved existing registration (${DeviceRoleRegistry.specFor(outcome.registration.role).displayName}).'
                                          : 'Registered ${customDev.deviceName} as ${DeviceRoleRegistry.specFor(selectedRole!).displayName}!',
                                    ),
                                    backgroundColor: TrueLapColors.emeraldVerified,
                                  ),
                                );
                              }
                            } catch (e) {
                              setSheetState(() {
                                submitting = false;
                                errorMsg = e.toString();
                              });
                            }
                          },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // --- EXPLICIT STARTER REPLACEMENT WORKFLOW ---
  Future<void> _confirmReplaceStarter() async {
    if (!widget.isAuthorizedAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Only an authorized race administrator can replace the Starter Device.'),
          backgroundColor: TrueLapColors.falseStartRed,
        ),
      );
      return;
    }

    final currentStarter = _activeStarter;
    final nameCtrl = TextEditingController(text: _discoveredDevice?.deviceName ?? 'Replacement Starter');
    final operatorCtrl = TextEditingController(text: widget.currentUserName ?? '');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: Text('Replace Starter Device?', style: TextStyle(color: colorScheme.onSurface, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Deactivate "${currentStarter?.deviceName ?? "Current Starter"}" and promote this device as the sole active Starter Device?',
                style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: operatorCtrl,
                decoration: const InputDecoration(labelText: 'New Starter Official Name', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'New Starter Device Name', border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              key: const Key('btn_confirm_replace_starter'),
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.amberWarning, foregroundColor: Colors.black),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Replace Starter', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    setState(() => _isRegistering = true);
    try {
      final dev = _discoveredDevice ??
          DiscoveredDeviceInfo(
            deviceId: DeviceSessionRegistry.instance.cachedIdentity.deviceId,
            deviceName: nameCtrl.text.trim(),
            deviceModel: 'Starter Hardware',
            platform: 'device',
            osVersion: '',
            appVersion: '1.0.0-PROD',
          );
      await _registrationService.replaceStarterDevice(
        eventId: _effectiveEventId,
        raceId: widget.raceId,
        newDevice: DiscoveredDeviceInfo(
          deviceId: dev.deviceId,
          deviceName: nameCtrl.text.trim().isEmpty ? dev.deviceName : nameCtrl.text.trim(),
          deviceModel: dev.deviceModel,
          platform: dev.platform,
          osVersion: dev.osVersion,
          appVersion: dev.appVersion,
          batteryPercent: dev.batteryPercent,
        ),
        actorUserId: _effectiveUserId,
        isAuthorizedAdmin: widget.isAuthorizedAdmin,
        operatorName: operatorCtrl.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Starter Device replaced atomically! Previous Starter deactivated.'),
            backgroundColor: TrueLapColors.emeraldVerified,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: TrueLapColors.falseStartRed),
        );
      }
    } finally {
      if (mounted) setState(() => _isRegistering = false);
    }
  }

  // --- LEGACY / QUICK PAIR MODAL (Preserved for compatibility & remote manual pairing) ---
  void _showAddDeviceDialog() {
    final detectedName =
        _discoveredDevice?.deviceName ?? DeviceSessionRegistry.instance.cachedIdentity.modelName;
    final nameCtrl = TextEditingController(text: detectedName);
    if (_discoveredDevice == null) {
      _discoverLocalDevice().then((_) {
        if (mounted && _discoveredDevice != null && nameCtrl.text == detectedName) {
          nameCtrl.text = _discoveredDevice!.deviceName;
        }
      });
    }
    final operatorCtrl = TextEditingController(text: widget.currentUserName ?? '');
    TrackDeviceRole selectedRole = _activeStarter == null
        ? TrackDeviceRole.starterDevice
        : TrackDeviceRole.finishLineCamera;
    DeviceConnectionType selectedConnection = DeviceConnectionType.cellularInternet;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final colorScheme = Theme.of(ctx).colorScheme;
          return SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Pair Physical Device',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: colorScheme.onSurface),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close, color: colorScheme.onSurfaceVariant),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('input_device_operator'),
                controller: operatorCtrl,
                decoration: const InputDecoration(
                  labelText: 'Person / Official Name',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('input_device_name'),
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Device Name / Track Position',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.phone_android),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<TrackDeviceRole>(
                key: const Key('dropdown_device_role'),
                value: selectedRole,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Device Track Role',
                  border: OutlineInputBorder(),
                ),
                items: DeviceRoleRegistry.allRoles
                    .map((spec) => DropdownMenuItem(
                          value: spec.role,
                          child: Text(spec.displayName, overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setSheetState(() => selectedRole = val);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<DeviceConnectionType>(
                key: const Key('dropdown_connection_type'),
                value: selectedConnection,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Network Connection',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: DeviceConnectionType.cellularInternet, child: Text('Cellular Internet (4G / 5G)')),
                  DropdownMenuItem(value: DeviceConnectionType.localWifi, child: Text('Local Trackside Wi-Fi')),
                  DropdownMenuItem(value: DeviceConnectionType.gpsSatellite, child: Text('GPS Satellite Sync')),
                ],
                onChanged: (val) {
                  if (val != null) setSheetState(() => selectedConnection = val);
                },
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                key: const Key('btn_confirm_add_device'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: TrueLapColors.electricBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.link, color: Colors.white),
                label: const Text('PAIR DEVICE OVER INTERNET', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () async {
                  final devId = 'dev_real_${DateTime.now().millisecondsSinceEpoch}';
                  final devName = nameCtrl.text.trim().isEmpty ? 'Connected Device' : nameCtrl.text.trim();
                  try {
                    await _registrationService.registerDevice(
                      eventId: _effectiveEventId,
                      raceId: widget.raceId,
                      device: DiscoveredDeviceInfo(
                        deviceId: devId,
                        deviceName: devName,
                        deviceModel: devName,
                        platform: selectedConnection.name,
                        osVersion: '',
                        appVersion: '1.0.0-PROD',
                      ),
                      role: selectedRole,
                      actorUserId: _effectiveUserId,
                      operatorName: operatorCtrl.text.trim(),
                    );
                    if (widget.firestoreService != null) {
                      try {
                        await widget.firestoreService!.upsertDeviceSession(
                          _effectiveEventId,
                          DeviceSession(
                            deviceId: devId,
                            modelName: devName,
                            operatorName: operatorCtrl.text.trim().isEmpty
                                ? null
                                : operatorCtrl.text.trim(),
                            role: selectedRole == TrackDeviceRole.starterDevice
                                ? DeviceRole.starter
                                : (selectedRole == TrackDeviceRole.scoreboard
                                    ? DeviceRole.scoreboard
                                    : DeviceRole.finishCamera),
                            batteryLevel: 100.0,
                            isReady: true,
                            lastHeartbeat: DateTime.now(),
                          ),
                        );
                      } catch (_) {}
                    }
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Paired $devName as ${DeviceRoleRegistry.specFor(selectedRole).displayName}!'),
                          backgroundColor: TrueLapColors.emeraldVerified,
                        ),
                      );
                    }
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text(e.toString()), backgroundColor: TrueLapColors.falseStartRed),
                      );
                    }
                  }
                },
              ),
            ],
          ),
        );
        },
      ),
    );
  }

  Future<void> _showDeviceDetails(DeviceRegistration reg) async {
    final fmt = DateFormat('MMM d, yyyy HH:mm:ss');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(reg.deviceName, style: TextStyle(color: Theme.of(ctx).colorScheme.onSurface, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _detailRow(ctx, 'Device ID', reg.deviceId),
            _detailRow(ctx, 'Model', reg.deviceModel),
            _detailRow(ctx, 'Role', DeviceRoleRegistry.specFor(reg.role).displayName),
            _detailRow(ctx, 'Official', reg.operatorName ?? 'Unassigned'),
            _detailRow(ctx, 'Status', reg.status.name.toUpperCase()),
            _detailRow(ctx, 'Platform', '${reg.platform} ${reg.osVersion}'),
            _detailRow(ctx, 'App Version', reg.appVersion),
            _detailRow(ctx, 'Event ID', reg.eventId),
            if (reg.raceId != null) _detailRow(ctx, 'Race ID', reg.raceId!),
            _detailRow(ctx, 'Registered', fmt.format(reg.registeredAt)),
            _detailRow(ctx, 'Last Heartbeat', fmt.format(reg.lastHeartbeatAt)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _detailRow(BuildContext context, String k, String v) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text('$k:', style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 12)),
          ),
          Expanded(
            child: Text(v, style: TextStyle(color: colorScheme.onSurface, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Future<void> _showChangeRoleDialog(DeviceRegistration reg) async {
    TrackDeviceRole nextRole = reg.role;
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Change Role: ${reg.deviceName}', style: TextStyle(color: Theme.of(ctx).colorScheme.onSurface, fontSize: 16)),
          content: SingleChildScrollView(
            child: DeviceRoleSelectorGrid(
              selectedRole: nextRole,
              assignedCounts: _assignedRoleCounts,
              policy: _registrationService.policy,
              onSelectRole: (r) => setDialogState(() => nextRole = r),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await _registrationService.changeDeviceRole(
                    eventId: _effectiveEventId,
                    deviceId: reg.deviceId,
                    newRole: nextRole,
                    actorUserId: _effectiveUserId,
                    isAuthorizedAdmin: widget.isAuthorizedAdmin,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(e.toString()), backgroundColor: TrueLapColors.falseStartRed),
                    );
                  }
                }
              },
              child: const Text('Save Role'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAndDisconnect(DeviceRegistration reg) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: Text('Disconnect Device?', style: TextStyle(color: colorScheme.onSurface)),
          content: Text(
            'Mark "${reg.deviceName}" offline? Its role assignment will remain reserved.',
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.amberWarning, foregroundColor: Colors.black),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Disconnect'),
            ),
          ],
        );
      },
    );
    if (ok != true) return;
    try {
      await _registrationService.disconnectDevice(
        eventId: _effectiveEventId,
        deviceId: reg.deviceId,
        actorUserId: _effectiveUserId,
        isAuthorizedAdmin: widget.isAuthorizedAdmin,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: TrueLapColors.falseStartRed),
        );
      }
    }
  }

  Future<void> _confirmAndRemove(DeviceRegistration reg) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colorScheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: Text('Remove Registration?', style: TextStyle(color: colorScheme.onSurface)),
          content: Text(
            'Permanently remove "${reg.deviceName}" (${DeviceRoleRegistry.specFor(reg.role).displayName}) from this event?',
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: TrueLapColors.falseStartRed, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove'),
            ),
          ],
        );
      },
    );
    if (ok != true) return;
    try {
      setState(() => _manualLegacyDevices.removeWhere((d) => d.id == reg.deviceId));
      await _registrationService.removeRegistration(
        eventId: _effectiveEventId,
        deviceId: reg.deviceId,
        actorUserId: _effectiveUserId,
        isAuthorizedAdmin: widget.isAuthorizedAdmin,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: TrueLapColors.falseStartRed),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final now = DateTime.now();
    final allRegs = _allDisplayRegistrations;
    final onlineCount = allRegs.where((r) => r.healthAt(now) == DeviceHealthState.online).length;
    final offlineCount = allRegs.where((r) => r.healthAt(now) == DeviceHealthState.offline).length;
    final starter = _activeStarter;
    final networkAccent = _networkManager.isWifiActive ? TrueLapColors.emeraldVerified : colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: const Text('TrueLap Device Hub'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Sync Device Health & Heartbeat',
            onPressed: () {
              _discoverLocalDevice();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Synchronized device health & clock offsets.'),
                  duration: Duration(seconds: 1),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // PIN & QR Enrollment Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: colorScheme.outlineVariant),
                      ),
                      padding: const EdgeInsets.all(6),
                      child: QrImageView(
                        data: 'truelap://enroll?pin=${widget.sessionPin}',
                        version: QrVersions.auto,
                        size: 96.0,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'GLOBAL SESSION PIN',
                            style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.1),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              widget.sessionPin,
                              style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: colorScheme.primary, letterSpacing: 3.5),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              ElevatedButton.icon(
                                key: const Key('btn_register_this_device'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: TrueLapColors.emeraldVerified,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                ),
                                icon: const Icon(Icons.app_registration, size: 16),
                                label: const Text('Register This Device', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                onPressed: () => _openRegistrationWorkflow(),
                              ),
                              OutlinedButton.icon(
                                key: const Key('btn_scan_qr_hub'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: colorScheme.primary,
                                  side: BorderSide(color: colorScheme.primary),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                ),
                                icon: const Icon(Icons.qr_code_scanner, size: 16),
                                label: const Text('Scan QR', style: TextStyle(fontSize: 12)),
                                onPressed: () {
                                  QrScannerDialog.show(
                                    context,
                                    initialOperatorName: widget.currentUserName,
                                    onSessionJoined: (pin, role) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Camera scan matched PIN $pin! Synchronized.'),
                                          backgroundColor: TrueLapColors.emeraldVerified,
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // A. DEVICE SUMMARY CARDS
            Text(
              'DEVICE SUMMARY',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.0, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            DeviceSummaryGrid(
              totalRegistered: allRegs.length,
              activeCount: onlineCount,
              offlineCount: offlineCount,
              availableRolesCount: _availableRolesCount,
              hasStarterAssigned: starter != null,
            ),
            const SizedBox(height: 16),

            // C. STARTER DEVICE SINGLETON SPOTLIGHT CARD
            Text(
              'STARTER DEVICE (STRICT SINGLETON)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.0, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            if (_isRegistering) const LinearProgressIndicator(),
            StarterDeviceSpotlightCard(
              starter: starter,
              now: now,
              isAdmin: widget.isAuthorizedAdmin,
              onRegisterStarter: () => _openRegistrationWorkflow(preselectedRole: TrackDeviceRole.starterDevice),
              onReplaceStarter: _confirmReplaceStarter,
            ),
            const SizedBox(height: 16),

            // Hybrid Network Routing Banner
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? TrueLapColors.darkCard : colorScheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: TrueLapColors.softBorder(context, networkAccent),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _networkManager.isWifiActive ? Icons.wifi : Icons.signal_cellular_alt,
                        color: networkAccent,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Hybrid Network Routing',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: colorScheme.onSurface),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          _networkManager.channelBadgeLabel,
                          style: TextStyle(
                            color: networkAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _buildRoutingChip(NetworkRoutingStrategy.autoWifiPreferred, 'Auto (Wi-Fi ➔ Internet)'),
                      _buildRoutingChip(NetworkRoutingStrategy.forceWifiOnly, 'Wi-Fi Only'),
                      _buildRoutingChip(NetworkRoutingStrategy.forceInternetOnly, 'Internet Only'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // THIS DEVICE (HOST CLOCK MASTER)
            Text(
              'THIS DEVICE (HOST CLOCK MASTER)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.0, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: TrueLapColors.softTint(context, colorScheme.primary),
                  child: Icon(Icons.computer, color: colorScheme.primary),
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        'THIS DEVICE',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: colorScheme.onSurface),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: TrueLapColors.softTint(context, colorScheme.primary),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text('MASTER', style: TextStyle(fontSize: 9, color: colorScheme.primary, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                subtitle: Text(
                  '${_discoveredDevice?.deviceName ?? "Host Console"} • Battery: ${_discoveredDevice?.batteryPercent ?? 100}%',
                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // B. REGISTERED DEVICES LIST
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'REGISTERED DEVICES (${allRegs.length})',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.0, color: colorScheme.onSurfaceVariant),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                TextButton.icon(
                  key: const Key('btn_add_device'),
                  icon: const Icon(Icons.add_circle_outline, size: 16),
                  label: const Text('Pair Device', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  onPressed: _showAddDeviceDialog,
                ),
              ],
            ),
            if (_registrationError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_registrationError!, style: const TextStyle(color: TrueLapColors.falseStartRed, fontSize: 12)),
              ),
            if (allRegs.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Icon(Icons.devices_other, size: 42, color: colorScheme.onSurfaceVariant),
                      const SizedBox(height: 10),
                      Text(
                        'No Trackside Devices Registered',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: colorScheme.onSurface),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap "Register This Device" or "Pair Device" to assign a race role.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...allRegs.map(
                (reg) => RegisteredDeviceCard(
                  registration: reg,
                  now: now,
                  isCurrentDevice: _discoveredDevice?.deviceId == reg.deviceId,
                  isAdmin: widget.isAuthorizedAdmin,
                  onViewDetails: () => _showDeviceDetails(reg),
                  onChangeRole: () => _showChangeRoleDialog(reg),
                  onDisconnect: () => _confirmAndDisconnect(reg),
                  onRemove: () => _confirmAndRemove(reg),
                ),
              ),

            const SizedBox(height: 20),
            ElevatedButton(
              key: const Key('btn_proceed_starter'),
              style: ElevatedButton.styleFrom(
                backgroundColor: TrueLapColors.emeraldVerified,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: widget.onProceedToStarter,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle_outline, color: Colors.white),
                  SizedBox(width: 10),
                  Text('OPEN STARTER CONSOLE', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildRoutingChip(NetworkRoutingStrategy strategy, String label) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isSelected = _networkManager.strategy == strategy;
    return GestureDetector(
      onTap: () => _networkManager.setStrategy(strategy),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: isSelected
              ? colorScheme.primary
              : (isDark ? TrueLapColors.darkBackground : colorScheme.surfaceContainerHighest),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? colorScheme.primary : colorScheme.outlineVariant,
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            color: isSelected ? colorScheme.onPrimary : colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
