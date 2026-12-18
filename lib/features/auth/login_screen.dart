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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? TrueLapColors.darkBackground : TrueLapColors.mainBackground;
    final surfaceColor = isDark ? TrueLapColors.darkSurface : TrueLapColors.surface;
    final borderColor = isDark ? TrueLapColors.cardBorder : TrueLapColors.divider;
    final titleColor = isDark ? TrueLapColors.textWhite : TrueLapColors.primaryText;
    final mutedColor = isDark ? TrueLapColors.textMuted : TrueLapColors.secondaryText;
    final inputFill = isDark ? TrueLapColors.darkCard : TrueLapColors.mainBackground;

    return Scaffold(
      backgroundColor: bgColor,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isDark
                ? [TrueLapColors.darkBackground, TrueLapColors.darkSurface]
                : [
                    TrueLapColors.pastelBlue.withValues(alpha: 0.7),
                    TrueLapColors.mainBackground,
                    TrueLapColors.pastelTeal.withValues(alpha: 0.55),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Wireframe App Branding Header
                  Center(
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [TrueLapColors.primaryBlue, TrueLapColors.secondaryTeal],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: TrueLapColors.primaryBlue.withValues(alpha: 0.28),
                            blurRadius: 22,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.directions_run_rounded,
                        color: Colors.white,
                        size: 46,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'TrueLap',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                          color: isDark ? Colors.white : TrueLapColors.royalPurple,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: TrueLapColors.lavenderTint,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: TrueLapColors.lavenderBorder),
                        ),
                        child: const Text(
                          'PRO',
                          style: TextStyle(
                            color: TrueLapColors.violetPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text(
                      'Every Race. Every Result. Fair.',
                      style: TextStyle(
                        color: mutedColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Auth Card Container
                  Card(
                    color: surfaceColor,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(color: borderColor),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Get Started',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: titleColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Organize races, record timings and manage tournaments.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: mutedColor, fontSize: 12),
                          ),
                          const SizedBox(height: 16),
                          // Tab toggle for Sign In vs Register
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: isDark ? TrueLapColors.darkCard : TrueLapColors.lavenderTint,
                              borderRadius: BorderRadius.circular(12),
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
                                        color: !_isRegistering ? TrueLapColors.violetPrimary : Colors.transparent,
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: Center(
                                        child: Text(
                                          'Sign In',
                                          style: TextStyle(
                                            color: !_isRegistering ? Colors.white : mutedColor,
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
                                        color: _isRegistering ? TrueLapColors.violetPrimary : Colors.transparent,
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: Center(
                                        child: Text(
                                          'Register',
                                          style: TextStyle(
                                            color: _isRegistering ? Colors.white : mutedColor,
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
                          const SizedBox(height: 18),

                          if (_errorMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: TrueLapColors.crimsonAbort.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: TrueLapColors.crimsonAbort),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.error_outline, color: TrueLapColors.crimsonAbort, size: 18),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _errorMessage!,
                                      style: const TextStyle(color: TrueLapColors.crimsonAbort, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],

                          if (_isRegistering) ...[
                            TextField(
                              key: const Key('input_register_name'),
                              controller: _nameController,
                              style: TextStyle(color: titleColor, fontSize: 14),
                              decoration: InputDecoration(
                                labelText: 'Full Official Name',
                                prefixIcon: Icon(Icons.person, color: mutedColor, size: 20),
                                filled: true,
                                fillColor: inputFill,
                                border: const OutlineInputBorder(),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              ),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<UserRole>(
                              key: const Key('dropdown_register_role'),
                              value: _selectedRole,
                              dropdownColor: surfaceColor,
                              style: TextStyle(color: titleColor, fontSize: 13),
                              decoration: InputDecoration(
                                labelText: 'Assigned Role',
                                prefixIcon: Icon(Icons.badge, color: mutedColor, size: 20),
                                filled: true,
                                fillColor: inputFill,
                                border: const OutlineInputBorder(),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                            style: TextStyle(color: titleColor, fontSize: 14),
                            decoration: InputDecoration(
                              labelText: 'Official Email',
                              prefixIcon: Icon(Icons.email, color: mutedColor, size: 20),
                              filled: true,
                              fillColor: inputFill,
                              border: const OutlineInputBorder(),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            ),
                          ),
                          const SizedBox(height: 12),

                          TextField(
                            key: const Key('input_password'),
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            style: TextStyle(color: titleColor, fontSize: 14),
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: Icon(Icons.lock, color: mutedColor, size: 20),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword ? Icons.visibility : Icons.visibility_off,
                                  color: mutedColor,
                                  size: 20,
                                ),
                                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                              ),
                              filled: true,
                              fillColor: inputFill,
                              border: const OutlineInputBorder(),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Email Auth Button
                          ElevatedButton(
                            key: const Key('btn_sign_in_submit'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: TrueLapColors.violetPrimary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                            children: [
                              Expanded(child: Divider(color: borderColor)),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                child: Text('or', style: TextStyle(color: mutedColor, fontSize: 12, fontWeight: FontWeight.w500)),
                              ),
                              Expanded(child: Divider(color: borderColor)),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Google Sign-In Button
                          OutlinedButton.icon(
                            key: const Key('btn_google_sign_in'),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: borderColor),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              backgroundColor: surfaceColor,
                            ),
                            icon: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.g_mobiledata, color: TrueLapColors.violetPrimary, size: 22),
                            ),
                            label: Text(
                              'Sign in with Google',
                              style: TextStyle(color: titleColor, fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            onPressed: _isLoading ? null : _handleGoogleSignIn,
                          ),
                          const SizedBox(height: 12),

                          // Guest / Scoreboard Mode Button
                          OutlinedButton(
                            key: const Key('btn_guest_entry'),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: TrueLapColors.lavenderBorder),
                              foregroundColor: TrueLapColors.violetPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _isLoading ? null : _handleGuestAccess,
                            child: const Text(
                              'Continue as Guest / Scoreboard Viewer',
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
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
    ),
    );
  }
}
