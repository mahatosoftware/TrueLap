import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firebase_auth_service.dart';
import 'package:truelap/core/services/firestore_service.dart';

/// Firebase Auth Service Provider
final authServiceProvider = Provider<FirebaseAuthService>((ref) {
  return FirebaseAuthService();
});

/// Cloud Firestore Service Provider
final firestoreServiceProvider = Provider<FirestoreService>((ref) {
  return FirestoreService();
});

/// Current Auth State Stream
final authStateProvider = StreamProvider<User?>((ref) {
  final auth = ref.watch(authServiceProvider);
  return auth.authStateChanges;
});

/// Current User Profile Stream
final currentUserProfileProvider = StreamProvider<TrueLapUserProfile?>((ref) {
  final authUser = ref.watch(authStateProvider).value;
  if (authUser == null) return Stream.value(null);

  final auth = ref.watch(authServiceProvider);
  return auth.streamUserProfile(authUser.uid);
});

/// Stream of Events for an Organization
final eventsStreamProvider = StreamProvider.family<List<Event>, String>((ref, orgId) {
  final firestore = ref.watch(firestoreServiceProvider);
  return firestore.streamEvents(orgId);
});

/// Stream of Races for an Event
final racesStreamProvider = StreamProvider.family<List<Race>, String>((ref, eventId) {
  final firestore = ref.watch(firestoreServiceProvider);
  return firestore.streamRaces(eventId);
});

/// Stream of Single Race Details
final raceDetailStreamProvider = StreamProvider.family<Race?, String>((ref, raceId) {
  final firestore = ref.watch(firestoreServiceProvider);
  return firestore.streamRace(raceId);
});

/// Stream of Heats for a Race
final heatsStreamProvider = StreamProvider.family<List<Heat>, String>((ref, raceId) {
  final firestore = ref.watch(firestoreServiceProvider);
  return firestore.streamHeats(raceId);
});

/// Stream of Participants for an Event
final participantsStreamProvider = StreamProvider.family<List<Participant>, String>((ref, eventId) {
  final firestore = ref.watch(firestoreServiceProvider);
  return firestore.streamParticipants(eventId);
});

/// Stream of Teams for an Event
final teamsStreamProvider = StreamProvider.family<List<Team>, String>((ref, eventId) {
  final firestore = ref.watch(firestoreServiceProvider);
  return firestore.streamTeams(eventId);
});

/// Stream of Device Sessions for an Event
final deviceSessionsStreamProvider = StreamProvider.family<List<DeviceSession>, String>((ref, eventId) {
  final firestore = ref.watch(firestoreServiceProvider);
  return firestore.streamDeviceSessions(eventId);
});

/// Stream of Official Results for a Race
final officialResultsStreamProvider = StreamProvider.family<List<OfficialResult>, String>((ref, raceId) {
  final firestore = ref.watch(firestoreServiceProvider);
  return firestore.streamOfficialResults(raceId);
});
