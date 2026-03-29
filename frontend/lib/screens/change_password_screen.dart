import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/api_exception.dart';
import '../services/auth_storage.dart';

/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// Change Password Screen
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
///
/// Shown on first login when [must_change_password] is true.
/// User cannot bypass this screen — they must set a new password
/// before accessing the dashboard.
class ChangePasswordScreen extends StatefulWidget {
  final String role;
  final String displayName;
  final Widget dashboard;

  const ChangePasswordScreen({
    super.key,
    required this.role,
    required this.displayName,
    required this.dashboard,
  });

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _oldPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isOldPasswordVisible = false;
  bool _isNewPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;
  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  // Theme Colors
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFFFFFF);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color iconColor = Color(0xFFB8A99A);
  static const Color errorColor = Color(0xFFD32F2F);
  static const Color successColor = Color(0xFF388E3C);

  @override
  void dispose() {
    _oldPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  bool get _isFormValid {
    return _oldPasswordController.text.isNotEmpty &&
        _newPasswordController.text.length >= 6 &&
        _newPasswordController.text == _confirmPasswordController.text;
  }

  Future<void> _handleChangePassword() async {
    setState(() {
      _errorMessage = null;
      _successMessage = null;
    });

    if (_newPasswordController.text != _confirmPasswordController.text) {
      setState(() => _errorMessage = 'New passwords do not match.');
      return;
    }

    if (_newPasswordController.text.length < 6) {
      setState(
        () => _errorMessage = 'New password must be at least 6 characters.',
      );
      return;
    }

    if (_oldPasswordController.text == _newPasswordController.text) {
      setState(
        () => _errorMessage =
            'New password must be different from current password.',
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      await ApiService.changePassword(
        oldPassword: _oldPasswordController.text,
        newPassword: _newPasswordController.text,
      );

      // Clear the flag in local storage
      await AuthStorage.clearPasswordChangeFlag();

      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _successMessage = 'Password changed successfully! Redirecting...';
      });

      // Navigate to dashboard after brief delay
      await Future.delayed(const Duration(seconds: 1));

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => widget.dashboard),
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
        _errorMessage = 'Something went wrong. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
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

                // Lock Icon
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: primaryBrown.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(
                    Icons.lock_reset_rounded,
                    size: 44,
                    color: primaryBrown,
                  ),
                ),
                const SizedBox(height: 24),

                // Header
                const Text(
                  'CHANGE PASSWORD',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: darkBrown,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Welcome, ${widget.displayName}!',
                  style: const TextStyle(
                    fontSize: 16,
                    color: mutedBrown,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'You must change your default password\nbefore continuing.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: mutedBrown),
                ),
                const SizedBox(height: 40),

                // Current Password
                _buildPasswordField(
                  controller: _oldPasswordController,
                  hintText: 'Current Password',
                  icon: Icons.lock_outline_rounded,
                  isVisible: _isOldPasswordVisible,
                  onToggle: () => setState(
                    () => _isOldPasswordVisible = !_isOldPasswordVisible,
                  ),
                ),
                const SizedBox(height: 16),

                // New Password
                _buildPasswordField(
                  controller: _newPasswordController,
                  hintText: 'New Password (min. 6 characters)',
                  icon: Icons.lock_rounded,
                  isVisible: _isNewPasswordVisible,
                  onToggle: () => setState(
                    () => _isNewPasswordVisible = !_isNewPasswordVisible,
                  ),
                ),
                const SizedBox(height: 16),

                // Confirm Password
                _buildPasswordField(
                  controller: _confirmPasswordController,
                  hintText: 'Confirm New Password',
                  icon: Icons.lock_rounded,
                  isVisible: _isConfirmPasswordVisible,
                  onToggle: () => setState(
                    () =>
                        _isConfirmPasswordVisible = !_isConfirmPasswordVisible,
                  ),
                ),

                // Error Message
                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  _buildMessageBox(_errorMessage!, errorColor),
                ],

                // Success Message
                if (_successMessage != null) ...[
                  const SizedBox(height: 16),
                  _buildMessageBox(_successMessage!, successColor),
                ],

                const SizedBox(height: 32),

                // Submit Button
                _buildSubmitButton(),

                const SizedBox(height: 40),

                // Security Note
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.security_rounded,
                      size: 14,
                      color: iconColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Choose a strong, unique password',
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

  Widget _buildPasswordField({
    required TextEditingController controller,
    required String hintText,
    required IconData icon,
    required bool isVisible,
    required VoidCallback onToggle,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardColor,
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
        obscureText: !isVisible,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(color: darkBrown, fontWeight: FontWeight.w500),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: const TextStyle(color: iconColor),
          prefixIcon: Icon(icon, color: iconColor, size: 22),
          suffixIcon: IconButton(
            icon: Icon(
              isVisible ? Icons.visibility : Icons.visibility_off,
              color: iconColor,
              size: 22,
            ),
            onPressed: onToggle,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 18,
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBox(String message, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            color == errorColor
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() {
    final isEnabled = _isFormValid && !_isLoading;

    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: isEnabled ? _handleChangePassword : null,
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
                'UPDATE PASSWORD',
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
