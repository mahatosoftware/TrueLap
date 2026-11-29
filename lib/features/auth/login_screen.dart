import 'package:flutter/material.dart';
import 'package:truelap/core/services/firebase_auth_service.dart';
import 'package:truelap/core/theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  final FirebaseAuthService authService;
  final VoidCallback onLoginSuccess;
  final VoidCallback? onNewUserRegistered;

  const LoginScreen({
    super.key,
    required this.authService,
    required this.onLoginSuccess,
    this.onNewUserRegistered,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isRegistering = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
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

  Future<void> _handleEmailAuth() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      setState(() => _errorMessage = 'Please enter both email and password.');
      return;
    }

    if (_isRegistering && _nameController.text.trim().isEmpty) {
      setState(() => _errorMessage = 'Please enter your official full name.');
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
        widget.onNewUserRegistered?.call();
      } else {
        await widget.authService.signInWithEmailAndPassword(email, password);
      }
      widget.onLoginSuccess();
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceFirst(RegExp(r'\[.*?\]\s*'), '');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final userCred = await widget.authService.signInWithGoogle();
      if (userCred != null) {
        if (userCred.additionalUserInfo?.isNewUser == true) {
          widget.onNewUserRegistered?.call();
        }
        widget.onLoginSuccess();
      } else {
        if (mounted) {
          setState(() => _isLoading = false);
        }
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

  Future<void> _handleGuestAccess() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await widget.authService.signInAnonymously();
      widget.onLoginSuccess();
    } catch (e) {
      // In offline environments, still allow entry into local dashboard
      widget.onLoginSuccess();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TrueLapColors.darkBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // App Branding Header
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: TrueLapColors.darkSurface,
                        shape: BoxShape.circle,
                        border: Border.all(color: TrueLapColors.electricBlue, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: TrueLapColors.electricBlue.withOpacity(0.3),
                            blurRadius: 20,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.timer_outlined,
                        color: TrueLapColors.cyanAccent,
                        size: 48,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'TrueLap',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 1.0,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: TrueLapColors.cyanAccent.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: TrueLapColors.cyanAccent),
                        ),
                        child: const Text(
                          'PRO',
                          style: TextStyle(
                            color: TrueLapColors.cyanAccent,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Center(
                    child: Text(
                      'Every Race. Every Result. Fair.',
                      style: TextStyle(
                        color: TrueLapColors.textMuted,
                        fontSize: 14,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),

                  // Auth Card Container
                  Card(
                    color: TrueLapColors.darkSurface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: const BorderSide(color: TrueLapColors.cardBorder),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Tab toggle for Sign In vs Register
                          Container(
                            decoration: BoxDecoration(
                              color: TrueLapColors.darkCard,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: GestureDetector(
                                    key: const Key('tab_sign_in'),
                                    onTap: () => setState(() {
                                      _isRegistering = false;
                                      _errorMessage = null;
                                    }),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      decoration: BoxDecoration(
                                        color: !_isRegistering ? TrueLapColors.electricBlue : Colors.transparent,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Center(
                                        child: Text(
                                          'Sign In',
                                          style: TextStyle(
                                            color: !_isRegistering ? Colors.white : TrueLapColors.textMuted,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: GestureDetector(
                                    key: const Key('tab_register'),
                                    onTap: () => setState(() {
                                      _isRegistering = true;
                                      _errorMessage = null;
                                    }),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(vertical: 10),
                                      decoration: BoxDecoration(
                                        color: _isRegistering ? TrueLapColors.electricBlue : Colors.transparent,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Center(
                                        child: Text(
                                          'Register',
                                          style: TextStyle(
                                            color: _isRegistering ? Colors.white : TrueLapColors.textMuted,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          if (_errorMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: TrueLapColors.crimsonAbort.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: TrueLapColors.crimsonAbort),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline, color: TrueLapColors.crimsonAbort, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _errorMessage!,
                                      style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          if (_isRegistering) ...[
                            TextField(
                              key: const Key('input_register_name'),
                              controller: _nameController,
                              style: const TextStyle(color: Colors.white, fontSize: 14),
                              decoration: const InputDecoration(
                                labelText: 'Full Official Name',
                                prefixIcon: Icon(Icons.person, color: TrueLapColors.textMuted, size: 20),
                                filled: true,
                                fillColor: TrueLapColors.darkCard,
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<UserRole>(
                              key: const Key('dropdown_register_role'),
                              value: _selectedRole,
                              dropdownColor: TrueLapColors.darkCard,
                              style: const TextStyle(color: Colors.white, fontSize: 13),
                              decoration: const InputDecoration(
                                labelText: 'Assigned Role',
                                prefixIcon: Icon(Icons.badge, color: TrueLapColors.textMuted, size: 20),
                                filled: true,
                                fillColor: TrueLapColors.darkCard,
                                border: OutlineInputBorder(),
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              ),
                              items: const [
                                DropdownMenuItem(value: UserRole.referee, child: Text('Chief Referee')),
                                DropdownMenuItem(value: UserRole.judge, child: Text('Finish Line Judge')),
                                DropdownMenuItem(value: UserRole.starter, child: Text('Starter Official')),
                                DropdownMenuItem(value: UserRole.eventDirector, child: Text('Event Director')),
                                DropdownMenuItem(value: UserRole.timekeeper, child: Text('Timekeeper')),
                              ],
                              onChanged: (role) {
                                if (role != null) setState(() => _selectedRole = role);
                              },
                            ),
                            const SizedBox(height: 12),
                          ],

                          TextField(
                            key: const Key('input_email'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            style: const TextStyle(color: Colors.white, fontSize: 14),
                            decoration: const InputDecoration(
                              labelText: 'Official Email',
                              prefixIcon: Icon(Icons.email, color: TrueLapColors.textMuted, size: 20),
                              filled: true,
                              fillColor: TrueLapColors.darkCard,
                              border: OutlineInputBorder(),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            ),
                          ),
                          const SizedBox(height: 12),

                          TextField(
                            key: const Key('input_password'),
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            style: const TextStyle(color: Colors.white, fontSize: 14),
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock, color: TrueLapColors.textMuted, size: 20),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword ? Icons.visibility : Icons.visibility_off,
                                  color: TrueLapColors.textMuted,
                                  size: 20,
                                ),
                                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                              ),
                              filled: true,
                              fillColor: TrueLapColors.darkCard,
                              border: const OutlineInputBorder(),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Email Auth Button
                          ElevatedButton(
                            key: const Key('btn_sign_in_submit'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: TrueLapColors.electricBlue,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: _isLoading ? null : _handleEmailAuth,
                            child: _isLoading
                                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : Text(
                                    _isRegistering ? 'Create Official Account' : 'Sign In',
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                  ),
                          ),
                          const SizedBox(height: 16),

                          // Divider
                          Row(
                            children: const [
                              Expanded(child: Divider(color: TrueLapColors.cardBorder)),
                              Padding(
                                padding: EdgeInsets.symmetric(horizontal: 12),
                                child: Text('OR', style: TextStyle(color: TrueLapColors.textMuted, fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                              Expanded(child: Divider(color: TrueLapColors.cardBorder)),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Google Sign-In Button
                          OutlinedButton.icon(
                            key: const Key('btn_google_sign_in'),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: TrueLapColors.cardBorder),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              backgroundColor: TrueLapColors.darkCard,
                            ),
                            icon: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.g_mobiledata, color: Colors.blue, size: 22),
                            ),
                            label: const Text(
                              'Sign in with Google',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            onPressed: _isLoading ? null : _handleGoogleSignIn,
                          ),
                          const SizedBox(height: 12),

                          // Guest / Scoreboard Mode Button
                          TextButton(
                            key: const Key('btn_guest_entry'),
                            onPressed: _isLoading ? null : _handleGuestAccess,
                            child: const Text(
                              'Continue as Guest / Scoreboard Viewer',
                              style: TextStyle(color: TrueLapColors.cyanAccent, fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),
                  const Center(
                    child: Text(
                      'TrueLap Cloud • Firebase truelap-prod Live Sync',
                      style: TextStyle(fontSize: 11, color: TrueLapColors.textMuted),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
