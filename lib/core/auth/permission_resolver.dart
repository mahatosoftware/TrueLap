import 'package:truelap/core/auth/auth_models.dart';
import 'package:truelap/core/auth/permission_registry.dart';

class PermissionResolver {
  /// Evaluates whether a user has authorization for a specific action on a resource.
  static bool evaluate({
    required UserProfile? user,
    required OrganizationMembership? orgMembership,
    EventMembership? eventMembership,
    List<CustomRole> customRoles = const [],
    ResourceType resourceType = ResourceType.organization,
    String? resourceId,
    required String permissionId,
  }) {
    // 1. Authenticated user and account status validation
    if (user == null || !user.isActive) {
      return false;
    }

    // 2. Platform Super Admin has universal access
    if (user.isPlatformSuperAdmin) {
      return true;
    }

    // 3. Organization membership check
    if (orgMembership == null || !orgMembership.isActive) {
      return false;
    }

    // 4. Separation of Duties enforcement:
    // Administrative roles (Owner/Admin) CANNOT seal official sporting results (result.approve)
    // unless they hold an accredited CHIEF_JUDGE role for that specific event.
    if (permissionId == TrueLapPermissions.resultApprove) {
      if (eventMembership == null || !eventMembership.isActive) {
        return false;
      }
      if (!eventMembership.roleIds.contains('CHIEF_JUDGE')) {
        return false;
      }
    }

    // 5. Resource-level assignment scoping (if event-scoped)
    if (eventMembership != null && resourceId != null) {
      if (!eventMembership.assignedResources.isAuthorizedFor(
        type: resourceType,
        resourceId: resourceId,
      )) {
        return false; // Action out of assigned resource scope (e.g. assigned only to Heat 1)
      }
    }

    // 6. Aggregate granted permissions from Organization Roles
    final Set<String> grantedPermissions = {};

    for (final roleId in orgMembership.roleIds) {
      final defaultGrants = TrueLapPermissions.defaultOrganizationRolePermissions[roleId];
      if (defaultGrants != null) {
        grantedPermissions.addAll(defaultGrants);
      }

      // Check custom roles defined at organization level
      for (final customRole in customRoles) {
        if (customRole.roleId == roleId && customRole.isActive) {
          grantedPermissions.addAll(customRole.permissionIds);
        }
      }
    }

    // 7. Aggregate granted permissions from Event Roles
    if (eventMembership != null && eventMembership.isActive) {
      for (final roleId in eventMembership.roleIds) {
        final defaultGrants = TrueLapPermissions.defaultEventRolePermissions[roleId];
        if (defaultGrants != null) {
          grantedPermissions.addAll(defaultGrants);
        }

        // Check custom roles defined at event level
        for (final customRole in customRoles) {
          if (customRole.roleId == roleId && customRole.isActive) {
            grantedPermissions.addAll(customRole.permissionIds);
          }
        }
      }
    }

    // 8. Explicit permission resolution
    return grantedPermissions.contains(permissionId);
  }
}
