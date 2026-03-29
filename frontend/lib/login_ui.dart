import 'package:flutter/material.dart';

import 'student/student_dashboard.dart';
import 'teacher/teacher_dashboard.dart';
import 'student/student_profile.dart';
import 'teacher/teacher_profile.dart';
import 'screens/change_password_screen.dart';
import 'services/api_service.dart';
import 'services/api_exception.dart';
import 'services/auth_storage.dart';
import 'screens/forgot_password_screen.dart';
import 'screens/reset_password_screen.dart';

/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// Login Screen (LOGIN-ONLY — No Registration)
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
///
/// SYSTEM POLICY:
///   - Only login is allowed. No self-registration.
///   - Accounts are created by admin via Django Admin panel.
///   - First login forces password change.
///   - After login, redirects based on role: student → StudentDashboard,
///     teacher → TeacherDashboard.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _regNumberController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isPasswordVisible = false;
  bool _isLoading = false;
  String? _errorMessage;
  bool _checkingAutoLogin = true;

  // Theme Colors (Nude/Brown Palette)
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color inputFieldColor = Color(0xFFFFFFFF);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color iconColor = Color(0xFFB8A99A);
  static const Color errorColor = Color(0xFFD32F2F);

  @override
  void initState() {
    super.initState();
    _checkAutoLogin();
  }

  @override
  void dispose() {
    _regNumberController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  /// Check if user is already logged in (has valid JWT)
  Future<void> _checkAutoLogin() async {
    try {
      final user = await AuthStorage.getSavedUser();
      if (user != null && mounted) {
        final displayName = user.name.isEmpty ? user.regNo : user.name;
        _navigateAfterLogin(
          user.role,
          displayName,
          user.mustChangePassword,
          user.mustResetPassword,
          email: user.email,
          phone: user.phone,
        );
      }
    } catch (_) {
      // Token expired or invalid — show login screen
    } finally {
      if (mounted) {
        setState(() => _checkingAutoLogin = false);
      }
    }
  }

  bool get _isFormValid {
    return _regNumberController.text.trim().isNotEmpty &&
        _passwordController.text.isNotEmpty;
  }

  void _handleLogin() async {
    setState(() => _errorMessage = null);

    if (!_isFormValid) return;

    setState(() => _isLoading = true);

    try {
      // ── Call real backend API ──
      final user = await ApiService.login(
        _regNumberController.text.trim(),
        _passwordController.text,
      );

      if (!mounted) return;
      setState(() => _isLoading = false);

      final displayName = user.name.isEmpty ? user.regNo : user.name;
      _navigateAfterLogin(
        user.role,
        displayName,
        user.mustChangePassword,
        user.mustResetPassword,
        email: user.email,
        phone: user.phone,
        faceRegistered: user.faceRegistered,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Login failed. Please check your connection and try again.';
      });
    }
  }

  /// Navigate based on role + password change requirement
  ///
  /// SECURITY: Admin role is blocked entirely on the frontend.
  /// Admin operations are handled exclusively via Django Admin panel.
  void _navigateAfterLogin(
    String role,
    String displayName,
    bool mustChangePassword,
    bool mustResetPassword, {
    String? email,
    String? phone,
    bool? faceRegistered,
  }) async {
    // ── SECURITY GUARD: Block admin access ──────────────────────────
    if (role == 'admin') {
      await AuthStorage.clearAll();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = null;
      });
      _showAdminBlockedDialog();
      return;
    }

    // PART 8: FORCE RESET FLOW
    if (mustResetPassword) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const ResetPasswordScreen()),
      );
      return;
    }

    // Determine the target dashboard and profile screens
    Widget dashboard;
    Widget profileScreen;

    switch (role) {
      case 'student':
        dashboard = StudentDashboard(studentName: displayName);
        profileScreen = const StudentProfileScreen(isMandatory: true);
        break;
      case 'teacher':
        dashboard = TeacherDashboard(teacherName: displayName);
        profileScreen = const TeacherProfileScreen(isMandatory: true);
        break;
      default:
        setState(() => _errorMessage = 'Unknown user role: $role');
        return;
    }

    // PART 9: PROFILE & FACE REQUIREMENT (MANDATORY)
    // If Email or Phone is missing OR Face is not registered → redirect to profile
    bool isProfileIncomplete =
        (email == null || email.isEmpty) || (phone == null || phone.isEmpty);

    bool needsFaceRegistration = role == 'student' && faceRegistered == false;

    if (isProfileIncomplete || needsFaceRegistration) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => profileScreen),
      );
      return;
    }

    // If must change password (first login) → show password change screen
    if (mustChangePassword) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ChangePasswordScreen(
            role: role,
            displayName: displayName,
            dashboard: dashboard,
          ),
        ),
      );
      return;
    }

    // Otherwise → go directly to dashboard
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => dashboard),
    );
  }

  /// Shows a blocking dialog when an admin user tries to login from the app
  void _showAdminBlockedDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: const Color(0xFFD32F2F).withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.admin_panel_settings_rounded,
            color: Color(0xFFD32F2F),
            size: 32,
          ),
        ),
        title: const Text(
          'Access Restricted',
          style: TextStyle(
            color: Color(0xFF5D4037),
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Admin access is available only in the backend system.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF8D7B6C),
                fontSize: 14,
                height: 1.5,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Please use the Django Admin panel to manage the system.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFF8D7B6C),
                fontSize: 13,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFA67B5B),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'OK',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Show loading while checking auto-login
    if (_checkingAutoLogin) {
      return const Scaffold(
        backgroundColor: backgroundColor,
        body: Center(child: CircularProgressIndicator(color: primaryBrown)),
      );
    }

    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 40),

                // Icon / Logo
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: primaryBrown.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(
                    Icons.school_rounded,
                    size: 44,
                    color: primaryBrown,
                  ),
                ),
                const SizedBox(height: 24),

                // Header
                const Text(
                  'LOGIN',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: darkBrown,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Sign in using your register number',
                  style: TextStyle(fontSize: 15, color: mutedBrown),
                ),
                const SizedBox(height: 48),

                // Inputs
                _buildInputField(
                  controller: _regNumberController,
                  hintText: 'Register Number',
                  icon: Icons.badge_outlined,
                ),
                const SizedBox(height: 16),
                _buildInputField(
                  controller: _passwordController,
                  hintText: 'Password',
                  icon: Icons.lock_outline_rounded,
                  isPassword: true,
                ),

                // Forgot Password Link
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ForgotPasswordScreen(),
                        ),
                      );
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: primaryBrown,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    child: const Text(
                      'Forgot Password?',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),

                // Error Message
                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: errorColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: errorColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: errorColor,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: errorColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 32),

                // Login Button
                _buildLoginButton(),

                const SizedBox(height: 24),

                // Institutional Notice (replaces registration link)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: primaryBrown.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: mutedBrown,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Contact your institution admin for account access',
                          style: TextStyle(
                            color: mutedBrown,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 40),

                // Security Note
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.lock_outline, size: 14, color: iconColor),
                    const SizedBox(width: 6),
                    Text(
                      'Your credentials are securely encrypted',
                      style: TextStyle(color: iconColor, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    bool isPassword = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: inputFieldColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        obscureText: isPassword && !_isPasswordVisible,
        onChanged: (_) => setState(() {}), // Trigger rebuild for button state
        style: const TextStyle(color: darkBrown, fontWeight: FontWeight.w500),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(color: iconColor),
          prefixIcon: Icon(icon, color: iconColor, size: 22),
          suffixIcon: isPassword
              ? IconButton(
                  icon: Icon(
                    _isPasswordVisible
                        ? Icons.visibility
                        : Icons.visibility_off,
                    color: iconColor,
                    size: 22,
                  ),
                  onPressed: () =>
                      setState(() => _isPasswordVisible = !_isPasswordVisible),
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 18,
          ),
        ),
      ),
    );
  }

  Widget _buildLoginButton() {
    final isEnabled = _isFormValid && !_isLoading;

    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: isEnabled ? _handleLogin : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryBrown,
          disabledBackgroundColor: primaryBrown.withValues(alpha: 0.5),
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white.withValues(alpha: 0.8),
          elevation: isEnabled ? 4 : 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isLoading
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : const Text(
                'LOGIN',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
      ),
    );
  }
}
