import 'package:flutter/material.dart';
import 'package:truelap/core/services/firebase_auth_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

class AuthDialog extends StatefulWidget {
  final FirebaseAuthService authService;
  final VoidCallback? onAuthSuccess;
  final VoidCallback? onSyncRequested;

  const AuthDialog({
    super.key,
    required this.authService,
    this.onAuthSuccess,
    this.onSyncRequested,
  });

  static Future<void> show(
    BuildContext context, {
    required FirebaseAuthService authService,
    VoidCallback? onAuthSuccess,
    VoidCallback? onSyncRequested,
  }) {
    return showDialog(
      context: context,
      builder: (_) => AuthDialog(
        authService: authService,
        onAuthSuccess: onAuthSuccess,
        onSyncRequested: onSyncRequested,
      ),
    );
  }

  @override
  State<AuthDialog> createState() => _AuthDialogState();
}

class _AuthDialogState extends State<AuthDialog> {
  bool _isRegistering = false;
  bool _isLoading = false;
  String? _errorMessage;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  UserRole _selectedRole = UserRole.referee;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      setState(() => _errorMessage = 'Please enter email and password.');
      return;
    }

    if (_isRegistering && _nameController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Please enter your full official name.');
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (_isRegistering) {
        await widget.authService.registerWithEmailAndPassword(
          email: email,
          password: password,
          displayName: _nameController.text.trim(),
          initialRole: _selectedRole,
        );
      } else {
        await widget.authService.signInWithEmailAndPassword(email, password);
      }

      if (mounted) {
        Navigator.of(context).pop();
        widget.onAuthSuccess?.call();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceFirst(RegExp(r'\[.*?\]\s*'), '');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleAnonymousGuest() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await widget.authService.signInAnonymously();
      if (mounted) {
        Navigator.of(context).pop();
        widget.onAuthSuccess?.call();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceFirst(RegExp(r'\[.*?\]\s*'), '');
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = widget.authService.currentUser;

    return Dialog(
      backgroundColor: TrueLapColors.darkSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: TrueLapColors.cardBorder),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: currentUser != null ? _buildSignedInView(currentUser) : _buildAuthForm(),
        ),
      ),
    );
  }

  Widget _buildSignedInView(dynamic user) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: TrueLapColors.electricBlue.withOpacity(0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.verified_user, color: TrueLapColors.electricBlue, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('OFFICIAL PROFILE', style: TextStyle(color: TrueLapColors.textMuted, fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.bold)),
                  Text(
                    user.displayName ?? user.email ?? 'Official',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: TrueLapColors.darkCard,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: TrueLapColors.cardBorder),
          ),
          child: Column(
            children: [
              _buildDetailRow('Email / Identity', user.email ?? 'Anonymous Official'),
              const Divider(color: TrueLapColors.cardBorder, height: 16),
              _buildDetailRow('User UID', (user.uid as String).substring(0, 12) + '...'),
              const Divider(color: TrueLapColors.cardBorder, height: 16),
              _buildDetailRow('Firebase Project', 'truelap-prod'),
              const Divider(color: TrueLapColors.cardBorder, height: 16),
              _buildDetailRow('Firestore Mode', 'Production Live'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          key: const Key('btn_sync_firestore_dialog'),
          style: ElevatedButton.styleFrom(
            backgroundColor: TrueLapColors.emeraldVerified,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          icon: const Icon(Icons.cloud_upload, size: 18),
          label: const Text('SYNC ALL COMPETITION DATA TO FIRESTORE', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          onPressed: () {
            Navigator.of(context).pop();
            widget.onSyncRequested?.call();
          },
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: TrueLapColors.cardBorder),
                ),
                child: const Text('Close'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () async {
                  await widget.authService.signOut();
                  if (mounted) setState(() {});
                },
                icon: const Icon(Icons.logout, size: 16),
                label: const Text('Sign Out'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: TrueLapColors.crimsonAbort,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: TrueLapColors.textMuted, fontSize: 12)),
        Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
      ],
    );
  }

  Widget _buildAuthForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.security, color: TrueLapColors.electricBlue, size: 24),
            const SizedBox(width: 10),
            Text(
              _isRegistering ? 'Register Competition Official' : 'Official Sign In',
              style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'TrueLap Cloud — Project: truelap-prod',
          style: TextStyle(color: TrueLapColors.cyanAccent, fontSize: 11, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 16),
        if (_errorMessage != null) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: TrueLapColors.crimsonAbort.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: TrueLapColors.crimsonAbort),
            ),
            child: Text(
              _errorMessage!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_isRegistering) ...[
          TextField(
            controller: _nameController,
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: const InputDecoration(
              labelText: 'Full Official Name',
              prefixIcon: Icon(Icons.badge, color: TrueLapColors.textMuted),
              filled: true,
              fillColor: TrueLapColors.darkCard,
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<UserRole>(
            value: _selectedRole,
            dropdownColor: TrueLapColors.darkCard,
            decoration: const InputDecoration(
              labelText: 'Assigned Role',
              prefixIcon: Icon(Icons.admin_panel_settings, color: TrueLapColors.textMuted),
              filled: true,
              fillColor: TrueLapColors.darkCard,
            ),
            items: const [
              DropdownMenuItem(value: UserRole.referee, child: Text('Chief Referee', style: TextStyle(color: Colors.white))),
              DropdownMenuItem(value: UserRole.judge, child: Text('Finish Line Judge', style: TextStyle(color: Colors.white))),
              DropdownMenuItem(value: UserRole.starter, child: Text('Starter Official', style: TextStyle(color: Colors.white))),
              DropdownMenuItem(value: UserRole.timekeeper, child: Text('Manual Timekeeper', style: TextStyle(color: Colors.white))),
              DropdownMenuItem(value: UserRole.eventDirector, child: Text('Event Director', style: TextStyle(color: Colors.white))),
            ],
            onChanged: (role) {
              if (role != null) setState(() => _selectedRole = role);
            },
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: const InputDecoration(
            labelText: 'Email Address',
            prefixIcon: Icon(Icons.email, color: TrueLapColors.textMuted),
            filled: true,
            fillColor: TrueLapColors.darkCard,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _passwordController,
          obscureText: true,
          style: const TextStyle(color: Colors.white, fontSize: 14),
          decoration: const InputDecoration(
            labelText: 'Password',
            prefixIcon: Icon(Icons.lock, color: TrueLapColors.textMuted),
            filled: true,
            fillColor: TrueLapColors.darkCard,
          ),
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: _isLoading ? null : _handleSubmit,
          style: ElevatedButton.styleFrom(
            backgroundColor: TrueLapColors.electricBlue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          child: _isLoading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(_isRegistering ? 'Create Official Account' : 'Sign In to TrueLap'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _isLoading ? null : _handleAnonymousGuest,
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: TrueLapColors.cardBorder),
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          child: const Text('Continue as Guest / Scoreboard Viewer', style: TextStyle(color: TrueLapColors.textMuted)),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => setState(() => _isRegistering = !_isRegistering),
          child: Text(
            _isRegistering ? 'Already have an account? Sign In' : 'Need an official account? Register here',
            style: const TextStyle(color: TrueLapColors.cyanAccent, fontSize: 12),
          ),
        ),
      ],
    );
  }
}
