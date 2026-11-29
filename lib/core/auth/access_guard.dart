import 'package:flutter/material.dart';
import 'package:truelap/core/auth/authorization_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

/// A declarative widget that conditionally renders or disables actions based on permissions.
class PermissionGuard extends StatelessWidget {
  final String permission;
  final Widget child;
  final Widget? fallback;
  final bool disableInsteadOfHide;
  final AuthorizationService authorizationService;

  const PermissionGuard({
    super.key,
    required this.permission,
    required this.child,
    this.fallback,
    this.disableInsteadOfHide = false,
    required this.authorizationService,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: authorizationService,
      builder: (context, _) {
        final hasAccess = authorizationService.hasPermission(permission);

        if (hasAccess) {
          return child;
        }

        if (disableInsteadOfHide) {
          return Tooltip(
            message: 'You do not have permission ($permission) to perform this action.',
            child: Opacity(
              opacity: 0.35,
              child: AbsorbPointer(
                absorbing: true,
                child: child,
              ),
            ),
          );
        }

        return fallback ?? const SizedBox.shrink();
      },
    );
  }
}

/// Standalone Access Denied screen for protected routes.
class AccessDeniedScreen extends StatelessWidget {
  final String requiredPermission;
  final String? resourceName;

  const AccessDeniedScreen({
    super.key,
    required this.requiredPermission,
    this.resourceName,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TrueLapColors.darkBackground,
      appBar: AppBar(
        title: const Text('Access Denied'),
      ),
      body: SafeArea(
        top: false,
        child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_person, size: 64, color: Colors.redAccent),
              ),
              const SizedBox(height: 24),
              const Text(
                'UNAUTHORIZED ACCESS',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                resourceName != null
                    ? 'You do not hold authorized credentials for "$resourceName".'
                    : 'Your active organization or event role does not grant permission to this view.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 15),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: TrueLapColors.darkSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: TrueLapColors.cardBorder),
                ),
                child: Text(
                  'Required: $requiredPermission',
                  style: const TextStyle(fontFamily: 'monospace', color: TrueLapColors.cyanAccent, fontSize: 13),
                ),
              ),
              const SizedBox(height: 32),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: TrueLapColors.electricBlue,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Return to Authorized Dashboard'),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}
