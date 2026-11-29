import 'package:flutter/material.dart';

/// Supported operational roles in a TrueLap race/event.
enum TrackDeviceRole {
  starterDevice,
  finishLineCamera,
  chiefJudgeTablet,
  console,
  scoreboard,
}

/// Lifecycle states of a device registration.
enum DeviceRegistrationStatus {
  unregistered,
  pendingRegistration,
  active,
  offline,
  suspended,
  replaced,
  removed,
}

/// Real-time health state derived from status + heartbeat freshness.
enum DeviceHealthState {
  online,
  connecting,
  offline,
}

/// Centralized heartbeat and timeout configuration.
class DeviceHeartbeatConfig {
  static const Duration heartbeatInterval = Duration(seconds: 15);
  static const Duration offlineTimeout = Duration(seconds: 90);
}

/// Per-event configurable limits for non-singleton roles.
class EventDeviceRolePolicy {
  final bool allowMultipleChiefJudges;
  final bool allowMultipleConsoles;
  final int? maxFinishCameras;
  final int? maxScoreboards;

  const EventDeviceRolePolicy({
    this.allowMultipleChiefJudges = false,
    this.allowMultipleConsoles = true,
    this.maxFinishCameras,
    this.maxScoreboards,
  });
}

/// Metadata & rules for a single TrackDeviceRole.
class DeviceRoleSpec {
  final TrackDeviceRole role;
  final String displayName;
  final String shortDescription;
  final IconData icon;
  final bool isSingleton;

  const DeviceRoleSpec({
    required this.role,
    required this.displayName,
    required this.shortDescription,
    required this.icon,
    this.isSingleton = false,
  });

  int? maxAllowed(EventDeviceRolePolicy policy) {
    switch (role) {
      case TrackDeviceRole.starterDevice:
        return 1;
      case TrackDeviceRole.chiefJudgeTablet:
        return policy.allowMultipleChiefJudges ? null : 1;
      case TrackDeviceRole.console:
        return policy.allowMultipleConsoles ? null : 1;
      case TrackDeviceRole.finishLineCamera:
        return policy.maxFinishCameras;
      case TrackDeviceRole.scoreboard:
        return policy.maxScoreboards;
    }
  }
}

/// Centralized role configuration — never hardcode role restrictions in UI.
class DeviceRoleRegistry {
  static const List<DeviceRoleSpec> allRoles = [
    DeviceRoleSpec(
      role: TrackDeviceRole.starterDevice,
      displayName: 'Starter Device',
      shortDescription:
          'Controls race start, triggers official T0 timing reference. Strict singleton: only 1 per race/event.',
      icon: Icons.sports_score,
      isSingleton: true,
    ),
    DeviceRoleSpec(
      role: TrackDeviceRole.finishLineCamera,
      displayName: 'Finish Line Camera',
      shortDescription:
          'Captures high-speed finish-line video and associates crossing frames with T0.',
      icon: Icons.videocam,
    ),
    DeviceRoleSpec(
      role: TrackDeviceRole.chiefJudgeTablet,
      displayName: 'Chief Judge Tablet',
      shortDescription:
          'Monitors race progress, verifies finish photos, and approves/resolves disputed results.',
      icon: Icons.gavel,
    ),
    DeviceRoleSpec(
      role: TrackDeviceRole.console,
      displayName: 'Console',
      shortDescription:
          'Central race management, participants, timing, results, and administrative controls.',
      icon: Icons.dashboard_customize,
    ),
    DeviceRoleSpec(
      role: TrackDeviceRole.scoreboard,
      displayName: 'Scoreboard',
      shortDescription:
          'Display-only live race status, elapsed clock, rankings, and stadium announcements.',
      icon: Icons.tv,
    ),
  ];

  static DeviceRoleSpec specFor(TrackDeviceRole role) {
    return allRoles.firstWhere((r) => r.role == role);
  }
}

/// Validated state transitions for DeviceRegistrationStatus.
extension DeviceRegistrationStatusTransitions on DeviceRegistrationStatus {
  bool canTransitionTo(DeviceRegistrationStatus next) {
    if (this == next) return true;
    switch (this) {
      case DeviceRegistrationStatus.unregistered:
        return next == DeviceRegistrationStatus.pendingRegistration ||
            next == DeviceRegistrationStatus.active;
      case DeviceRegistrationStatus.pendingRegistration:
        return next == DeviceRegistrationStatus.active ||
            next == DeviceRegistrationStatus.removed ||
            next == DeviceRegistrationStatus.unregistered;
      case DeviceRegistrationStatus.active:
        return next == DeviceRegistrationStatus.offline ||
            next == DeviceRegistrationStatus.suspended ||
            next == DeviceRegistrationStatus.replaced ||
            next == DeviceRegistrationStatus.removed;
      case DeviceRegistrationStatus.offline:
        return next == DeviceRegistrationStatus.active ||
            next == DeviceRegistrationStatus.suspended ||
            next == DeviceRegistrationStatus.replaced ||
            next == DeviceRegistrationStatus.removed;
      case DeviceRegistrationStatus.suspended:
        return next == DeviceRegistrationStatus.active ||
            next == DeviceRegistrationStatus.replaced ||
            next == DeviceRegistrationStatus.removed;
      case DeviceRegistrationStatus.replaced:
        return next == DeviceRegistrationStatus.active ||
            next == DeviceRegistrationStatus.removed;
      case DeviceRegistrationStatus.removed:
        return next == DeviceRegistrationStatus.pendingRegistration ||
            next == DeviceRegistrationStatus.active;
    }
  }

  bool get isOccupyingRole =>
      this == DeviceRegistrationStatus.active ||
      this == DeviceRegistrationStatus.offline ||
      this == DeviceRegistrationStatus.pendingRegistration;
}

/// Discovered hardware/software profile of the current physical device.
class DiscoveredDeviceInfo {
  final String deviceId;
  final String deviceName;
  final String deviceModel;
  final String platform;
  final String osVersion;
  final String appVersion;
  final int batteryPercent;

  const DiscoveredDeviceInfo({
    required this.deviceId,
    required this.deviceName,
    required this.deviceModel,
    required this.platform,
    required this.osVersion,
    required this.appVersion,
    this.batteryPercent = 100,
  });
}

/// Persisted Device Registration entity.
class DeviceRegistration {
  final String id;
  final String deviceId;
  final String deviceName;
  final String deviceModel;
  final String? operatorName;
  final String platform;
  final String osVersion;
  final String appVersion;
  final String eventId;
  final String? raceId;
  final TrackDeviceRole role;
  final DeviceRegistrationStatus status;
  final String registeredBy;
  final DateTime registeredAt;
  final DateTime lastHeartbeatAt;
  final DateTime updatedAt;
  final int batteryPercent;
  final double syncUncertaintyMs;

  const DeviceRegistration({
    required this.id,
    required this.deviceId,
    required this.deviceName,
    required this.deviceModel,
    this.operatorName,
    required this.platform,
    required this.osVersion,
    required this.appVersion,
    required this.eventId,
    this.raceId,
    required this.role,
    required this.status,
    required this.registeredBy,
    required this.registeredAt,
    required this.lastHeartbeatAt,
    required this.updatedAt,
    this.batteryPercent = 100,
    this.syncUncertaintyMs = 0.8,
  });

  DeviceHealthState healthAt(
    DateTime now, {
    Duration offlineTimeout = DeviceHeartbeatConfig.offlineTimeout,
  }) {
    if (status == DeviceRegistrationStatus.pendingRegistration) {
      return DeviceHealthState.connecting;
    }
    if (status == DeviceRegistrationStatus.active) {
      final diff = now.difference(lastHeartbeatAt);
      if (diff > offlineTimeout || diff < const Duration(minutes: -5)) {
        return DeviceHealthState.offline;
      }
      return DeviceHealthState.online;
    }
    return DeviceHealthState.offline;
  }

  DeviceRegistration copyWith({
    String? id,
    String? deviceId,
    String? deviceName,
    String? deviceModel,
    String? operatorName,
    String? platform,
    String? osVersion,
    String? appVersion,
    String? raceId,
    TrackDeviceRole? role,
    DeviceRegistrationStatus? status,
    String? registeredBy,
    DateTime? registeredAt,
    DateTime? lastHeartbeatAt,
    DateTime? updatedAt,
    int? batteryPercent,
    double? syncUncertaintyMs,
  }) {
    return DeviceRegistration(
      id: id ?? this.id,
      deviceId: deviceId ?? this.deviceId,
      deviceName: deviceName ?? this.deviceName,
      deviceModel: deviceModel ?? this.deviceModel,
      operatorName: operatorName ?? this.operatorName,
      platform: platform ?? this.platform,
      osVersion: osVersion ?? this.osVersion,
      appVersion: appVersion ?? this.appVersion,
      eventId: eventId,
      raceId: raceId ?? this.raceId,
      role: role ?? this.role,
      status: status ?? this.status,
      registeredBy: registeredBy ?? this.registeredBy,
      registeredAt: registeredAt ?? this.registeredAt,
      lastHeartbeatAt: lastHeartbeatAt ?? this.lastHeartbeatAt,
      updatedAt: updatedAt ?? this.updatedAt,
      batteryPercent: batteryPercent ?? this.batteryPercent,
      syncUncertaintyMs: syncUncertaintyMs ?? this.syncUncertaintyMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'deviceModel': deviceModel,
        if (operatorName != null) 'operatorName': operatorName,
        'platform': platform,
        'osVersion': osVersion,
        'appVersion': appVersion,
        'eventId': eventId,
        if (raceId != null) 'raceId': raceId,
        'role': role.name,
        'status': status.name,
        'registeredBy': registeredBy,
        'registeredAt': registeredAt.toIso8601String(),
        'lastHeartbeatAt': lastHeartbeatAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'batteryPercent': batteryPercent,
        'syncUncertaintyMs': syncUncertaintyMs,
      };

  factory DeviceRegistration.fromJson(Map<String, dynamic> json) {
    return DeviceRegistration(
      id: json['id'] as String? ?? json['deviceId'] as String? ?? '',
      deviceId: json['deviceId'] as String? ?? '',
      deviceName: json['deviceName'] as String? ?? 'Unknown Device',
      deviceModel: json['deviceModel'] as String? ?? '',
      operatorName: json['operatorName'] as String?,
      platform: json['platform'] as String? ?? 'unknown',
      osVersion: json['osVersion'] as String? ?? '',
      appVersion: json['appVersion'] as String? ?? '',
      eventId: json['eventId'] as String? ?? '',
      raceId: json['raceId'] as String?,
      role: TrackDeviceRole.values.firstWhere(
        (r) => r.name == json['role'],
        orElse: () => TrackDeviceRole.console,
      ),
      status: DeviceRegistrationStatus.values.firstWhere(
        (s) => s.name == json['status'],
        orElse: () => DeviceRegistrationStatus.offline,
      ),
      registeredBy: json['registeredBy'] as String? ?? '',
      registeredAt: DateTime.tryParse(json['registeredAt'] as String? ?? '') ?? DateTime.now(),
      lastHeartbeatAt: DateTime.tryParse(json['lastHeartbeatAt'] as String? ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
      batteryPercent: (json['batteryPercent'] as num?)?.toInt() ?? 100,
      syncUncertaintyMs: (json['syncUncertaintyMs'] as num?)?.toDouble() ?? 0.8,
    );
  }
}
