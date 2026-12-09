import 'dart:async';
import 'dart:io' show Platform, SocketException;
import 'package:battery_plus/battery_plus.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:truelap/core/constants/app_constants.dart';
import 'package:truelap/core/models/device_registration_models.dart';
import 'package:truelap/core/sync/device_session_registry.dart';

class DeviceRegistrationException implements Exception {
  final String message;
  const DeviceRegistrationException(this.message);

  @override
  String toString() => message;
}

class StarterAlreadyAssignedException extends DeviceRegistrationException {
  final DeviceRegistration? existingStarter;
  const StarterAlreadyAssignedException({this.existingStarter})
      : super(
          'A Starter Device is already assigned to this race. Only one Starter Device is allowed. Contact the race administrator to replace the existing device.',
        );
}

class RoleCapacityExceededException extends DeviceRegistrationException {
  const RoleCapacityExceededException(super.message);
}

class DeviceAuthorizationException extends DeviceRegistrationException {
  const DeviceAuthorizationException(super.message);
}

class DeviceAlreadyActiveInAnotherEventException extends DeviceRegistrationException {
  final String otherEventId;
  const DeviceAlreadyActiveInAnotherEventException(this.otherEventId)
      : super('This device is currently active in event "$otherEventId". Disconnect or remove it there before joining another event.');
}

class InvalidDeviceStateTransitionException extends DeviceRegistrationException {
  const InvalidDeviceStateTransitionException(super.message);
}

/// Result of a device registration attempt.
class RegistrationOutcome {
  final DeviceRegistration registration;
  final bool alreadyExisted;

  const RegistrationOutcome({
    required this.registration,
    this.alreadyExisted = false,
  });
}

/// Abstract transactional backend for device registrations.
abstract class DeviceRegistrationBackend {
  Stream<List<DeviceRegistration>> streamRegistrations(String eventId);
  Future<List<DeviceRegistration>> fetchRegistrations(String eventId);
  Future<String?> findActiveEventForDevice(String deviceId, {String? excludeEventId});

  Future<RegistrationOutcome> registerDeviceTransactional({
    required String eventId,
    String? raceId,
    required DiscoveredDeviceInfo device,
    required TrackDeviceRole role,
    required String actorUserId,
    String? operatorName,
    required EventDeviceRolePolicy policy,
  });

  Future<DeviceRegistration> replaceStarterTransactional({
    required String eventId,
    String? raceId,
    required DiscoveredDeviceInfo newDevice,
    required String actorUserId,
    String? operatorName,
  });

  Future<DeviceRegistration> updateRoleTransactional({
    required String eventId,
    required String deviceId,
    required TrackDeviceRole newRole,
    required String actorUserId,
    required EventDeviceRolePolicy policy,
  });

  Future<DeviceRegistration> updateStatusTransactional({
    required String eventId,
    required String deviceId,
    required DeviceRegistrationStatus newStatus,
    required String actorUserId,
  });

  Future<void> sendHeartbeat({
    required String eventId,
    required String deviceId,
    int? batteryPercent,
    double? syncUncertaintyMs,
  });

  Future<void> removeRegistrationTransactional({
    required String eventId,
    required String deviceId,
    required String actorUserId,
  });

  Future<DeviceRegistration?> reconcileReinstalledDeviceTransactional({
    required String eventId,
    required DiscoveredDeviceInfo currentDevice,
    required String actorUserId,
    String? operatorName,
  });
}

/// In-memory transactional backend with serialized critical section and optional failure injection.
class InMemoryDeviceRegistrationBackend implements DeviceRegistrationBackend {
  final Map<String, Map<String, DeviceRegistration>> _byEvent = {};
  final Map<String, String> _starterLockByEvent = {};
  final _controllers = <String, StreamController<List<DeviceRegistration>>>{};
  Future<void> _txQueue = Future.value();

  bool simulateNetworkFailure = false;

  Future<T> _runSerialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _txQueue = _txQueue.then((_) async {
      try {
        if (simulateNetworkFailure) {
          throw const DeviceRegistrationException('Network failure: unable to reach registration backend.');
        }
        final res = await action();
        completer.complete(res);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  void _emit(String eventId) {
    final ctrl = _controllers[eventId];
    if (ctrl != null && !ctrl.isClosed) {
      ctrl.add(List.unmodifiable((_byEvent[eventId]?.values ?? const <DeviceRegistration>[]).toList()));
    }
  }

  @override
  Stream<List<DeviceRegistration>> streamRegistrations(String eventId) {
    final ctrl = _controllers.putIfAbsent(
      eventId,
      () => StreamController<List<DeviceRegistration>>.broadcast(),
    );
    Future.microtask(() => _emit(eventId));
    return ctrl.stream;
  }

  @override
  Future<List<DeviceRegistration>> fetchRegistrations(String eventId) async {
    return List.unmodifiable((_byEvent[eventId]?.values ?? const <DeviceRegistration>[]).toList());
  }

  @override
  Future<String?> findActiveEventForDevice(String deviceId, {String? excludeEventId}) async {
    for (final entry in _byEvent.entries) {
      if (entry.key == excludeEventId) continue;
      final reg = entry.value[deviceId];
      if (reg != null && reg.status.isOccupyingRole) {
        return entry.key;
      }
    }
    return null;
  }

  @override
  Future<RegistrationOutcome> registerDeviceTransactional({
    required String eventId,
    String? raceId,
    required DiscoveredDeviceInfo device,
    required TrackDeviceRole role,
    required String actorUserId,
    String? operatorName,
    required EventDeviceRolePolicy policy,
  }) {
    return _runSerialized(() async {
      final otherEvent = await findActiveEventForDevice(device.deviceId, excludeEventId: eventId);
      if (otherEvent != null) {
        throw DeviceAlreadyActiveInAnotherEventException(otherEvent);
      }

      final eventMap = _byEvent.putIfAbsent(eventId, () => {});
      final existing = eventMap[device.deviceId];
      if (existing != null && existing.status.isOccupyingRole) {
        return RegistrationOutcome(registration: existing, alreadyExisted: true);
      }

      final now = DateTime.now();

      if (role == TrackDeviceRole.starterDevice) {
        final lockedId = _starterLockByEvent[eventId];
        if (lockedId != null && lockedId != device.deviceId) {
          final lockedReg = eventMap[lockedId];
          final isSameOperatorReinstall = lockedReg != null &&
              ((actorUserId.isNotEmpty && lockedReg.registeredBy == actorUserId) ||
                  (operatorName != null &&
                      operatorName.trim().isNotEmpty &&
                      lockedReg.operatorName == operatorName.trim()));
          if (isSameOperatorReinstall) {
            eventMap.remove(lockedId);
            _starterLockByEvent[eventId] = device.deviceId;
          } else {
            throw StarterAlreadyAssignedException(existingStarter: lockedReg);
          }
        } else {
          _starterLockByEvent[eventId] = device.deviceId;
        }
      } else {
        final spec = DeviceRoleRegistry.specFor(role);
        final maxAllowed = spec.maxAllowed(policy);
        if (maxAllowed != null) {
          final currentCount = eventMap.values
              .where((r) => r.role == role && r.status.isOccupyingRole && r.deviceId != device.deviceId)
              .length;
          if (currentCount >= maxAllowed) {
            throw RoleCapacityExceededException(
              'Maximum capacity ($maxAllowed) reached for ${spec.displayName}.',
            );
          }
        }
      }

      final reg = DeviceRegistration(
        id: '${eventId}_${device.deviceId}',
        deviceId: device.deviceId,
        deviceName: device.deviceName,
        deviceModel: device.deviceModel,
        operatorName: operatorName?.trim().isNotEmpty == true ? operatorName!.trim() : null,
        platform: device.platform,
        osVersion: device.osVersion,
        appVersion: device.appVersion,
        eventId: eventId,
        raceId: raceId,
        role: role,
        status: DeviceRegistrationStatus.active,
        registeredBy: actorUserId,
        registeredAt: now,
        lastHeartbeatAt: now,
        updatedAt: now,
        batteryPercent: device.batteryPercent,
      );

      eventMap[device.deviceId] = reg;
      _emit(eventId);
      return RegistrationOutcome(registration: reg, alreadyExisted: false);
    });
  }

  @override
  Future<DeviceRegistration> replaceStarterTransactional({
    required String eventId,
    String? raceId,
    required DiscoveredDeviceInfo newDevice,
    required String actorUserId,
    String? operatorName,
  }) {
    return _runSerialized(() async {
      final otherEvent = await findActiveEventForDevice(newDevice.deviceId, excludeEventId: eventId);
      if (otherEvent != null) {
        throw DeviceAlreadyActiveInAnotherEventException(otherEvent);
      }

      final eventMap = _byEvent.putIfAbsent(eventId, () => {});
      final now = DateTime.now();

      // Deactivate previous Starter Device first
      final prevStarterId = _starterLockByEvent[eventId];
      if (prevStarterId != null && prevStarterId != newDevice.deviceId) {
        final prev = eventMap[prevStarterId];
        if (prev != null) {
          eventMap[prevStarterId] = prev.copyWith(
            status: DeviceRegistrationStatus.replaced,
            updatedAt: now,
          );
        }
      }

      final replacement = DeviceRegistration(
        id: '${eventId}_${newDevice.deviceId}',
        deviceId: newDevice.deviceId,
        deviceName: newDevice.deviceName,
        deviceModel: newDevice.deviceModel,
        operatorName: operatorName?.trim().isNotEmpty == true ? operatorName!.trim() : null,
        platform: newDevice.platform,
        osVersion: newDevice.osVersion,
        appVersion: newDevice.appVersion,
        eventId: eventId,
        raceId: raceId,
        role: TrackDeviceRole.starterDevice,
        status: DeviceRegistrationStatus.active,
        registeredBy: actorUserId,
        registeredAt: now,
        lastHeartbeatAt: now,
        updatedAt: now,
        batteryPercent: newDevice.batteryPercent,
      );

      _starterLockByEvent[eventId] = newDevice.deviceId;
      eventMap[newDevice.deviceId] = replacement;
      _emit(eventId);
      return replacement;
    });
  }

  @override
  Future<DeviceRegistration> updateRoleTransactional({
    required String eventId,
    required String deviceId,
    required TrackDeviceRole newRole,
    required String actorUserId,
    required EventDeviceRolePolicy policy,
  }) {
    return _runSerialized(() async {
      final eventMap = _byEvent[eventId];
      final existing = eventMap?[deviceId];
      if (existing == null) {
        throw const DeviceRegistrationException('Device registration not found.');
      }

      if (existing.role == newRole) return existing;

      if (newRole == TrackDeviceRole.starterDevice) {
        final lockedId = _starterLockByEvent[eventId];
        if (lockedId != null && lockedId != deviceId) {
          throw StarterAlreadyAssignedException(existingStarter: eventMap?[lockedId]);
        }
        _starterLockByEvent[eventId] = deviceId;
      } else {
        final spec = DeviceRoleRegistry.specFor(newRole);
        final maxAllowed = spec.maxAllowed(policy);
        if (maxAllowed != null) {
          final count = eventMap!.values
              .where((r) => r.role == newRole && r.status.isOccupyingRole && r.deviceId != deviceId)
              .length;
          if (count >= maxAllowed) {
            throw RoleCapacityExceededException(
              'Maximum capacity ($maxAllowed) reached for ${spec.displayName}.',
            );
          }
        }
        if (_starterLockByEvent[eventId] == deviceId) {
          _starterLockByEvent.remove(eventId);
        }
      }

      final updated = existing.copyWith(
        role: newRole,
        updatedAt: DateTime.now(),
      );
      eventMap![deviceId] = updated;
      _emit(eventId);
      return updated;
    });
  }

  @override
  Future<DeviceRegistration> updateStatusTransactional({
    required String eventId,
    required String deviceId,
    required DeviceRegistrationStatus newStatus,
    required String actorUserId,
  }) {
    return _runSerialized(() async {
      final eventMap = _byEvent[eventId];
      final existing = eventMap?[deviceId];
      if (existing == null) {
        throw const DeviceRegistrationException('Device registration not found.');
      }
      if (!existing.status.canTransitionTo(newStatus)) {
        throw InvalidDeviceStateTransitionException(
          'Cannot transition from ${existing.status.name} to ${newStatus.name}.',
        );
      }

      if (!newStatus.isOccupyingRole && _starterLockByEvent[eventId] == deviceId) {
        _starterLockByEvent.remove(eventId);
      } else if (newStatus.isOccupyingRole && existing.role == TrackDeviceRole.starterDevice) {
        final lockedId = _starterLockByEvent[eventId];
        if (lockedId != null && lockedId != deviceId) {
          throw StarterAlreadyAssignedException(existingStarter: eventMap?[lockedId]);
        }
        _starterLockByEvent[eventId] = deviceId;
      }

      final updated = existing.copyWith(
        status: newStatus,
        updatedAt: DateTime.now(),
      );
      eventMap![deviceId] = updated;
      _emit(eventId);
      return updated;
    });
  }

  @override
  Future<void> sendHeartbeat({
    required String eventId,
    required String deviceId,
    int? batteryPercent,
    double? syncUncertaintyMs,
  }) {
    return _runSerialized(() async {
      final eventMap = _byEvent[eventId];
      final existing = eventMap?[deviceId];
      if (existing == null) return;
      if (existing.status == DeviceRegistrationStatus.removed ||
          existing.status == DeviceRegistrationStatus.replaced ||
          existing.status == DeviceRegistrationStatus.suspended) {
        return;
      }
      final now = DateTime.now();
      eventMap![deviceId] = existing.copyWith(
        status: DeviceRegistrationStatus.active,
        lastHeartbeatAt: now,
        updatedAt: now,
        batteryPercent: batteryPercent,
        syncUncertaintyMs: syncUncertaintyMs,
      );
      _emit(eventId);
    });
  }

  @override
  Future<void> removeRegistrationTransactional({
    required String eventId,
    required String deviceId,
    required String actorUserId,
  }) {
    return _runSerialized(() async {
      final eventMap = _byEvent[eventId];
      if (eventMap == null) return;
      final removed = eventMap.remove(deviceId);
      if (removed != null && _starterLockByEvent[eventId] == deviceId) {
        _starterLockByEvent.remove(eventId);
      }
      _emit(eventId);
    });
  }

  @override
  Future<DeviceRegistration?> reconcileReinstalledDeviceTransactional({
    required String eventId,
    required DiscoveredDeviceInfo currentDevice,
    required String actorUserId,
    String? operatorName,
  }) {
    return _runSerialized(() async {
      final eventMap = _byEvent.putIfAbsent(eventId, () => {});
      if (eventMap.containsKey(currentDevice.deviceId)) {
        return eventMap[currentDevice.deviceId];
      }

      DeviceRegistration? priorReg;
      for (final r in eventMap.values) {
        if (!r.status.isOccupyingRole) continue;
        if (r.deviceId == currentDevice.deviceId) continue;

        final isUserMatch = actorUserId.isNotEmpty && r.registeredBy == actorUserId;
        final isOpMatch = operatorName != null &&
            operatorName.trim().isNotEmpty &&
            r.operatorName != null &&
            r.operatorName!.trim().toLowerCase() == operatorName.trim().toLowerCase();
        final isModelPlatformMatch = r.deviceModel == currentDevice.deviceModel &&
            r.platform.toLowerCase() == currentDevice.platform.toLowerCase();

        if (isUserMatch || isOpMatch || (isUserMatch && isModelPlatformMatch)) {
          priorReg = r;
          break;
        }
      }

      if (priorReg == null) return null;

      final now = DateTime.now();
      eventMap.remove(priorReg.deviceId);
      final migrated = priorReg.copyWith(
        id: '${eventId}_${currentDevice.deviceId}',
        deviceId: currentDevice.deviceId,
        deviceName: currentDevice.deviceName.isNotEmpty ? currentDevice.deviceName : priorReg.deviceName,
        deviceModel: currentDevice.deviceModel.isNotEmpty ? currentDevice.deviceModel : priorReg.deviceModel,
        platform: currentDevice.platform,
        osVersion: currentDevice.osVersion,
        appVersion: currentDevice.appVersion,
        status: DeviceRegistrationStatus.active,
        lastHeartbeatAt: now,
        updatedAt: now,
        batteryPercent: currentDevice.batteryPercent,
      );

      eventMap[currentDevice.deviceId] = migrated;
      if (migrated.role == TrackDeviceRole.starterDevice) {
        _starterLockByEvent[eventId] = currentDevice.deviceId;
      }
      _emit(eventId);
      return migrated;
    });
  }
}

/// Cloud Firestore transactional backend enforcing atomic Starter singleton lock.
class FirestoreDeviceRegistrationBackend implements DeviceRegistrationBackend {
  final FirebaseFirestore _firestore;

  FirestoreDeviceRegistrationBackend(this._firestore);

  CollectionReference<Map<String, dynamic>> _registrationsCol(String eventId) =>
      _firestore.collection('events').doc(eventId).collection('device_registrations');

  DocumentReference<Map<String, dynamic>> _starterLockRef(String eventId) =>
      _firestore.collection('events').doc(eventId).collection('role_locks').doc('starter');

  @override
  Stream<List<DeviceRegistration>> streamRegistrations(String eventId) {
    return _registrationsCol(eventId).snapshots().map(
          (snap) => snap.docs
              .map((d) => DeviceRegistration.fromJson(d.data()))
              .where((r) => r.status != DeviceRegistrationStatus.removed)
              .toList(),
        );
  }

  @override
  Future<List<DeviceRegistration>> fetchRegistrations(String eventId) async {
    final snap = await _registrationsCol(eventId).get();
    return snap.docs
        .map((d) => DeviceRegistration.fromJson(d.data()))
        .where((r) => r.status != DeviceRegistrationStatus.removed)
        .toList();
  }

  @override
  Future<String?> findActiveEventForDevice(String deviceId, {String? excludeEventId}) async {
    return null; // Scoped per event collection; cross-event check handled via local or collectionGroup if indexed
  }

  @override
  Future<RegistrationOutcome> registerDeviceTransactional({
    required String eventId,
    String? raceId,
    required DiscoveredDeviceInfo device,
    required TrackDeviceRole role,
    required String actorUserId,
    String? operatorName,
    required EventDeviceRolePolicy policy,
  }) {
    return _firestore.runTransaction((tx) async {
      final devRef = _registrationsCol(eventId).doc(device.deviceId);
      final lockRef = _starterLockRef(eventId);

      final devSnap = await tx.get(devRef);
      if (devSnap.exists && devSnap.data() != null) {
        final existing = DeviceRegistration.fromJson(devSnap.data()!);
        if (existing.status.isOccupyingRole) {
          return RegistrationOutcome(registration: existing, alreadyExisted: true);
        }
      }

      if (role == TrackDeviceRole.starterDevice) {
        final lockSnap = await tx.get(lockRef);
        final lockedId = lockSnap.data()?['activeDeviceId'] as String?;
        if (lockSnap.exists && lockedId != null && lockedId.isNotEmpty && lockedId != device.deviceId) {
          final prevRef = _registrationsCol(eventId).doc(lockedId);
          final prevSnap = await tx.get(prevRef);
          final prevData = prevSnap.data();
          final isSameOperatorReinstall = prevData != null &&
              ((actorUserId.isNotEmpty && prevData['registeredBy'] == actorUserId) ||
                  (operatorName != null &&
                      operatorName.trim().isNotEmpty &&
                      prevData['operatorName'] == operatorName.trim()));
          if (isSameOperatorReinstall) {
            tx.delete(prevRef);
          } else {
            throw const StarterAlreadyAssignedException();
          }
        }
      }

      final now = DateTime.now();
      final reg = DeviceRegistration(
        id: '${eventId}_${device.deviceId}',
        deviceId: device.deviceId,
        deviceName: device.deviceName,
        deviceModel: device.deviceModel,
        operatorName: operatorName?.trim().isNotEmpty == true ? operatorName!.trim() : null,
        platform: device.platform,
        osVersion: device.osVersion,
        appVersion: device.appVersion,
        eventId: eventId,
        raceId: raceId,
        role: role,
        status: DeviceRegistrationStatus.active,
        registeredBy: actorUserId,
        registeredAt: now,
        lastHeartbeatAt: now,
        updatedAt: now,
        batteryPercent: device.batteryPercent,
      );

      if (role == TrackDeviceRole.starterDevice) {
        tx.set(lockRef, {
          'activeDeviceId': device.deviceId,
          'deviceName': device.deviceName,
          'raceId': raceId,
          'updatedAt': now.toIso8601String(),
        });
      }

      tx.set(devRef, reg.toJson());
      return RegistrationOutcome(registration: reg, alreadyExisted: false);
    });
  }

  @override
  Future<DeviceRegistration> replaceStarterTransactional({
    required String eventId,
    String? raceId,
    required DiscoveredDeviceInfo newDevice,
    required String actorUserId,
    String? operatorName,
  }) {
    return _firestore.runTransaction((tx) async {
      final lockRef = _starterLockRef(eventId);
      final lockSnap = await tx.get(lockRef);
      final prevId = lockSnap.data()?['activeDeviceId'] as String?;
      final now = DateTime.now();

      if (prevId != null && prevId.isNotEmpty && prevId != newDevice.deviceId) {
        final prevRef = _registrationsCol(eventId).doc(prevId);
        final prevSnap = await tx.get(prevRef);
        if (prevSnap.exists) {
          tx.update(prevRef, {
            'status': DeviceRegistrationStatus.replaced.name,
            'updatedAt': now.toIso8601String(),
          });
        }
      }

      final replacement = DeviceRegistration(
        id: '${eventId}_${newDevice.deviceId}',
        deviceId: newDevice.deviceId,
        deviceName: newDevice.deviceName,
        deviceModel: newDevice.deviceModel,
        operatorName: operatorName?.trim().isNotEmpty == true ? operatorName!.trim() : null,
        platform: newDevice.platform,
        osVersion: newDevice.osVersion,
        appVersion: newDevice.appVersion,
        eventId: eventId,
        raceId: raceId,
        role: TrackDeviceRole.starterDevice,
        status: DeviceRegistrationStatus.active,
        registeredBy: actorUserId,
        registeredAt: now,
        lastHeartbeatAt: now,
        updatedAt: now,
        batteryPercent: newDevice.batteryPercent,
      );

      tx.set(lockRef, {
        'activeDeviceId': newDevice.deviceId,
        'deviceName': newDevice.deviceName,
        'raceId': raceId,
        'updatedAt': now.toIso8601String(),
      });
      tx.set(_registrationsCol(eventId).doc(newDevice.deviceId), replacement.toJson());
      return replacement;
    });
  }

  @override
  Future<DeviceRegistration> updateRoleTransactional({
    required String eventId,
    required String deviceId,
    required TrackDeviceRole newRole,
    required String actorUserId,
    required EventDeviceRolePolicy policy,
  }) {
    return _firestore.runTransaction((tx) async {
      final devRef = _registrationsCol(eventId).doc(deviceId);
      final lockRef = _starterLockRef(eventId);
      final devSnap = await tx.get(devRef);
      if (!devSnap.exists || devSnap.data() == null) {
        throw const DeviceRegistrationException('Device registration not found.');
      }
      final existing = DeviceRegistration.fromJson(devSnap.data()!);
      if (existing.role == newRole) return existing;

      final lockSnap = await tx.get(lockRef);
      final lockedId = lockSnap.data()?['activeDeviceId'] as String?;

      if (newRole == TrackDeviceRole.starterDevice) {
        if (lockSnap.exists && lockedId != null && lockedId.isNotEmpty && lockedId != deviceId) {
          throw const StarterAlreadyAssignedException();
        }
        tx.set(lockRef, {
          'activeDeviceId': deviceId,
          'deviceName': existing.deviceName,
          'raceId': existing.raceId,
          'updatedAt': DateTime.now().toIso8601String(),
        });
      } else if (lockedId == deviceId) {
        tx.delete(lockRef);
      }

      final updated = existing.copyWith(role: newRole, updatedAt: DateTime.now());
      tx.update(devRef, {'role': newRole.name, 'updatedAt': updated.updatedAt.toIso8601String()});
      return updated;
    });
  }

  @override
  Future<DeviceRegistration> updateStatusTransactional({
    required String eventId,
    required String deviceId,
    required DeviceRegistrationStatus newStatus,
    required String actorUserId,
  }) {
    return _firestore.runTransaction((tx) async {
      final devRef = _registrationsCol(eventId).doc(deviceId);
      final lockRef = _starterLockRef(eventId);
      final devSnap = await tx.get(devRef);
      if (!devSnap.exists || devSnap.data() == null) {
        throw const DeviceRegistrationException('Device registration not found.');
      }
      final existing = DeviceRegistration.fromJson(devSnap.data()!);
      if (!existing.status.canTransitionTo(newStatus)) {
        throw InvalidDeviceStateTransitionException(
          'Cannot transition from ${existing.status.name} to ${newStatus.name}.',
        );
      }

      final lockSnap = await tx.get(lockRef);
      final lockedId = lockSnap.data()?['activeDeviceId'] as String?;

      if (!newStatus.isOccupyingRole && lockedId == deviceId) {
        tx.delete(lockRef);
      } else if (newStatus.isOccupyingRole && existing.role == TrackDeviceRole.starterDevice) {
        if (lockSnap.exists && lockedId != null && lockedId.isNotEmpty && lockedId != deviceId) {
          throw const StarterAlreadyAssignedException();
        }
        tx.set(lockRef, {
          'activeDeviceId': deviceId,
          'deviceName': existing.deviceName,
          'raceId': existing.raceId,
          'updatedAt': DateTime.now().toIso8601String(),
        });
      }

      final updated = existing.copyWith(status: newStatus, updatedAt: DateTime.now());
      tx.update(devRef, {'status': newStatus.name, 'updatedAt': updated.updatedAt.toIso8601String()});
      return updated;
    });
  }

  @override
  Future<void> sendHeartbeat({
    required String eventId,
    required String deviceId,
    int? batteryPercent,
    double? syncUncertaintyMs,
  }) async {
    final docRef = _registrationsCol(eventId).doc(deviceId);
    final existing = await docRef.get();
    if (!existing.exists) {
      // Never issue a partial set(merge: true) on a non-existent registration doc,
      // as Firestore treats it as a create without required fields (PERMISSION_DENIED).
      return;
    }
    final now = DateTime.now().toIso8601String();
    await docRef.update({
      'status': DeviceRegistrationStatus.active.name,
      'lastHeartbeatAt': now,
      'updatedAt': now,
      if (batteryPercent != null) 'batteryPercent': batteryPercent,
      if (syncUncertaintyMs != null) 'syncUncertaintyMs': syncUncertaintyMs,
    });
  }

  @override
  Future<void> removeRegistrationTransactional({
    required String eventId,
    required String deviceId,
    required String actorUserId,
  }) {
    return _firestore.runTransaction((tx) async {
      final lockRef = _starterLockRef(eventId);
      final lockSnap = await tx.get(lockRef);
      if (lockSnap.exists && lockSnap.data()?['activeDeviceId'] == deviceId) {
        tx.delete(lockRef);
      }
      tx.delete(_registrationsCol(eventId).doc(deviceId));
    });
  }

  @override
  Future<DeviceRegistration?> reconcileReinstalledDeviceTransactional({
    required String eventId,
    required DiscoveredDeviceInfo currentDevice,
    required String actorUserId,
    String? operatorName,
  }) {
    return _firestore.runTransaction((tx) async {
      final devRef = _registrationsCol(eventId).doc(currentDevice.deviceId);
      final devSnap = await tx.get(devRef);
      if (devSnap.exists && devSnap.data() != null) {
        return DeviceRegistration.fromJson(devSnap.data()!);
      }

      final querySnap = await _registrationsCol(eventId).get();
      DeviceRegistration? priorReg;
      for (final doc in querySnap.docs) {
        if (doc.id == currentDevice.deviceId) continue;
        final r = DeviceRegistration.fromJson(doc.data());
        if (!r.status.isOccupyingRole) continue;

        final isUserMatch = actorUserId.isNotEmpty && r.registeredBy == actorUserId;
        final isOpMatch = operatorName != null &&
            operatorName.trim().isNotEmpty &&
            r.operatorName != null &&
            r.operatorName!.trim().toLowerCase() == operatorName.trim().toLowerCase();
        final isModelPlatformMatch = r.deviceModel == currentDevice.deviceModel &&
            r.platform.toLowerCase() == currentDevice.platform.toLowerCase();

        if (isUserMatch || isOpMatch || (isUserMatch && isModelPlatformMatch)) {
          priorReg = r;
          break;
        }
      }

      if (priorReg == null) return null;

      final now = DateTime.now();
      final migrated = priorReg.copyWith(
        id: '${eventId}_${currentDevice.deviceId}',
        deviceId: currentDevice.deviceId,
        deviceName: currentDevice.deviceName.isNotEmpty ? currentDevice.deviceName : priorReg.deviceName,
        deviceModel: currentDevice.deviceModel.isNotEmpty ? currentDevice.deviceModel : priorReg.deviceModel,
        platform: currentDevice.platform,
        osVersion: currentDevice.osVersion,
        appVersion: currentDevice.appVersion,
        status: DeviceRegistrationStatus.active,
        lastHeartbeatAt: now,
        updatedAt: now,
        batteryPercent: currentDevice.batteryPercent,
      );

      tx.delete(_registrationsCol(eventId).doc(priorReg.deviceId));
      tx.set(devRef, migrated.toJson());

      if (migrated.role == TrackDeviceRole.starterDevice) {
        final lockRef = _starterLockRef(eventId);
        tx.set(lockRef, {
          'activeDeviceId': currentDevice.deviceId,
          'deviceName': migrated.deviceName,
          'raceId': migrated.raceId,
          'updatedAt': now.toIso8601String(),
        });
      }

      return migrated;
    });
  }
}

/// Centralized Device Registration & Role Management Service.
class DeviceRegistrationService {
  final DeviceRegistrationBackend backend;
  final EventDeviceRolePolicy policy;
  final String? Function()? authUidProvider;
  final int maxRetries;
  final Duration initialRetryDelay;
  DiscoveredDeviceInfo? _cachedDeviceInfo;

  DeviceRegistrationService({
    DeviceRegistrationBackend? backend,
    this.policy = const EventDeviceRolePolicy(),
    this.authUidProvider,
    this.maxRetries = 3,
    this.initialRetryDelay = const Duration(milliseconds: 250),
  }) : backend = backend ?? _createDefaultBackend();

  String? get _resolvedAuthUid {
    if (authUidProvider != null) return authUidProvider!();
    if (Firebase.apps.isNotEmpty) {
      try {
        return FirebaseAuth.instance.currentUser?.uid;
      } catch (_) {}
    }
    return null;
  }

  bool get _isFirebaseAuthActive =>
      authUidProvider != null || Firebase.apps.isNotEmpty;

  static bool _isPermissionOrDomainError(Object error) {
    if (error is DeviceRegistrationException) return true;
    if (error is FirebaseException) {
      return error.code == 'permission-denied' ||
          error.code == 'unauthenticated' ||
          error.code == 'invalid-argument' ||
          error.code == 'failed-precondition';
    }
    final msg = error.toString().toLowerCase();
    return msg.contains('permission-denied') ||
        msg.contains('permission_denied') ||
        msg.contains('unauthenticated');
  }

  static bool _isTransientError(Object error) {
    if (_isPermissionOrDomainError(error)) return false;
    if (error is SocketException || error is TimeoutException) return true;
    if (error is FirebaseException) {
      return error.code == 'unavailable' ||
          error.code == 'deadline-exceeded' ||
          error.code == 'aborted' ||
          error.code == 'resource-exhausted';
    }
    final msg = error.toString().toLowerCase();
    return msg.contains('unavailable') ||
        msg.contains('timeout') ||
        msg.contains('network');
  }

  Future<T> _executeWithBackoff<T>({
    required String eventId,
    required String operation,
    required Future<T> Function() action,
  }) async {
    var attempt = 0;
    var delay = initialRetryDelay;
    while (true) {
      try {
        return await action();
      } catch (e) {
        final authState = _resolvedAuthUid != null ? 'authenticated' : 'unauthenticated';
        final reason = e is FirebaseException ? e.code : e.runtimeType.toString();
        debugPrint(
          'DeviceRegistration[$operation] eventId=$eventId auth=$authState attempt=${attempt + 1} failed: $reason',
        );
        if (!_isTransientError(e) || attempt >= maxRetries) {
          rethrow;
        }
        attempt++;
        await Future<void>.delayed(delay);
        delay *= 2;
      }
    }
  }

  static DeviceRegistrationBackend _createDefaultBackend() {
    if (Firebase.apps.isNotEmpty) {
      return FirestoreDeviceRegistrationBackend(FirebaseFirestore.instance);
    }
    return InMemoryDeviceRegistrationBackend();
  }

  Future<DeviceRegistration?> reconcileReinstalledDevice({
    required String eventId,
    required DiscoveredDeviceInfo currentDevice,
    required String actorUserId,
    String? operatorName,
  }) => backend.reconcileReinstalledDeviceTransactional(
        eventId: eventId,
        currentDevice: currentDevice,
        actorUserId: actorUserId,
        operatorName: operatorName,
      );

  /// Discovers current physical device details (cached after first lookup).
  Future<DiscoveredDeviceInfo> discoverCurrentDevice({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedDeviceInfo != null) {
      return _cachedDeviceInfo!;
    }
    final identity = await DeviceSessionRegistry.instance.getLocalDeviceIdentity();
    String platformName = kIsWeb ? 'web' : Platform.operatingSystem;
    String osVersion = '';
    String model = identity.modelName;

    try {
      final info = DeviceInfoPlugin();
      if (!kIsWeb) {
        if (Platform.isAndroid) {
          final android = await info.androidInfo;
          osVersion = 'Android ${android.version.release}';
          model = '${android.brand.toUpperCase()} ${android.model}';
        } else if (Platform.isIOS) {
          final ios = await info.iosInfo;
          osVersion = '${ios.systemName} ${ios.systemVersion}';
          model = ios.utsname.machine;
        } else if (Platform.isMacOS) {
          final mac = await info.macOsInfo;
          osVersion = 'macOS ${mac.osRelease}';
          model = mac.model;
        }
      }
    } catch (_) {}

    int batteryPct = 100;
    try {
      batteryPct = await Battery().batteryLevel;
    } catch (_) {}

    final discovered = DiscoveredDeviceInfo(
      deviceId: identity.deviceId,
      deviceName: identity.modelName,
      deviceModel: model,
      platform: platformName,
      osVersion: osVersion,
      appVersion: AppConstants.appVersion,
      batteryPercent: batteryPct,
    );
    _cachedDeviceInfo = discovered;
    return discovered;
  }

  Stream<List<DeviceRegistration>> streamRegistrations(String eventId) =>
      backend.streamRegistrations(eventId);

  Future<List<DeviceRegistration>> fetchRegistrations(String eventId) =>
      backend.fetchRegistrations(eventId);

  Future<RegistrationOutcome> registerDevice({
    required String eventId,
    String? raceId,
    required DiscoveredDeviceInfo device,
    required TrackDeviceRole role,
    required String actorUserId,
    String? operatorName,
  }) {
    if (actorUserId.trim().isEmpty) {
      throw const DeviceAuthorizationException(
        'Authenticated user ID is required to register a device.',
      );
    }
    if (_isFirebaseAuthActive) {
      final authUid = _resolvedAuthUid;
      if (authUid == null || authUid.isEmpty) {
        throw const DeviceAuthorizationException(
          'Firebase Authentication must be signed in before registering a device.',
        );
      }
      if (actorUserId != authUid) {
        throw const DeviceAuthorizationException(
          'Cannot register a device on behalf of another user.',
        );
      }
    }
    return _executeWithBackoff(
      eventId: eventId,
      operation: 'registerDevice',
      action: () => backend.registerDeviceTransactional(
        eventId: eventId,
        raceId: raceId,
        device: device,
        role: role,
        actorUserId: actorUserId,
        operatorName: operatorName,
        policy: policy,
      ),
    );
  }

  Future<DeviceRegistration> replaceStarterDevice({
    required String eventId,
    String? raceId,
    required DiscoveredDeviceInfo newDevice,
    required String actorUserId,
    required bool isAuthorizedAdmin,
    String? operatorName,
  }) {
    if (!isAuthorizedAdmin) {
      throw const DeviceAuthorizationException(
        'Only an authorized race administrator can replace the Starter Device.',
      );
    }
    return backend.replaceStarterTransactional(
      eventId: eventId,
      raceId: raceId,
      newDevice: newDevice,
      actorUserId: actorUserId,
      operatorName: operatorName,
    );
  }

  Future<DeviceRegistration> changeDeviceRole({
    required String eventId,
    required String deviceId,
    required TrackDeviceRole newRole,
    required String actorUserId,
    required bool isAuthorizedAdmin,
  }) {
    if (!isAuthorizedAdmin) {
      throw const DeviceAuthorizationException(
        'Only an authorized administrator can change a registered device role.',
      );
    }
    return backend.updateRoleTransactional(
      eventId: eventId,
      deviceId: deviceId,
      newRole: newRole,
      actorUserId: actorUserId,
      policy: policy,
    );
  }

  Future<DeviceRegistration> disconnectDevice({
    required String eventId,
    required String deviceId,
    required String actorUserId,
    required bool isAuthorizedAdmin,
  }) {
    if (!isAuthorizedAdmin) {
      throw const DeviceAuthorizationException(
        'Authorization required to disconnect this device.',
      );
    }
    return backend.updateStatusTransactional(
      eventId: eventId,
      deviceId: deviceId,
      newStatus: DeviceRegistrationStatus.offline,
      actorUserId: actorUserId,
    );
  }

  Future<void> sendHeartbeat({
    required String eventId,
    required String deviceId,
    int? batteryPercent,
    double? syncUncertaintyMs,
  }) {
    return backend.sendHeartbeat(
      eventId: eventId,
      deviceId: deviceId,
      batteryPercent: batteryPercent,
      syncUncertaintyMs: syncUncertaintyMs,
    );
  }

  Future<void> removeRegistration({
    required String eventId,
    required String deviceId,
    required String actorUserId,
    required bool isAuthorizedAdmin,
  }) {
    if (!isAuthorizedAdmin) {
      throw const DeviceAuthorizationException(
        'Authorization required to remove a device registration.',
      );
    }
    return backend.removeRegistrationTransactional(
      eventId: eventId,
      deviceId: deviceId,
      actorUserId: actorUserId,
    );
  }
}
