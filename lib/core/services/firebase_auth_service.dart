import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

enum UserRole {
  superAdmin,
  orgAdmin,
  eventDirector,
  referee,
  judge,
  starter,
  timekeeper,
  marshal,
  viewer,
}

class TrueLapUserProfile {
  final String uid;
  final String email;
  final String displayName;
  final UserRole role;
  final String? orgId;
  final List<String> permissions;
  final String? lastActiveOrganizationId;
  final String? lastActiveTournamentId;
  final List<String> organizationIds;
  final DateTime? lastContextUpdatedAt;

  const TrueLapUserProfile({
    required this.uid,
    required this.email,
    required this.displayName,
    this.role = UserRole.viewer,
    this.orgId,
    this.permissions = const [],
    this.lastActiveOrganizationId,
    this.lastActiveTournamentId,
    this.organizationIds = const [],
    this.lastContextUpdatedAt,
  });

  TrueLapUserProfile copyWith({
    String? uid,
    String? email,
    String? displayName,
    UserRole? role,
    String? orgId,
    List<String>? permissions,
    String? lastActiveOrganizationId,
    String? lastActiveTournamentId,
    List<String>? organizationIds,
    DateTime? lastContextUpdatedAt,
  }) =>
      TrueLapUserProfile(
        uid: uid ?? this.uid,
        email: email ?? this.email,
        displayName: displayName ?? this.displayName,
        role: role ?? this.role,
        orgId: orgId ?? this.orgId,
        permissions: permissions ?? this.permissions,
        lastActiveOrganizationId:
            lastActiveOrganizationId ?? this.lastActiveOrganizationId,
        lastActiveTournamentId:
            lastActiveTournamentId ?? this.lastActiveTournamentId,
        organizationIds: organizationIds ?? this.organizationIds,
        lastContextUpdatedAt: lastContextUpdatedAt ?? this.lastContextUpdatedAt,
      );

  Map<String, dynamic> toJson() => {
    'uid': uid,
    'email': email,
    'displayName': displayName,
    'role': role.name,
    'orgId': orgId,
    'permissions': permissions,
    if (lastActiveOrganizationId != null)
      'lastActiveOrganizationId': lastActiveOrganizationId,
    if (lastActiveTournamentId != null)
      'lastActiveTournamentId': lastActiveTournamentId,
    if (organizationIds.isNotEmpty) 'organizationIds': organizationIds,
    if (lastContextUpdatedAt != null)
      'lastContextUpdatedAt': lastContextUpdatedAt!.toIso8601String(),
  };

  static DateTime? _parseDateTime(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    if (raw is Timestamp) return raw.toDate();
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  factory TrueLapUserProfile.fromJson(Map<String, dynamic> json) => TrueLapUserProfile(
    uid: json['uid'] as String? ?? '',
    email: json['email'] as String? ?? '',
    displayName: json['displayName'] as String? ?? '',
    role: UserRole.values.firstWhere(
      (r) => r.name == (json['role'] as String?),
      orElse: () => UserRole.viewer,
    ),
    orgId: json['orgId'] as String?,
    permissions: (json['permissions'] as List<dynamic>?)
            ?.map((e) => e as String)
            .toList() ??
        const [],
    lastActiveOrganizationId: json['lastActiveOrganizationId'] as String?,
    lastActiveTournamentId: json['lastActiveTournamentId'] as String?,
    organizationIds: (json['organizationIds'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
    lastContextUpdatedAt: _parseDateTime(json['lastContextUpdatedAt']),
  );
}

class FirebaseAuthService {
  final FirebaseAuth? _injectedAuth;
  final FirebaseFirestore? _injectedFirestore;

  FirebaseAuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  })  : _injectedAuth = auth,
        _injectedFirestore = firestore;

  bool get isFirebaseInitialized => Firebase.apps.isNotEmpty;

  FirebaseAuth? get _auth {
    if (_injectedAuth != null) return _injectedAuth;
    if (isFirebaseInitialized) return FirebaseAuth.instance;
    return null;
  }

  FirebaseFirestore? get _firestore {
    if (_injectedFirestore != null) return _injectedFirestore;
    if (isFirebaseInitialized) return FirebaseFirestore.instance;
    return null;
  }

  User? get currentUser => _auth?.currentUser;

  Stream<User?> get authStateChanges =>
      _auth?.authStateChanges() ?? Stream.value(null);

  /// Sign in with email and password
  Future<UserCredential?> signInWithEmailAndPassword(
    String email,
    String password,
  ) async {
    final auth = _auth;
    if (auth == null) {
      debugPrint('Firebase Auth unavailable (offline/uninitialized).');
      return null;
    }

    try {
      final credential = await auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return credential;
    } on FirebaseAuthException catch (e) {
      debugPrint('TrueLap Auth Error: ${e.code} - ${e.message}');
      rethrow;
    }
  }

  /// Sign in with Google
  Future<UserCredential?> signInWithGoogle() async {
    final auth = _auth;
    if (auth == null) {
      debugPrint('Firebase Auth unavailable (offline/uninitialized).');
      return null;
    }

    try {
      if (kIsWeb) {
        final GoogleAuthProvider googleProvider = GoogleAuthProvider();
        googleProvider.addScope('email');
        googleProvider.addScope('profile');
        return await auth.signInWithPopup(googleProvider);
      } else {
        final GoogleSignIn googleSignIn = GoogleSignIn(
          serverClientId: '855061052413-dn1alo2kb8kmeki6g46hm07096h6mfa8.apps.googleusercontent.com',
        );
        final GoogleSignInAccount? googleUser = await googleSignIn.signIn();
        if (googleUser == null) {
          // User canceled the sign-in flow
          return null;
        }

        final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
        final OAuthCredential credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        final userCred = await auth.signInWithCredential(credential);
        final user = userCred.user;
        if (user != null) {
          final firestore = _firestore;
          if (firestore != null) {
            await firestore.collection('users').doc(user.uid).set({
              'uid': user.uid,
              'userId': user.uid,
              'email': user.email ?? '',
              'displayName': user.displayName ?? '',
              'photoUrl': user.photoURL,
              'profilePhotoUrl': user.photoURL,
              'accountStatus': 'ACTIVE',
              'role': UserRole.referee.name,
              'lastLoginAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
          }
        }
        return userCred;
      }
    } catch (e) {
      debugPrint('TrueLap Google Sign-In Error: $e');
      rethrow;
    }
  }

  /// Register a new official or director account
  Future<UserCredential?> registerWithEmailAndPassword({
    required String email,
    required String password,
    required String displayName,
    UserRole initialRole = UserRole.viewer,
    String? orgId,
  }) async {
    final auth = _auth;
    if (auth == null) {
      debugPrint('Firebase Auth unavailable (offline/uninitialized).');
      return null;
    }

    try {
      final credential = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final user = credential.user;
      if (user != null) {
        await user.updateDisplayName(displayName);

        final firestore = _firestore;
        if (firestore != null) {
          final profile = TrueLapUserProfile(
            uid: user.uid,
            email: email.trim(),
            displayName: displayName,
            role: initialRole,
            orgId: orgId,
            permissions: _getDefaultPermissionsForRole(initialRole),
          );

          await firestore
              .collection('users')
              .doc(user.uid)
              .set(profile.toJson(), SetOptions(merge: true));
        }
      }

      return credential;
    } on FirebaseAuthException catch (e) {
      debugPrint('TrueLap Registration Error: ${e.code} - ${e.message}');
      rethrow;
    }
  }

  /// Guest / Spectator / TV Scoreboard anonymous sign-in
  Future<UserCredential?> signInAnonymously() async {
    final auth = _auth;
    if (auth == null) {
      debugPrint('Firebase Auth unavailable (offline/uninitialized).');
      return null;
    }

    try {
      return await auth.signInAnonymously();
    } on FirebaseAuthException catch (e) {
      debugPrint('TrueLap Anonymous Auth Error: ${e.code} - ${e.message}');
      rethrow;
    }
  }

  /// Sign out current user
  Future<void> signOut() async {
    final auth = _auth;
    if (auth != null) {
      await auth.signOut();
    }
  }

  /// Fetch user profile and role from Firestore
  Future<TrueLapUserProfile?> getUserProfile(String uid) async {
    final firestore = _firestore;
    if (firestore == null) return null;

    try {
      final doc = await firestore.collection('users').doc(uid).get();
      if (!doc.exists || doc.data() == null) {
        return null;
      }
      return TrueLapUserProfile.fromJson(doc.data()!);
    } catch (e) {
      debugPrint('Error fetching user profile: $e');
      return null;
    }
  }

  /// Stream user profile for reactive UI updates
  Stream<TrueLapUserProfile?> streamUserProfile(String uid) {
    final firestore = _firestore;
    if (firestore == null) return Stream.value(null);

    return firestore.collection('users').doc(uid).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return TrueLapUserProfile.fromJson(doc.data()!);
    });
  }

  List<String> _getDefaultPermissionsForRole(UserRole role) {
    switch (role) {
      case UserRole.superAdmin:
      case UserRole.orgAdmin:
        return ['all'];
      case UserRole.eventDirector:
        return ['events:manage', 'races:manage', 'fixtures:generate', 'results:publish'];
      case UserRole.referee:
        return ['races:adjudicate', 'results:sign', 'disputes:resolve'];
      case UserRole.judge:
        return ['evidence:review', 'results:recommend', 'times:record'];
      case UserRole.starter:
        return ['race:arm', 'race:start', 'race:abort'];
      case UserRole.timekeeper:
        return ['times:record', 'split:record'];
      case UserRole.marshal:
        return ['athletes:checkin', 'lanes:assign'];
      case UserRole.viewer:
        return ['results:view', 'scoreboard:view'];
    }
  }
}
