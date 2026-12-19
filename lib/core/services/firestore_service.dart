import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';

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

  Stream<Organization?> streamOrganization(String orgId) {
    final firestore = _firestore;
    if (firestore == null || orgId.isEmpty) return Stream.value(null);
    return firestore
        .collection('organizations')
        .doc(orgId)
        .snapshots()
        .map((doc) => (doc.exists && doc.data() != null)
            ? Organization.fromJson(doc.data()!)
            : null);
  }

  Future<void> updateOrganizationActiveTournament(
    String orgId,
    String tournamentId,
  ) async {
    final firestore = _firestore;
    if (firestore == null || orgId.isEmpty) return;
    await firestore.collection('organizations').doc(orgId).set({
      'activeTournamentId': tournamentId,
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  /// Fetches saved navigation context from `users/{userId}`.
  Future<Map<String, dynamic>?> getUserContext(String userId) async {
    final firestore = _firestore;
    if (firestore == null || userId.isEmpty) return null;
    try {
      final doc = await firestore.collection('users').doc(userId).get();
      if (!doc.exists || doc.data() == null) return null;
      return Map<String, dynamic>.from(doc.data()!);
    } catch (e) {
      debugPrint('getUserContext notice: $e');
      return null;
    }
  }

  /// Persists the user's last active organization, tournament, and org memberships
  /// in `users/{userId}`.
  Future<void> saveUserContext({
    required String userId,
    String? lastActiveOrganizationId,
    String? lastActiveTournamentId,
    List<String>? organizationIds,
    bool clearOrganization = false,
    bool clearTournament = false,
  }) async {
    final firestore = _firestore;
    if (firestore == null || userId.isEmpty) return;
    final payload = <String, dynamic>{
      'uid': userId,
      'userId': userId,
      'lastContextUpdatedAt': DateTime.now().toIso8601String(),
      'updatedAt': DateTime.now().toIso8601String(),
    };
    if (clearOrganization) {
      payload['lastActiveOrganizationId'] = '';
      payload['orgId'] = null;
    } else if (lastActiveOrganizationId != null) {
      payload['lastActiveOrganizationId'] = lastActiveOrganizationId;
      payload['orgId'] = lastActiveOrganizationId;
    }
    if (clearTournament) {
      payload['lastActiveTournamentId'] = '';
    } else if (lastActiveTournamentId != null) {
      payload['lastActiveTournamentId'] = lastActiveTournamentId;
    }
    if (organizationIds != null) {
      payload['organizationIds'] = organizationIds;
    }
    try {
      await firestore
          .collection('users')
          .doc(userId)
          .set(payload, SetOptions(merge: true));
    } catch (e) {
      debugPrint('saveUserContext notice: $e');
    }
  }

  Future<List<Organization>> fetchOrganizations({String? userId}) async {
    final firestore = _firestore;
    if (firestore == null) return [];
    final uid = (userId != null && userId.isNotEmpty)
        ? userId
        : (Firebase.apps.isNotEmpty
            ? (FirebaseAuth.instance.currentUser?.uid ?? '')
            : '');
    if (uid.isEmpty) return [];

    final byId = <String, Organization>{};
    final queries = <Future<QuerySnapshot<Map<String, dynamic>>?>>[
      firestore.collection('organizations').where('memberIds', arrayContains: uid).get().then<QuerySnapshot<Map<String, dynamic>>?>((s) => s).catchError((Object e) {
        debugPrint('fetchOrganizations memberIds query notice: $e');
        return null;
      }),
      firestore.collection('organizations').where('adminIds', arrayContains: uid).get().then<QuerySnapshot<Map<String, dynamic>>?>((s) => s).catchError((Object e) {
        debugPrint('fetchOrganizations adminIds query notice: $e');
        return null;
      }),
      firestore.collection('organizations').where('createdBy', isEqualTo: uid).get().then<QuerySnapshot<Map<String, dynamic>>?>((s) => s).catchError((Object e) {
        debugPrint('fetchOrganizations createdBy query notice: $e');
        return null;
      }),
    ];

    final snapshots = await Future.wait(queries);
    for (final snap in snapshots) {
      if (snap == null) continue;
      for (final doc in snap.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          if ((data['id'] as String?)?.isNotEmpty != true) {
            data['id'] = doc.id;
          }
          final org = Organization.fromJson(data);
          if (org.id.isNotEmpty && org.status != 'deleted') {
            byId[org.id] = org;
          }
        } catch (e) {
          debugPrint('Skipping malformed org doc ${doc.id}: $e');
        }
      }
    }
    return byId.values.toList();
  }

  Future<List<Organization>> searchOrganizations(String query) async {
    final firestore = _firestore;
    final trimmed = query.trim();
    if (firestore == null || trimmed.isEmpty) return [];
    final qLower = trimmed.toLowerCase();
    final qUpper = trimmed.toUpperCase();
    final byId = <String, Organization>{};

    void addDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
      if (!doc.exists || doc.data() == null) return;
      try {
        final data = Map<String, dynamic>.from(doc.data()!);
        if ((data['id'] as String?)?.isNotEmpty != true) {
          data['id'] = doc.id;
        }
        final org = Organization.fromJson(data);
        if (org.id.isNotEmpty && org.status != 'deleted' && !org.isPendingDelete) {
          byId[org.id] = org;
        }
      } catch (e) {
        debugPrint('Skipping malformed searched org ${doc.id}: $e');
      }
    }

    try {
      final futures = <Future<void>>[
        firestore
            .collection('organizations')
            .where('status', isEqualTo: 'active')
            .limit(25)
            .get()
            .then((snap) {
          for (final doc in snap.docs) {
            addDoc(doc);
          }
        }).catchError((Object e) {
          debugPrint('searchOrganizations active list notice: $e');
        }),
        firestore
            .collection('organizations')
            .where('joinCode', isEqualTo: qUpper)
            .limit(1)
            .get()
            .then((snap) {
          for (final doc in snap.docs) {
            addDoc(doc);
          }
        }).catchError((Object e) {
          debugPrint('searchOrganizations joinCode notice: $e');
        }),
        if (!trimmed.contains('/'))
          firestore.collection('organizations').doc(trimmed).get().then(addDoc).catchError((Object e) {
            debugPrint('searchOrganizations doc notice: $e');
          }),
      ];
      await Future.wait(futures);
    } catch (e) {
      debugPrint('searchOrganizations failed: $e');
    }

    return byId.values.where((org) {
      return org.name.toLowerCase().contains(qLower) ||
          org.type.toLowerCase().contains(qLower) ||
          org.address.toLowerCase().contains(qLower) ||
          org.id.toLowerCase().contains(qLower) ||
          org.effectiveJoinCode.toLowerCase().contains(qLower);
    }).toList();
  }

  /// Discovers active organizations by name, join code, or ID.
  /// When [query] is empty, returns up to [limit] active organizations.
  Future<List<Organization>> discoverOrganizations({
    String query = '',
    int limit = 25,
  }) async {
    final firestore = _firestore;
    if (firestore == null) return [];
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      return searchOrganizations(trimmed);
    }
    final snap = await firestore
        .collection('organizations')
        .where('status', isEqualTo: 'active')
        .limit(limit)
        .get();
    final results = <Organization>[];
    for (final doc in snap.docs) {
      try {
        final data = Map<String, dynamic>.from(doc.data());
        if ((data['id'] as String?)?.isNotEmpty != true) {
          data['id'] = doc.id;
        }
        final org = Organization.fromJson(data);
        if (org.id.isNotEmpty &&
            org.status != 'deleted' &&
            !org.isPendingDelete) {
          results.add(org);
        }
      } catch (e) {
        debugPrint('Skipping malformed discovered org ${doc.id}: $e');
      }
    }
    return results;
  }

  // -------------------------------------------------------------
  // TOURNAMENTS (SCOPED BY ORGANIZATION)
  // -------------------------------------------------------------
  Future<void> saveTournament(Tournament tournament) async {
    final firestore = _firestore;
    if (firestore == null) return;
    try {
      await firestore
          .collection('tournaments')
          .doc(tournament.id)
          .set(tournament.toJson(), SetOptions(merge: true));
    } catch (e) {
      debugPrint('saveTournament FAILED for ${tournament.id}: $e');
      rethrow;
    }
  }

  /// Fetches a single tournament document by ID from Firestore.
  Future<Tournament?> getTournamentById(String tournamentId) async {
    final firestore = _firestore;
    if (firestore == null || tournamentId.isEmpty) return null;
    final doc = await firestore.collection('tournaments').doc(tournamentId).get();
    if (!doc.exists || doc.data() == null) return null;
    final data = Map<String, dynamic>.from(doc.data()!);
    if ((data['id'] as String?)?.isNotEmpty != true) {
      data['id'] = doc.id;
    }
    return Tournament.fromJson(data);
  }

  /// Saves tournament edits inside a Firestore transaction, aborting with a
  /// [StateError] if the remote document's `updatedAt` timestamp is newer than
  /// [expectedRemoteUpdatedAt] (prevents stale wizard overwrites).
  Future<void> saveTournamentWithConcurrencyCheck({
    required Tournament tournament,
    String? expectedRemoteUpdatedAt,
  }) async {
    final firestore = _firestore;
    if (firestore == null) return;
    final docRef = firestore.collection('tournaments').doc(tournament.id);
    await firestore.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      if (snap.exists && snap.data() != null && expectedRemoteUpdatedAt != null) {
        final remoteUpdatedAt = snap.data()!['updatedAt']?.toString();
        if (remoteUpdatedAt != null &&
            remoteUpdatedAt.isNotEmpty &&
            remoteUpdatedAt != expectedRemoteUpdatedAt) {
          throw StateError(
            'This tournament was modified by another organizer. Please reload before saving.',
          );
        }
      }
      final payload = Map<String, dynamic>.from(tournament.toJson())
        ..['updatedAt'] = DateTime.now().toIso8601String();
      tx.set(docRef, payload, SetOptions(merge: true));
    });
  }

  List<Tournament> _parseOrgTournamentDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    final parsed = <Tournament>[];
    for (final doc in docs) {
      try {
        final data = Map<String, dynamic>.from(doc.data());
        if ((data['id'] as String?)?.isNotEmpty != true) {
          data['id'] = doc.id;
        }
        final t = Tournament.fromJson(data);
        if (!t.isDeleted) {
          parsed.add(t);
        }
      } catch (e) {
        debugPrint('Skipping malformed tournament doc ${doc.id}: $e');
      }
    }
    parsed.sort((a, b) => b.startDate.compareTo(a.startDate));
    return parsed;
  }

  Future<List<Tournament>> fetchTournamentsForOrganization(String orgId) async {
    final firestore = _firestore;
    if (firestore == null || orgId.isEmpty) return [];
    try {
      final snap = await firestore
          .collection('tournaments')
          .where('orgId', isEqualTo: orgId)
          .get();
      return _parseOrgTournamentDocs(snap.docs);
    } catch (e) {
      debugPrint('fetchTournamentsForOrganization primary query failed for $orgId: $e');
      // Non-admin org members can only list organization-visible tournaments
      // due to Firestore's static query rule evaluation.
      try {
        final snap = await firestore
            .collection('tournaments')
            .where('orgId', isEqualTo: orgId)
            .where('visibility', isEqualTo: 'organization')
            .get();
        return _parseOrgTournamentDocs(snap.docs);
      } catch (e2) {
        debugPrint('fetchTournamentsForOrganization fallback failed for $orgId: $e2');
        return [];
      }
    }
  }

  Stream<List<Tournament>> streamTournamentsForOrganization(String orgId) {
    final firestore = _firestore;
    if (firestore == null || orgId.isEmpty) return Stream.value([]);
    late final StreamController<List<Tournament>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? primarySub;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? fallbackSub;

    void startFallback() {
      fallbackSub?.cancel();
      fallbackSub = firestore
          .collection('tournaments')
          .where('orgId', isEqualTo: orgId)
          .where('visibility', isEqualTo: 'organization')
          .snapshots()
          .listen(
            (snap) {
              if (!controller.isClosed) {
                controller.add(_parseOrgTournamentDocs(snap.docs));
              }
            },
            onError: (Object e) {
              debugPrint('streamTournamentsForOrganization fallback error: $e');
            },
          );
    }

    controller = StreamController<List<Tournament>>.broadcast(
      onListen: () {
        primarySub = firestore
            .collection('tournaments')
            .where('orgId', isEqualTo: orgId)
            .snapshots()
            .listen(
              (snap) {
                if (!controller.isClosed) {
                  controller.add(_parseOrgTournamentDocs(snap.docs));
                }
              },
              onError: (_) => startFallback(),
            );
      },
      onCancel: () async {
        await primarySub?.cancel();
        await fallbackSub?.cancel();
      },
    );
    return controller.stream;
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

  /// Broadcasts a lightweight Start Gun T0 signal on `events/{eventId}` so any
  /// armed Finish Line camera on the event receives T0 immediately regardless
  /// of race/heat selection or prior race state.
  Future<void> broadcastEventT0Signal({
    required String eventId,
    required String signalId,
    required String raceId,
    required String heatId,
  }) async {
    final firestore = _firestore;
    if (firestore == null || eventId.isEmpty) return;
    await firestore.collection('events').doc(eventId).set({
      'id': eventId,
      'lastT0Signal': {
        'id': signalId,
        'raceId': raceId,
        'heatId': heatId,
        'triggeredAt': DateTime.now().toIso8601String(),
      },
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  Stream<Map<String, dynamic>?> streamEventT0Signal(String eventId) {
    final firestore = _firestore;
    if (firestore == null || eventId.isEmpty) return Stream.value(null);
    return firestore.collection('events').doc(eventId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      final raw = doc.data()!['lastT0Signal'];
      if (raw is Map<String, dynamic>) return raw;
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return null;
    });
  }

  /// Broadcasts the currently selected Race and Heat on `events/{eventId}`
  /// so Photo Finish and other trackside consoles automatically switch to it.
  Future<void> broadcastEventActiveRace({
    required String eventId,
    required String raceId,
    required String heatId,
    String? discipline,
    String? category,
    int? heatNumber,
  }) async {
    final firestore = _firestore;
    if (firestore == null || eventId.isEmpty) return;
    await firestore.collection('events').doc(eventId).set({
      'id': eventId,
      'activeRaceSelection': {
        'raceId': raceId,
        'heatId': heatId,
        if (discipline != null) 'discipline': discipline,
        if (category != null) 'category': category,
        if (heatNumber != null) 'heatNumber': heatNumber,
        'updatedAt': DateTime.now().toIso8601String(),
      },
      'updatedAt': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  Stream<Map<String, dynamic>?> streamEventActiveRace(String eventId) {
    final firestore = _firestore;
    if (firestore == null || eventId.isEmpty) return Stream.value(null);
    return firestore.collection('events').doc(eventId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      final raw = doc.data()!['activeRaceSelection'];
      if (raw is Map<String, dynamic>) return raw;
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return null;
    });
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

    // 2. Update Race State to PUBLISHED (merge so missing race doc does not fail batch)
    final raceRef = firestore.collection('races').doc(result.raceId);
    batch.set(raceRef, {
      'id': result.raceId,
      'state': RaceLifecycleState.published.name,
      'publishedResultId': result.id,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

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
