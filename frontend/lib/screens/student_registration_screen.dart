import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
// camera import is safe — it's only *used* behind !kIsWeb guards.
// On Web, the camera classes are simply never instantiated.
import 'package:camera/camera.dart';
import '../login_ui.dart';
import '../widgets/camera_verify_dialog.dart';

/// Student Registration Screen with nude/brown theme
///
/// CROSS-PLATFORM IMAGE HANDLING:
///   - Web:     Uses ImagePicker → Uint8List → Image.memory()
///   - Mobile:  Uses Camera plugin → Uint8List → Image.memory()
///   - Desktop: Uses Camera plugin → Uint8List → Image.memory()
///
/// Image.file(File(...)) is NEVER used — avoids dart:io crash on Web.
class StudentRegistrationScreen extends StatefulWidget {
  const StudentRegistrationScreen({super.key});

  @override
  State<StudentRegistrationScreen> createState() =>
      _StudentRegistrationScreenState();
}

class _StudentRegistrationScreenState extends State<StudentRegistrationScreen> {
  // Theme Colors
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color inputFieldColor = Color(0xFFFFFFFF);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color iconColor = Color(0xFFB8A99A);
  static const Color errorColor = Color(0xFFD32F2F);
  static const Color successColor = Color(0xFF4CAF50);
  static const Color cardColor = Color(0xFFFAF6F1);

  // Form controllers
  final _registerNumberController = TextEditingController();
  final _studentNameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String? _selectedDepartment;
  bool _isPasswordVisible = false;
  bool _isConfirmPasswordVisible = false;
  bool _isLoading = false;

  // Permissions & Face
  bool _isLocationEnabled = false;
  bool _faceRegistered = false;

  // ── Cross-platform image storage ──
  // We ALWAYS store the captured image as Uint8List bytes.
  // This works on Web + Mobile + Desktop — no dart:io File needed.
  Uint8List? _capturedImageBytes;

  // ── Mobile-only camera state ──
  // These are ONLY used when !kIsWeb. On Web, the camera plugin
  // is never instantiated.
  CameraController? _cameraController;
  final bool _isCameraInitialized = false;
  final bool _isCapturing = false;
  final int _capturedImages = 0;
  final int _maxImages = 30;
  Timer? _captureTimer;

  final List<String> _departments = [
    'Computer Science',
    'Electronics',
    'Mechanical',
    'Civil',
    'Electrical',
    'Information Technology',
  ];

  @override
  void dispose() {
    _registerNumberController.dispose();
    _studentNameController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _cameraController?.dispose();
    _captureTimer?.cancel();
    super.dispose();
  }

  // Helper to check form validity for enabling button
  bool get _isFormValid {
    return _registerNumberController.text.length >= 3 &&
        _studentNameController.text.isNotEmpty &&
        _passwordController.text.isNotEmpty &&
        _passwordController.text == _confirmPasswordController.text &&
        _faceRegistered &&
        _isLocationEnabled;
  }

  String? get _validationMessage {
    if (_registerNumberController.text.trim().length < 3) {
      return 'Register number must be at least 3 characters';
    }
    if (_studentNameController.text.trim().isEmpty) {
      return 'Please enter your name';
    }
    if (_passwordController.text.isEmpty) {
      return 'Please enter a password';
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      return 'Passwords do not match';
    }
    if (!_isLocationEnabled) {
      return 'Please enable location permission';
    }
    if (!_faceRegistered) {
      return 'Please complete face registration';
    }
    return null;
  }

  // --- Location Logic (Simulated) ---
  void _toggleLocationPermission() {
    setState(() {
      _isLocationEnabled = !_isLocationEnabled;
    });
    if (_isLocationEnabled) {
      HapticFeedback.lightImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Location permission granted 📍'),
          backgroundColor: successColor,
          duration: const Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // FACE REGISTRATION — Platform-Aware
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// Entry point for face registration. Routes to the correct
  /// implementation based on platform.
  Future<void> _startFaceRegistration() async {
    if (_faceRegistered) return;

    if (kIsWeb) {
      await _captureForWeb();
    } else {
      await _captureForMobile();
    }
  }

  /// WEB: Use ImagePicker (opens browser camera / file dialog).
  /// Returns Uint8List — no dart:io involved.
  Future<void> _captureForWeb() async {
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (picked == null) return; // User cancelled

      final bytes = await picked.readAsBytes();

      if (!mounted) return;

      setState(() {
        _capturedImageBytes = bytes;
        _faceRegistered = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Face captured successfully ✅'),
          backgroundColor: successColor,
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      _showError('Failed to capture face: $e');
    }
  }

  /// MOBILE/DESKTOP: Use camera plugin for live preview + auto-capture.
  Future<void> _captureForMobile() async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => CameraVerifyDialog(
        onCapture: (XFile file) async {
          final bytes = await file.readAsBytes();
          setState(() {
            _capturedImageBytes = bytes;
            _faceRegistered = true;
          });
          // Note: Registrations usually require high-quality single capture or
          // specific processing. Handled here by updating state seamlessly.
        },
      ),
    );
  }

  // legacy capture methods removed in favor of CameraVerifyDialog

  // --- Sign Up Logic ---
  Future<void> _handleSignUp() async {
    final validationError = _validationMessage;
    if (validationError != null) {
      _showError(validationError);
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Simulate API call
      await Future.delayed(const Duration(seconds: 2));

      if (!mounted) return;

      // Show success
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.white),
              SizedBox(width: 8),
              Text('Account created successfully!'),
            ],
          ),
          backgroundColor: successColor,
          duration: Duration(seconds: 2),
        ),
      );

      // Navigate to Login after short delay
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return;

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (e) {
      _showError('Registration failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: errorColor,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 24),
                    _buildInputField(
                      controller: _registerNumberController,
                      label: 'Register Number',
                      hint: 'Enter your register number',
                      icon: Icons.badge_outlined,
                      isRequired: true,
                    ),
                    const SizedBox(height: 16),
                    _buildInputField(
                      controller: _studentNameController,
                      label: 'Student Name',
                      hint: 'Enter your full name',
                      icon: Icons.person_outline_rounded,
                    ),
                    const SizedBox(height: 16),
                    _buildDropdownField(),
                    const SizedBox(height: 16),
                    _buildInputField(
                      controller: _passwordController,
                      label: 'Password',
                      hint: 'Create a password',
                      icon: Icons.lock_outline_rounded,
                      isPassword: true,
                      isPasswordVisible: _isPasswordVisible,
                      onTogglePassword: () => setState(
                        () => _isPasswordVisible = !_isPasswordVisible,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildInputField(
                      controller: _confirmPasswordController,
                      label: 'Confirm Password',
                      hint: 'Confirm password',
                      icon: Icons.lock_outline_rounded,
                      isPassword: true,
                      isPasswordVisible: _isConfirmPasswordVisible,
                      onTogglePassword: () => setState(
                        () => _isConfirmPasswordVisible =
                            !_isConfirmPasswordVisible,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Permission & Face Section
                    _buildLocationPermission(),
                    const SizedBox(height: 16),
                    _buildFaceRegistration(),

                    const SizedBox(height: 32),
                    _buildSignUpButton(),
                    const SizedBox(height: 24),
                    _buildLoginLink(),
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: cardColor,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 20,
                color: darkBrown,
              ),
            ),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Text(
              'Student Registration',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: darkBrown,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationPermission() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _isLocationEnabled
            ? successColor.withValues(alpha: 0.1)
            : cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isLocationEnabled ? successColor : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _isLocationEnabled
                  ? successColor
                  : primaryBrown.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.location_on_rounded,
              color: _isLocationEnabled ? Colors.white : primaryBrown,
              size: 24,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Location Permission',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: darkBrown,
                    fontSize: 16,
                  ),
                ),
                Text(
                  _isLocationEnabled
                      ? 'Permission granted'
                      : 'Required for attendance',
                  style: TextStyle(
                    color: _isLocationEnabled ? successColor : mutedBrown,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: _isLocationEnabled,
            onChanged: (val) => _toggleLocationPermission(),
            activeThumbColor: successColor,
            activeTrackColor: successColor.withValues(alpha: 0.2),
          ),
        ],
      ),
    );
  }

  /// Face Registration section — platform-aware.
  ///
  /// WEB:    Tap to open ImagePicker → shows preview via Image.memory()
  /// MOBILE: Tap to start camera → auto-capture → shows preview via Image.memory()
  ///
  /// Image.file() is NEVER called — avoids the Web red screen crash.
  Widget _buildFaceRegistration() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          const Row(
            children: [
              Icon(
                Icons.face_retouching_natural_rounded,
                color: primaryBrown,
                size: 24,
              ),
              SizedBox(width: 12),
              Text(
                'Face Registration',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: darkBrown,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: _faceRegistered ? null : _startFaceRegistration,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _faceRegistered
                    ? successColor.withValues(alpha: 0.1)
                    : cardColor,
                border: Border.all(
                  color: _faceRegistered
                      ? successColor
                      : _isCapturing
                      ? primaryBrown
                      : iconColor.withValues(alpha: 0.4),
                  width: 3,
                ),
              ),
              child: ClipOval(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // ── Camera preview (mobile only, never on Web) ──
                    if (!kIsWeb &&
                        _isCameraInitialized &&
                        _cameraController != null)
                      CameraPreview(_cameraController!)
                    // ── Captured image preview (cross-platform via Image.memory) ──
                    else if (_faceRegistered && _capturedImageBytes != null)
                      Image.memory(
                        _capturedImageBytes!,
                        fit: BoxFit.cover,
                        width: 160,
                        height: 160,
                      )
                    // ── Success check (no preview available) ──
                    else if (_faceRegistered)
                      const Icon(
                        Icons.check_rounded,
                        color: successColor,
                        size: 48,
                      )
                    // ── Initial state: tap to start ──
                    else
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            kIsWeb
                                ? Icons.upload_file_rounded
                                : Icons.camera_alt_rounded,
                            size: 44,
                            color: iconColor,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            kIsWeb ? 'Tap to capture' : 'Tap to scan',
                            style: const TextStyle(
                              color: mutedBrown,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),

                    // ── Progress indicator (mobile auto-capture) ──
                    if (_isCapturing)
                      CircularProgressIndicator(
                        value: _capturedImages / _maxImages,
                        strokeWidth: 4,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          primaryBrown,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_faceRegistered)
            const Text(
              'Face successfully added ✅',
              style: TextStyle(
                color: successColor,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSignUpButton() {
    // Enable button only if form is strictly valid
    final isEnabled = _isFormValid && !_isLoading;

    return SizedBox(
      height: 56,
      child: ElevatedButton(
        onPressed: isEnabled ? _handleSignUp : null,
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
                'SIGN UP',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool isRequired = false,
    bool isPassword = false,
    bool isPasswordVisible = false,
    VoidCallback? onTogglePassword,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: darkBrown,
              ),
            ),
            if (isRequired)
              const Text(' *', style: TextStyle(color: errorColor)),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: inputFieldColor,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: TextField(
            controller: controller,
            obscureText: isPassword && !isPasswordVisible,
            onChanged: (_) => setState(() {}), // Refresh for validation
            style: const TextStyle(color: darkBrown),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(color: iconColor, fontSize: 14),
              prefixIcon: Icon(icon, color: iconColor, size: 20),
              suffixIcon: isPassword
                  ? IconButton(
                      icon: Icon(
                        isPasswordVisible
                            ? Icons.visibility
                            : Icons.visibility_off,
                        color: iconColor,
                      ),
                      onPressed: onTogglePassword,
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDropdownField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Department',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: darkBrown,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: inputFieldColor,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: DropdownButtonFormField<String>(
            initialValue: _selectedDepartment,
            hint: const Text('Select', style: TextStyle(color: iconColor)),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.business_rounded, color: iconColor),
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
            items: _departments
                .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                .toList(),
            onChanged: (v) => setState(() => _selectedDepartment = v),
          ),
        ),
      ],
    );
  }

  Widget _buildLoginLink() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          "Already have an account? ",
          style: TextStyle(color: mutedBrown),
        ),
        GestureDetector(
          onTap: () => Navigator.pop(context),
          child: const Text(
            "Sign In",
            style: TextStyle(color: primaryBrown, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
