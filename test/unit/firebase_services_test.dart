import 'package:flutter_test/flutter_test.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/services/firebase_auth_service.dart';
import 'package:truelap/core/services/firestore_service.dart';

void main() {
  group('TrueLap Firebase Services Architecture Tests', () {
    test('FirebaseAuthService behaves gracefully when uninitialized/offline', () async {
      final authService = FirebaseAuthService();

      expect(authService.isFirebaseInitialized, isFalse);
      expect(authService.currentUser, isNull);

      final authStreamValue = await authService.authStateChanges.first;
      expect(authStreamValue, isNull);

      // Sign out without error
      await authService.signOut();

      // Graceful null return when offline
      final guestCred = await authService.signInAnonymously();
      expect(guestCred, isNull);

      final profile = await authService.getUserProfile('dummy_uid');
      expect(profile, isNull);
    });

    test('FirestoreService behaves gracefully when uninitialized/offline', () async {
      final firestoreService = FirestoreService();

      expect(firestoreService.isFirebaseInitialized, isFalse);

      // Stream returns empty list when offline
      final events = await firestoreService.streamEvents('org_test').first;
      expect(events, isEmpty);

      final races = await firestoreService.streamRaces('evt_test').first;
      expect(races, isEmpty);

      final heats = await firestoreService.streamHeats('race_test').first;
      expect(heats, isEmpty);

      // Save operations do not throw when offline
      await firestoreService.saveEvent(
        Event(
          id: 'evt_1',
          orgId: 'org_1',
          name: 'Annual Athletics',
          venue: 'Track A',
          startDate: DateTime.now(),
          endDate: DateTime.now(),
        ),
      );

      await firestoreService.updateRaceState('race_1', RaceLifecycleState.ready);
    });

    test('TrueLapUserProfile serializes and deserializes roles & permissions correctly', () {
      const profile = TrueLapUserProfile(
        uid: 'user_ref_01',
        email: 'referee@truelap.org',
        displayName: 'Chief Referee Singh',
        role: UserRole.referee,
        orgId: 'org_st_jude',
        permissions: ['races:adjudicate', 'results:sign', 'disputes:resolve'],
      );

      final json = profile.toJson();
      final restored = TrueLapUserProfile.fromJson(json);

      expect(restored.uid, equals('user_ref_01'));
      expect(restored.email, equals('referee@truelap.org'));
      expect(restored.displayName, equals('Chief Referee Singh'));
      expect(restored.role, equals(UserRole.referee));
      expect(restored.orgId, equals('org_st_jude'));
      expect(restored.permissions, contains('races:adjudicate'));
      expect(restored.permissions, contains('results:sign'));
    });
  });
}
