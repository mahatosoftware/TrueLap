import 'package:flutter/foundation.dart';
import 'package:truelap/core/auth/auth_models.dart';
import 'package:truelap/core/auth/membership_repository.dart';
import 'package:truelap/core/auth/permission_resolver.dart';

class AuthorizationService extends ChangeNotifier {
  final MembershipRepository _membershipRepository;

  UserProfile? _currentUser;
  String? _activeOrganizationId;
  String? _activeEventId;

  // Cached resolved permissions for currently active context
  final Set<String> _cachedActivePermissions = {};

  AuthorizationService({
    required MembershipRepository repo,
    UserProfile? initialUser,
    String? initialOrganizationId,
    String? initialEventId,
  })  : _membershipRepository = repo,
        _currentUser = initialUser,
        _activeOrganizationId = initialOrganizationId,
        _activeEventId = initialEventId {
    _refreshPermissions();
  }

  UserProfile? get currentUser => _currentUser;
  String? get activeOrganizationId => _activeOrganizationId;
  String? get activeEventId => _activeEventId;
  Set<String> get activePermissions => Set.unmodifiable(_cachedActivePermissions);

  void setCurrentUser(UserProfile? user) {
    _currentUser = user;
    _refreshPermissions();
  }

  void switchOrganization(String organizationId) {
    _activeOrganizationId = organizationId;
    _activeEventId = null; // Clear event when org changes
    _refreshPermissions();
  }

  void switchEvent(String eventId) {
    _activeEventId = eventId;
    _refreshPermissions();
  }

  /// Core authorization method evaluating permissions against exact context and resources.
  Future<bool> authorize({
    required String permissionId,
    String? organizationId,
    String? eventId,
    ResourceType resourceType = ResourceType.organization,
    String? resourceId,
  }) async {
    final user = _currentUser;
    if (user == null || !user.isActive) return false;

    final targetOrgId = organizationId ?? _activeOrganizationId;
    if (targetOrgId == null) return false;

    final targetEventId = eventId ?? _activeEventId;

    final orgMembership = await _membershipRepository.getOrganizationMembership(
      organizationId: targetOrgId,
      userId: user.userId,
    );

    EventMembership? eventMembership;
    if (targetEventId != null) {
      eventMembership = await _membershipRepository.getEventMembership(
        organizationId: targetOrgId,
        eventId: targetEventId,
        userId: user.userId,
      );
    }

    final customRoles = await _membershipRepository.getCustomRoles(targetOrgId);

    return PermissionResolver.evaluate(
      user: user,
      orgMembership: orgMembership,
      eventMembership: eventMembership,
      customRoles: customRoles,
      resourceType: resourceType,
      resourceId: resourceId,
      permissionId: permissionId,
    );
  }

  /// Synchronous fast-check against currently cached permissions.
  bool hasPermission(
    String permissionId, {
    ResourceType resourceType = ResourceType.organization,
    String? resourceId,
  }) {
    if (_currentUser == null || !_currentUser!.isActive) return false;
    if (_currentUser!.isPlatformSuperAdmin) return true;

    return _cachedActivePermissions.contains(permissionId);
  }

  Future<void> _refreshPermissions() async {
    _cachedActivePermissions.clear();
    final user = _currentUser;
    final orgId = _activeOrganizationId;

    if (user == null || !user.isActive || orgId == null) {
      notifyListeners();
      return;
    }

    if (user.isPlatformSuperAdmin) {
      // Platform super admin inherits all
      notifyListeners();
      return;
    }

    final orgMembership = await _membershipRepository.getOrganizationMembership(
      organizationId: orgId,
      userId: user.userId,
    );

    EventMembership? eventMembership;
    if (_activeEventId != null) {
      eventMembership = await _membershipRepository.getEventMembership(
        organizationId: orgId,
        eventId: _activeEventId!,
        userId: user.userId,
      );
    }

    final customRoles = await _membershipRepository.getCustomRoles(orgId);

    // Populate cached permissions
    if (orgMembership != null && orgMembership.isActive) {
      // Pre-compute granted permissions
      final dummyEvent = eventMembership;
      for (final p in [
        'organization.read',
        'organization.update',
        'organization.members.manage',
        'event.read',
        'event.create',
        'event.update',
        'event.publish',
        'participant.read',
        'participant.import',
        'race.configure',
        'heat.generate',
        'heat.start',
        'timing.start',
        'timing.stop',
        'judge.review',
        'judge.approve',
        'result.read',
        'result.calculate',
        'result.approve',
        'result.publish',
        'display.read',
        'display.control',
        'team.read',
        'audit.read',
      ]) {
        if (PermissionResolver.evaluate(
          user: user,
          orgMembership: orgMembership,
          eventMembership: dummyEvent,
          customRoles: customRoles,
          permissionId: p,
        )) {
          _cachedActivePermissions.add(p);
        }
      }
    }

    notifyListeners();
  }
}
