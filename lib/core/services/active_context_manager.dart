import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:truelap/core/auth/hierarchical_rbac_models.dart';
import 'package:truelap/core/models/domain_models.dart';
import 'package:truelap/core/models/tournament_models.dart';
import 'package:truelap/core/services/firestore_service.dart';
import 'package:truelap/core/services/hierarchical_rbac_service.dart';

enum EntryDestination {
  organizationOnboarding,
  organizationDashboard,
  tournamentDashboard,
  restoredWorkingScreen,
}

class SmartEntryResolution {
  final EntryDestination destination;
  final Organization? organization;
  final Tournament? tournament;
  final String? workingScreen;
  final String? raceId;
  final String? notice;

  const SmartEntryResolution({
    required this.destination,
    this.organization,
    this.tournament,
    this.workingScreen,
    this.raceId,
    this.notice,
  });
}

/// Centralized Active Context Manager for TrueLap.
/// Maintains and persists:
/// - activeOrganizationId / Name / Role
/// - activeTournamentId / Name / Role
/// - per-organization last active tournament (`lastTournamentByOrg`)
/// - last working screen & raceId
/// - epoch-based cancellation so stale async responses never overwrite a newer context
class ActiveContextManager extends ChangeNotifier {
  final Directory? storageDirectoryOverride;
  final HierarchicalRbacService rbacService;
  final FirestoreService? firestoreService;

  ActiveContextManager({
    required this.rbacService,
    this.storageDirectoryOverride,
    this.firestoreService,
  });

  String _currentUserId = '';
  String _activeOrganizationId = '';
  String _activeOrganizationName = '';
  String? _activeOrganizationLogoUrl;
  OrgRole? _activeOrganizationRole;

  String _activeTournamentId = '';
  String _activeTournamentName = '';
  TournamentScopeRole? _activeTournamentRole;

  /// Per-organization last active tournament ID (Scenario 10).
  final Map<String, String> _lastTournamentByOrg = {};
  String? _lastWorkingScreen;
  String? _lastRaceId;

  bool _isLoading = false;
  bool _needsMembershipVerification = false;
  int _contextRequestEpoch = 0;

  String get currentUserId => _currentUserId;
  String get activeOrganizationId => _activeOrganizationId;
  String get activeOrganizationName => _activeOrganizationName;
  String? get activeOrganizationLogoUrl => _activeOrganizationLogoUrl;
  OrgRole? get activeOrganizationRole => _activeOrganizationRole;

  String get activeTournamentId => _activeTournamentId;
  String get activeTournamentName => _activeTournamentName;
  TournamentScopeRole? get activeTournamentRole => _activeTournamentRole;

  Map<String, String> get lastTournamentByOrg =>
      Map.unmodifiable(_lastTournamentByOrg);
  String? get lastWorkingScreen => _lastWorkingScreen;
  String? get lastRaceId => _lastRaceId;
  bool get isLoading => _isLoading;
  bool get needsMembershipVerification => _needsMembershipVerification;
  int get contextRequestEpoch => _contextRequestEpoch;

  bool get hasActiveOrganization => _activeOrganizationId.isNotEmpty;
  bool get hasActiveTournament => _activeTournamentId.isNotEmpty;

  File get _contextFile {
    final dir = storageDirectoryOverride ?? Directory.systemTemp;
    return File('${dir.path}/truelap_active_context_v1.json');
  }

  /// Restores persisted active context IDs for [userId] synchronously.
  void restoreActiveContext({String? userId}) {
    if (userId != null && userId.isNotEmpty) {
      _currentUserId = userId;
    }
    try {
      final file = _contextFile;
      if (!file.existsSync()) return;
      final raw = file.readAsStringSync();
      if (raw.trim().isEmpty) return;
      final decoded = jsonDecode(raw) as Map<String, dynamic>;

      final savedUserId = decoded['currentUserId'] as String? ?? '';
      if (_currentUserId.isNotEmpty &&
          savedUserId.isNotEmpty &&
          savedUserId != _currentUserId) {
        // Different user signed in; do not leak previous user's active context
        return;
      }

      _activeOrganizationId = decoded['activeOrganizationId'] as String? ?? '';
      _activeOrganizationName =
          decoded['activeOrganizationName'] as String? ?? '';
      _activeTournamentId = decoded['activeTournamentId'] as String? ?? '';
      _activeTournamentName = decoded['activeTournamentName'] as String? ?? '';
      _lastWorkingScreen = decoded['lastWorkingScreen'] as String?;
      _lastRaceId = decoded['lastRaceId'] as String?;

      final map = decoded['lastTournamentByOrg'] as Map<String, dynamic>?;
      _lastTournamentByOrg.clear();
      if (map != null) {
        map.forEach((k, v) {
          if (v is String && v.isNotEmpty) {
            _lastTournamentByOrg[k] = v;
          }
        });
      }
      notifyListeners();
    } catch (_) {}
  }

  void _persistSync() {
    try {
      final file = _contextFile;
      if (!file.parent.existsSync()) {
        file.parent.createSync(recursive: true);
      }
      file.writeAsStringSync(
        jsonEncode({
          'currentUserId': _currentUserId,
          'activeOrganizationId': _activeOrganizationId,
          'activeOrganizationName': _activeOrganizationName,
          'activeTournamentId': _activeTournamentId,
          'activeTournamentName': _activeTournamentName,
          'lastTournamentByOrg': _lastTournamentByOrg,
          'lastWorkingScreen': _lastWorkingScreen,
          'lastRaceId': _lastRaceId,
        }),
      );
    } catch (_) {}
  }

  /// Sets the active organization and clears or restores its tournament context.
  void setActiveOrganization(
    Organization org, {
    String? userId,
    List<Tournament> availableTournaments = const [],
  }) {
    _contextRequestEpoch++;
    if (userId != null && userId.isNotEmpty) {
      _currentUserId = userId;
    }
    _activeOrganizationId = org.id;
    _activeOrganizationName = org.name;
    _activeOrganizationLogoUrl = org.logoUrl;
    _activeOrganizationRole = _currentUserId.isNotEmpty
        ? rbacService.getOrgMember(org.id, _currentUserId)?.role
        : null;

    // Clear previous tournament selection first
    _activeTournamentId = '';
    _activeTournamentName = '';
    _activeTournamentRole = null;

    // Attempt to restore org's shared activeTournamentId or last active accessible tournament
    final orgTournaments = availableTournaments
        .where((t) {
          if (t.orgId != org.id || t.isArchived || t.isDeleted) return false;
          if (_currentUserId.isNotEmpty &&
              rbacService.getOrgMember(org.id, _currentUserId) != null) {
            return rbacService.resolveTournamentRole(
                  tournamentId: t.id,
                  organizationId: org.id,
                  userId: _currentUserId,
                  isPrivate: t.isPrivate,
                  tournamentOwnerId: t.ownerId,
                ) !=
                null;
          }
          return !t.isPrivate;
        })
        .toList();
    if (orgTournaments.isNotEmpty) {
      final preferredId = org.activeTournamentId.isNotEmpty
          ? org.activeTournamentId
          : _lastTournamentByOrg[org.id];
      final restored = orgTournaments
          .where((t) => t.id == preferredId)
          .firstOrNull ??
          orgTournaments.first;
      _applyTournament(restored);
    }

    _persistSync();
    notifyListeners();
    if (firestoreService != null) {
      persistToRemoteUserProfile();
    }
  }

  void _applyTournament(Tournament tournament) {
    _activeTournamentId = tournament.id;
    _activeTournamentName = tournament.name;
    _lastTournamentByOrg[tournament.orgId] = tournament.id;
    _activeTournamentRole = _currentUserId.isNotEmpty
        ? rbacService.resolveTournamentRole(
            tournamentId: tournament.id,
            organizationId: tournament.orgId,
            userId: _currentUserId,
          )
        : null;
  }

  /// Sets the active tournament and persists it under its organization.
  void setActiveTournament(Tournament tournament, {String? userId}) {
    _contextRequestEpoch++;
    if (userId != null && userId.isNotEmpty) {
      _currentUserId = userId;
    }
    if (tournament.orgId.isNotEmpty &&
        _activeOrganizationId != tournament.orgId) {
      _activeOrganizationId = tournament.orgId;
    }
    _applyTournament(tournament);
    _persistSync();
    notifyListeners();
    if (firestoreService != null) {
      persistToRemoteUserProfile();
    }
  }

  /// Switches active organization by ID, cancelling stale async work via epoch.
  Future<SmartEntryResolution> switchOrganization({
    required String orgId,
    required List<Organization> organizations,
    required List<Tournament> tournaments,
    String? userId,
  }) async {
    final epoch = ++_contextRequestEpoch;
    _isLoading = true;
    notifyListeners();

    try {
      final org = organizations.where((o) => o.id == orgId).firstOrNull;
      if (epoch != _contextRequestEpoch) {
        return SmartEntryResolution(
          destination: EntryDestination.organizationDashboard,
          organization: org,
        );
      }
      if (org == null) {
        return resolveSmartEntry(
          userId: userId ?? _currentUserId,
          organizations: organizations,
          tournaments: tournaments,
        );
      }

      setActiveOrganization(
        org,
        userId: userId,
        availableTournaments: tournaments,
      );

      final activeTrn = tournaments
          .where((t) => t.id == _activeTournamentId && !t.isClosed)
          .firstOrNull;
      return SmartEntryResolution(
        destination: activeTrn != null
            ? EntryDestination.tournamentDashboard
            : EntryDestination.organizationDashboard,
        organization: org,
        tournament: activeTrn,
      );
    } finally {
      if (epoch == _contextRequestEpoch) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Switches active tournament by ID, refreshing role and clearing stale screen.
  Future<Tournament?> switchTournament({
    required String tournamentId,
    required List<Tournament> tournaments,
  }) async {
    final epoch = ++_contextRequestEpoch;
    _isLoading = true;
    notifyListeners();

    try {
      final target = tournaments
          .where((t) => t.id == tournamentId && !t.isClosed)
          .firstOrNull;
      if (epoch != _contextRequestEpoch || target == null) {
        return null;
      }
      setActiveTournament(target);
      return target;
    } finally {
      if (epoch == _contextRequestEpoch) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  void recordWorkingScreen(String screen, {String? raceId}) {
    _lastWorkingScreen = screen;
    if (raceId != null) {
      _lastRaceId = raceId;
    }
    _persistSync();
  }

  void setNeedsMembershipVerification(bool needsVerification) {
    _needsMembershipVerification = needsVerification;
    notifyListeners();
  }

  void clearActiveContext() {
    _contextRequestEpoch++;
    _activeOrganizationId = '';
    _activeOrganizationName = '';
    _activeOrganizationLogoUrl = null;
    _activeOrganizationRole = null;
    _activeTournamentId = '';
    _activeTournamentName = '';
    _activeTournamentRole = null;
    _lastWorkingScreen = null;
    _lastRaceId = null;
    _persistSync();
    notifyListeners();
  }

  /// Syncs last active organization and tournament from Firestore `users/{userId}`
  /// when local context is empty or belongs to a different user.
  Future<void> syncFromRemoteUserProfile(String userId) async {
    final fs = firestoreService;
    if (fs == null || userId.isEmpty) return;
    final data = await fs.getUserContext(userId);
    if (data == null) return;

    final remoteOrgId = data['lastActiveOrganizationId'] as String? ?? '';
    final remoteTrnId = data['lastActiveTournamentId'] as String? ?? '';

    var changed = false;
    if (_currentUserId != userId) {
      _currentUserId = userId;
      changed = true;
    }
    if (remoteOrgId.isNotEmpty && _activeOrganizationId.isEmpty) {
      _activeOrganizationId = remoteOrgId;
      changed = true;
    }
    if (remoteTrnId.isNotEmpty) {
      if (_activeTournamentId.isEmpty) {
        _activeTournamentId = remoteTrnId;
        changed = true;
      }
      if (remoteOrgId.isNotEmpty && !_lastTournamentByOrg.containsKey(remoteOrgId)) {
        _lastTournamentByOrg[remoteOrgId] = remoteTrnId;
        changed = true;
      }
    }
    if (changed) {
      _persistSync();
      notifyListeners();
    }
  }

  /// Persists the current active organization and tournament to Firestore `users/{userId}`.
  Future<void> persistToRemoteUserProfile({
    List<String>? organizationIds,
    bool clearOrganization = false,
    bool clearTournament = false,
  }) async {
    final fs = firestoreService;
    if (fs == null || _currentUserId.isEmpty) return;
    await fs.saveUserContext(
      userId: _currentUserId,
      lastActiveOrganizationId:
          clearOrganization ? null : _activeOrganizationId,
      lastActiveTournamentId:
          clearTournament ? null : _activeTournamentId,
      organizationIds: organizationIds,
      clearOrganization: clearOrganization,
      clearTournament: clearTournament,
    );
  }

  /// Refreshes authoritative roles and validates that the current context is still accessible.
  SmartEntryResolution refreshActiveContext({
    required List<Organization> organizations,
    required List<Tournament> tournaments,
    String? userId,
  }) {
    return resolveSmartEntry(
      userId: userId ?? _currentUserId,
      organizations: organizations,
      tournaments: tournaments,
    );
  }

  /// Smart Context Resolution (Scenarios A–G).
  SmartEntryResolution resolveSmartEntry({
    required String userId,
    required List<Organization> organizations,
    required List<Tournament> tournaments,
    bool verifyOrgMembershipWithRbac = false,
  }) {
    _currentUserId = userId;

    // Filter organizations the user belongs to (Scenario F: removed user loses access)
    final accessibleOrgs = organizations.where((org) {
      if (org.isPendingDelete || org.status != 'active') return false;
      final rbacMember = rbacService.getOrgMember(org.id, userId);
      if (rbacMember != null) return rbacMember.isActive;
      if (verifyOrgMembershipWithRbac) return false;
      return org.memberIds.contains(userId) ||
          org.adminIds.contains(userId) ||
          org.createdBy == userId ||
          (org.memberIds.isEmpty && org.adminIds.isEmpty);
    }).toList();

    if (accessibleOrgs.isEmpty) {
      clearActiveContext();
      return const SmartEntryResolution(
        destination: EntryDestination.organizationOnboarding,
      );
    }

    // Resolve organization: prefer saved activeOrganizationId if still accessible
    Organization selectedOrg = accessibleOrgs.first;
    String? notice;
    if (_activeOrganizationId.isNotEmpty) {
      final match =
          accessibleOrgs.where((o) => o.id == _activeOrganizationId).firstOrNull;
      if (match != null) {
        selectedOrg = match;
      } else {
        notice = 'Previous organization is no longer accessible.';
      }
    }

    _activeOrganizationId = selectedOrg.id;
    _activeOrganizationName = selectedOrg.name;
    _activeOrganizationLogoUrl = selectedOrg.logoUrl;
    _activeOrganizationRole =
        rbacService.getOrgMember(selectedOrg.id, userId)?.role;

    // Filter non-archived tournaments under selectedOrg that user can access
    final orgTournaments = tournaments.where((t) {
      if (t.orgId != selectedOrg.id || t.isArchived || t.isDeleted) return false;
      if (rbacService.getOrgMember(selectedOrg.id, userId) != null) {
        return rbacService.resolveTournamentRole(
              tournamentId: t.id,
              organizationId: selectedOrg.id,
              userId: userId,
              isPrivate: t.isPrivate,
              tournamentOwnerId: t.ownerId,
            ) !=
            null;
      }
      return !t.isPrivate;
    }).toList();

    // Scenario D: User has organization but no active tournament
    if (orgTournaments.isEmpty) {
      _activeTournamentId = '';
      _activeTournamentName = '';
      _activeTournamentRole = null;
      _persistSync();
      notifyListeners();
      return SmartEntryResolution(
        destination: EntryDestination.organizationDashboard,
        organization: selectedOrg,
        notice: notice,
      );
    }

    // Scenarios A, B, C, E: Prefer org's activeTournamentId, then local preference, then first active
    final preferredTournamentId = selectedOrg.activeTournamentId.isNotEmpty
        ? selectedOrg.activeTournamentId
        : (_activeTournamentId.isNotEmpty
            ? _activeTournamentId
            : _lastTournamentByOrg[selectedOrg.id]);
    final selectedTournament = orgTournaments
            .where((t) => t.id == preferredTournamentId)
            .firstOrNull ??
        orgTournaments.first;

    _applyTournament(selectedTournament);
    _persistSync();
    notifyListeners();

    // Check if last working screen can be safely restored (Section 6)
    final restorable = _resolveRestorableScreen(
      userId: userId,
      org: selectedOrg,
      tournament: selectedTournament,
    );
    if (restorable != null) {
      return SmartEntryResolution(
        destination: EntryDestination.restoredWorkingScreen,
        organization: selectedOrg,
        tournament: selectedTournament,
        workingScreen: restorable.screen,
        raceId: restorable.raceId,
        notice: notice,
      );
    }

    return SmartEntryResolution(
      destination: EntryDestination.tournamentDashboard,
      organization: selectedOrg,
      tournament: selectedTournament,
      notice: notice,
    );
  }

  ({String screen, String? raceId})? _resolveRestorableScreen({
    required String userId,
    required Organization org,
    required Tournament tournament,
  }) {
    final screen = _lastWorkingScreen;
    if (screen == null || screen.isEmpty) return null;

    if (screen == 'scoreboard') {
      return (screen: 'scoreboard', raceId: _lastRaceId);
    }

    final raceId = _lastRaceId;
    if (screen == 'starter' || screen == 'photo_finish') {
      if (raceId == null || raceId.isEmpty) return null;
      final raceExists = tournament.events.any((e) => e.id == raceId);
      if (!raceExists) return null;
      final requiredPerm = screen == 'starter'
          ? HierarchicalPermissions.raceStart
          : HierarchicalPermissions.raceCaptureFinish;
      final allowed = rbacService.evaluatePermission(
        userId: userId,
        organizationId: org.id,
        tournamentId: tournament.id,
        raceId: raceId,
        permission: requiredPerm,
      );
      if (!allowed) return null;
      return (screen: screen, raceId: raceId);
    }

    if (screen == 'results' || screen == 'tournaments' || screen == 'race_control') {
      return (screen: screen, raceId: raceId);
    }
    return null;
  }
}
