import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:truelap/core/models/domain_models.dart';

class FirestoreService {
  final FirebaseFirestore? _injectedFirestore;

  FirestoreService({FirebaseFirestore? firestore})
      : _injectedFirestore = firestore;

  bool get isFirebaseInitialized => Firebase.apps.isNotEmpty;

  FirebaseFirestore? get _firestore {
    if (_injectedFirestore != null) return _injectedFirestore;
    if (isFirebaseInitialized) return FirebaseFirestore.instance;
    return null;
  }

  // -------------------------------------------------------------
  // ORGANIZATIONS & MEMBERS
  // -------------------------------------------------------------
  Future<void> saveOrganization(Organization org) async {
    final firestore = _firestore;
    if (firestore == null) {
      debugPrint('Firestore offline: saveOrganization skipped.');
      return;
    }
    await firestore
        .collection('organizations')
        .doc(org.id)
        .set(org.toJson(), SetOptions(merge: true));
  }

  Future<Organization?> getOrganization(String orgId) async {
    final firestore = _firestore;
    if (firestore == null) return null;
    final doc = await firestore.collection('organizations').doc(orgId).get();
    if (!doc.exists || doc.data() == null) return null;
    return Organization.fromJson(doc.data()!);
  }

  Future<List<Organization>> fetchOrganizations() async {
    final firestore = _firestore;
    if (firestore == null) return [];
    try {
      final snap = await firestore.collection('organizations').get();
      return snap.docs
          .map((doc) => Organization.fromJson(doc.data()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Stream<List<OrganizationMember>> streamOrganizationMembers(String orgId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('organizations')
        .doc(orgId)
        .collection('members')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => OrganizationMember.fromJson(doc.data()))
            .toList());
  }

  Future<void> saveOrganizationMember(OrganizationMember member) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('organizations')
        .doc(member.organizationId)
        .collection('members')
        .doc(member.userId)
        .set(member.toJson(), SetOptions(merge: true));
  }

  // -------------------------------------------------------------
  // CENTRAL PARTICIPANT REGISTRY (ORGANIZATION-WIDE)
  // -------------------------------------------------------------
  Stream<List<Participant>> streamCentralParticipants(String orgId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('organizations')
        .doc(orgId)
        .collection('participants')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Participant.fromJson(doc.data()))
            .toList());
  }

  Future<void> saveCentralParticipant(Participant participant) async {
    final firestore = _firestore;
    if (firestore == null) return;
    final orgId = participant.organizationId;
    if (orgId == null || orgId.isEmpty) return;
    await firestore
        .collection('organizations')
        .doc(orgId)
        .collection('participants')
        .doc(participant.id)
        .set(participant.toJson(), SetOptions(merge: true));
  }

  Future<void> bulkImportParticipants(String orgId, List<Participant> participants) async {
    final firestore = _firestore;
    if (firestore == null) return;
    final batch = firestore.batch();
    for (final p in participants) {
      final docRef = firestore
          .collection('organizations')
          .doc(orgId)
          .collection('participants')
          .doc(p.id);
      batch.set(docRef, p.copyWith(organizationId: orgId).toJson(), SetOptions(merge: true));
    }
    await batch.commit();
  }

  // -------------------------------------------------------------
  // EVENT CATEGORIES
  // -------------------------------------------------------------
  Stream<List<EventCategory>> streamEventCategories(String eventId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('events')
        .doc(eventId)
        .collection('categories')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => EventCategory.fromJson(doc.data()))
            .toList());
  }

  Future<void> saveEventCategory(EventCategory category) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('events')
        .doc(category.eventId)
        .collection('categories')
        .doc(category.id)
        .set(category.toJson(), SetOptions(merge: true));
  }

  // -------------------------------------------------------------
  // TRACK CONFIGURATIONS
  // -------------------------------------------------------------
  Stream<List<TrackConfiguration>> streamTrackConfigurations(String eventId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('events')
        .doc(eventId)
        .collection('track_configurations')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => TrackConfiguration.fromJson(doc.data()))
            .toList());
  }

  Future<void> saveTrackConfiguration(TrackConfiguration trackConfig) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('events')
        .doc(trackConfig.eventId)
        .collection('track_configurations')
        .doc(trackConfig.id)
        .set(trackConfig.toJson(), SetOptions(merge: true));
  }

  // -------------------------------------------------------------
  // DISPLAY SESSIONS & OPERATOR CONSOLE
  // -------------------------------------------------------------
  Stream<List<DisplaySession>> streamDisplaySessions(String eventId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('events')
        .doc(eventId)
        .collection('display_sessions')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => DisplaySession.fromJson(doc.data()))
            .toList());
  }

  Stream<DisplaySession?> streamDisplaySession(String eventId, String sessionId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value(null);
    return firestore
        .collection('events')
        .doc(eventId)
        .collection('display_sessions')
        .doc(sessionId)
        .snapshots()
        .map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return DisplaySession.fromJson(doc.data()!);
    });
  }

  Future<void> saveDisplaySession(DisplaySession displaySession) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('events')
        .doc(displaySession.eventId)
        .collection('display_sessions')
        .doc(displaySession.id)
        .set(displaySession.toJson(), SetOptions(merge: true));
  }

  Future<void> updateDisplaySessionScreenMode({
    required String eventId,
    required String sessionId,
    required DisplayScreenMode screenMode,
    String? currentRaceId,
    String? currentHeatId,
  }) async {
    final firestore = _firestore;
    if (firestore == null) return;
    final Map<String, dynamic> updates = {
      'screenMode': screenMode.name,
      'lastUpdatedAt': DateTime.now().toIso8601String(),
    };
    if (currentRaceId != null) updates['currentRaceId'] = currentRaceId;
    if (currentHeatId != null) updates['currentHeatId'] = currentHeatId;

    await firestore
        .collection('events')
        .doc(eventId)
        .collection('display_sessions')
        .doc(sessionId)
        .update(updates);
  }

  // -------------------------------------------------------------
  // EVENTS
  // -------------------------------------------------------------
  Stream<List<Event>> streamEvents(String orgId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('events')
        .where('orgId', isEqualTo: orgId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Event.fromJson(doc.data()))
            .toList());
  }

  Future<void> saveEvent(Event event) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('events')
        .doc(event.id)
        .set(event.toJson(), SetOptions(merge: true));
  }

  Future<Event?> getEvent(String eventId) async {
    final firestore = _firestore;
    if (firestore == null) return null;
    final doc = await firestore.collection('events').doc(eventId).get();
    if (!doc.exists || doc.data() == null) return null;
    return Event.fromJson(doc.data()!);
  }

  // -------------------------------------------------------------
  // RACES
  // -------------------------------------------------------------
  Stream<List<Race>> streamRaces(String eventId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('races')
        .where('eventId', isEqualTo: eventId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Race.fromJson(doc.data()))
            .toList());
  }

  Stream<Race?> streamRace(String raceId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value(null);
    return firestore.collection('races').doc(raceId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return Race.fromJson(doc.data()!);
    });
  }

  Future<void> saveRace(Race race) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('races')
        .doc(race.id)
        .set(race.toJson(), SetOptions(merge: true));
  }

  Future<void> updateRaceState(String raceId, RaceLifecycleState state) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore.collection('races').doc(raceId).update({
      'state': state.name,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // -------------------------------------------------------------
  // HEATS
  // -------------------------------------------------------------
  Stream<List<Heat>> streamHeats(String raceId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('heats')
        .where('raceId', isEqualTo: raceId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Heat.fromJson(doc.data()))
            .toList());
  }

  Future<void> saveHeat(Heat heat) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('heats')
        .doc(heat.id)
        .set(heat.toJson(), SetOptions(merge: true));
  }

  // -------------------------------------------------------------
  // PARTICIPANTS
  // -------------------------------------------------------------
  Stream<List<Participant>> streamParticipants(String eventId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('participants')
        .where('eventId', isEqualTo: eventId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Participant.fromJson(doc.data()))
            .toList());
  }

  Future<void> saveParticipant(Participant participant) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('participants')
        .doc(participant.id)
        .set(participant.toJson(), SetOptions(merge: true));
  }

  // -------------------------------------------------------------
  // TEAMS
  // -------------------------------------------------------------
  Stream<List<Team>> streamTeams(String eventId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('teams')
        .where('eventId', isEqualTo: eventId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => Team.fromJson(doc.data()))
            .toList());
  }

  Future<void> saveTeam(Team team) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('teams')
        .doc(team.id)
        .set(team.toJson(), SetOptions(merge: true));
  }

  // -------------------------------------------------------------
  // DEVICE PRESENCE & SESSIONS
  // -------------------------------------------------------------
  Stream<List<DeviceSession>> streamDeviceSessions(String eventId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('events')
        .doc(eventId)
        .collection('device_sessions')
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => DeviceSession.fromJson(doc.data()))
            .toList());
  }

  Future<void> upsertDeviceSession(String eventId, DeviceSession session) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('events')
        .doc(eventId)
        .collection('device_sessions')
        .doc(session.deviceId)
        .set(session.toJson(), SetOptions(merge: true));
  }

  Future<void> removeDeviceSession(String eventId, String deviceId) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('events')
        .doc(eventId)
        .collection('device_sessions')
        .doc(deviceId)
        .delete();
  }

  Future<void> setFinishCameraPresence({
    required String eventId,
    required String deviceId,
    required String operatorName,
    required bool isOpen,
    required bool isArmed,
    required bool isRecording,
  }) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('events')
        .doc(eventId)
        .collection('finish_camera_presence')
        .doc(deviceId)
        .set({
      'deviceId': deviceId,
      'operatorName': operatorName,
      'isOpen': isOpen,
      'isArmed': isArmed,
      'isRecording': isRecording,
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  Stream<List<Map<String, dynamic>>> streamFinishCameraPresence(String eventId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('events')
        .doc(eventId)
        .collection('finish_camera_presence')
        .snapshots()
        .map((snap) => snap.docs.map((d) => d.data()).toList());
  }

  // -------------------------------------------------------------
  // TIMING OBSERVATIONS
  // -------------------------------------------------------------
  Stream<List<TimingObservation>> streamObservations(String raceId, String heatId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('timing_observations')
        .where('raceId', isEqualTo: raceId)
        .where('heatId', isEqualTo: heatId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => TimingObservation.fromJson(doc.data()))
            .toList());
  }

  Future<void> recordTimingObservation(TimingObservation observation) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore
        .collection('timing_observations')
        .doc(observation.id)
        .set(observation.toJson(), SetOptions(merge: true));
  }

  // -------------------------------------------------------------
  // OFFICIAL RESULTS & AUDIT TRAILS
  // -------------------------------------------------------------
  Stream<List<OfficialResult>> streamOfficialResults(String raceId) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value([]);
    return firestore
        .collection('official_results')
        .where('raceId', isEqualTo: raceId)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => OfficialResult.fromJson(doc.data()))
            .toList());
  }

  Future<void> publishOfficialResult(OfficialResult result) async {
    final firestore = _firestore;
    if (firestore == null) {
      debugPrint('Firestore offline: publishOfficialResult skipped.');
      return;
    }

    final batch = firestore.batch();

    // 1. Write the official result document
    final resultRef = firestore.collection('official_results').doc(result.id);
    batch.set(resultRef, result.toJson(), SetOptions(merge: true));

    // 2. Update Race State to PUBLISHED
    final raceRef = firestore.collection('races').doc(result.raceId);
    batch.update(raceRef, {
      'state': RaceLifecycleState.published.name,
      'publishedResultId': result.id,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    // 3. Append immutable audit log
    final auditRef = firestore.collection('audit_logs').doc();
    batch.set(auditRef, {
      'action': 'OFFICIAL_RESULT_PUBLISHED',
      'raceId': result.raceId,
      'heatId': result.heatId,
      'refereeUserId': result.refereeUserId,
      'refereeSignature': result.refereeSignature,
      'timestamp': FieldValue.serverTimestamp(),
      'rankingsCount': result.rankings.length,
    });

    await batch.commit();
  }

  Future<void> recordAuditLog({
    required String action,
    required String userId,
    required String raceId,
    required Map<String, dynamic> metadata,
  }) async {
    final firestore = _firestore;
    if (firestore == null) return;
    await firestore.collection('audit_logs').add({
      'action': action,
      'userId': userId,
      'raceId': raceId,
      'metadata': metadata,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }
}
