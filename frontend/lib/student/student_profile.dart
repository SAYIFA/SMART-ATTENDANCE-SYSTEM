import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import '../widgets/camera_verify_dialog.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';

import '../services/api_service.dart';
import '../models/student_profile_model.dart';
import '../services/api_exception.dart';
import '../utils/permission_utils.dart';
import '../utils/auth_utils.dart';
import 'student_dashboard.dart';

class StudentProfileScreen extends StatefulWidget {
  final bool isMandatory;
  const StudentProfileScreen({super.key, this.isMandatory = false});

  @override
  State<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends State<StudentProfileScreen> {
  // Theme Colors
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFAF6F1);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color softNude = Color(0xFFE8D5C4);
  static const Color successGreen = Color(0xFF2E7D32);
  static const Color errorRed = Color(0xFFD32F2F);

  StudentProfileModel? _profile;
  bool _isLoading = true;
  bool _isRegistering = false;
  String _registerStatus = '';
  String? _errorMessage;

  // Profile Edit fields
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  bool _isSaving = false;
  String? _profileError;
  String? _profileSuccess;

  @override
  void initState() {
    super.initState();
    _fetchProfile();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _fetchProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final profile = await ApiService.getStudentProfile();
      if (mounted) {
        setState(() {
          _profile = profile;
          _emailController.text = profile.email;
          _phoneController.text = profile.phone;
          _isLoading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        if (e.statusCode == 401) {
          AuthUtils.forceLogout();
        } else {
          setState(() {
            _errorMessage = e.message;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        String errorMsg;
        final errStr = e.toString().toLowerCase();
        if (errStr.contains('socketexception') ||
            errStr.contains('connection refused') ||
            errStr.contains('network')) {
          errorMsg =
              'Server unreachable. Make sure your phone and computer are on the same Wi-Fi network.';
        } else if (errStr.contains('timeout')) {
          errorMsg = 'Request timed out. Please try again.';
        } else if (errStr.contains('type') ||
            errStr.contains('cast') ||
            errStr.contains('null')) {
          errorMsg =
              'Invalid response format from server. Please contact support.';
        } else {
          errorMsg = 'Failed to load profile: $e';
        }
        setState(() {
          _errorMessage = errorMsg;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleReRegister() async {
    final attemptsLeft = 3 - (_profile?.registrationCount ?? 0);
    if (attemptsLeft <= 0) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text(
            'Limit Reached',
            style: TextStyle(color: errorRed, fontWeight: FontWeight.bold),
          ),
          content: const Text(
            'You have reached the maximum of 3 face registration attempts. Please contact Admin to reset your attempts.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(
          'Re-Register Face?',
          style: TextStyle(color: darkBrown, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'This will delete your current face data and force a fresh registration with 20 high-accuracy samples. '
          'Use this if you are having trouble marking attendance.',
          style: TextStyle(color: mutedBrown),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: mutedBrown)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: errorRed,
              elevation: 0,
            ),
            child: const Text(
              'Start Fresh Registration',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        setState(() => _isLoading = true);
        await ApiService.deleteFaceData();
        await _fetchProfile();
        if (mounted) _handleAddFace();
      } on ApiException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.message), backgroundColor: errorRed),
          );
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _updateProfile() async {
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();

    if (email.isEmpty || phone.isEmpty) {
      setState(() => _profileError = 'Both email and phone are mandatory.');
      return;
    }

    // Basic email validation
    if (!RegExp(
      r"^[a-zA-Z0-9.a-zA-Z0-9.!#$%&'*+-/=?^_`{|}~]+@[a-zA-Z0-9]+\.[a-zA-Z]+",
    ).hasMatch(email)) {
      setState(() => _profileError = 'Please enter a valid email.');
      return;
    }

    setState(() {
      _isSaving = true;
      _profileError = null;
      _profileSuccess = null;
    });

    try {
      await ApiService.updateProfile(email: email, phone: phone);
      if (mounted) {
        setState(() {
          _isSaving = false;
          _profileSuccess = 'Profile updated successfully!';
          // Refresh profile data to ensure Model is synced
          _profile = _profile!.copyWith(email: email, phone: phone);

          if (widget.isMandatory) {
            // Wait a moment then go to dashboard
            Future.delayed(const Duration(seconds: 1), () {
              if (mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        StudentDashboard(studentName: _profile!.name),
                  ),
                );
              }
            });
          }
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _profileError = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _profileError = 'Failed to update profile. Please try again.';
        });
      }
    }
  }

  /// Platform-aware face capture:
  /// - On Web/Desktop (no camera plugin): uses image_picker — single image
  /// - On Mobile (Android/iOS): uses camera plugin for multi-frame auto-capture
  Future<void> _handleAddFace() async {
    // First, check if camera plugin is available (fails on Web & Windows desktop)
    bool cameraAvailable = false;
    if (!kIsWeb) {
      try {
        final cameras = await availableCameras();
        cameraAvailable = cameras.isNotEmpty;
      } catch (_) {
        // Camera plugin not available on this platform
        cameraAvailable = false;
      }
    }

    if (!mounted) return;

    if (cameraAvailable) {
      // ── MOBILE: Use centralized CameraVerifyDialog for multi-frame capture ──
      final hasPermission = await PermissionUtils.requestCamera(context);
      if (!hasPermission) return;

      if (!mounted) return;

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => CameraVerifyDialog(
          isRegistrationMode: true,
          onCapture: (_) {},
          onMultiCapture: (files) async {
            List<Uint8List> frames = [];
            for (var f in files) {
              frames.add(await f.readAsBytes());
            }
            _uploadFaceMulti(frames);
          },
        ),
      );
    } else {
      // ── WEB / DESKTOP FALLBACK: Use image_picker ──
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null) return;
      final imageBytes = await picked.readAsBytes();
      final fileName = picked.name;

      if (!mounted) return;

      // Confirm Dialog with image preview
      final bool? confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm Face Registration'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Is this photo clear and visible?'),
              const SizedBox(height: 12),
              SizedBox(
                height: 200,
                width: 200,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(imageBytes, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'This photo will be used for attendance verification.\nMultiple registrations are NOT allowed.',
                style: TextStyle(fontSize: 12, color: errorRed),
                textAlign: TextAlign.center,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Retake'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: primaryBrown),
              child: const Text('Upload'),
            ),
          ],
        ),
      );

      if (confirm != true) return;
      _uploadFaceSingle(imageBytes, fileName);
    }
  }

  /// Upload a single image (Web fallback)
  Future<void> _uploadFaceSingle(Uint8List imageBytes, String fileName) async {
    setState(() {
      _isRegistering = true;
      _registerStatus = 'Uploading...';
    });

    try {
      await ApiService.registerFace(imageBytes, fileName);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Face Registered Successfully!'),
            backgroundColor: successGreen,
          ),
        );
        _fetchProfile();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: errorRed,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Upload failed. Please try again.'),
            backgroundColor: errorRed,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRegistering = false;
          _registerStatus = '';
        });
      }
    }
  }

  /// Upload multiple captured frames
  Future<void> _uploadFaceMulti(List<Uint8List> frames) async {
    setState(() {
      _isRegistering = true;
      _registerStatus = 'Registering face...';
    });

    try {
      await ApiService.registerFaceMulti(frames);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Face registered successfully! ✅'),
            backgroundColor: successGreen,
            duration: Duration(seconds: 3),
          ),
        );
        _fetchProfile();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: errorRed,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Face not detected clearly. Please try again in better lighting.',
            ),
            backgroundColor: errorRed,
            duration: Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isRegistering = false;
          _registerStatus = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.isMandatory) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: errorRed.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: errorRed.withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: errorRed),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'MANDATORY UPDATE: Please provide your email and phone number to access the dashboard.',
                          style: TextStyle(
                            color: errorRed,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
              _buildHeader(),
              const SizedBox(height: 32),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(color: primaryBrown),
                      )
                    : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _errorMessage!,
                              style: const TextStyle(color: errorRed),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: _fetchProfile,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryBrown,
                              ),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : _buildProfileContent(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Profile',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w600,
                color: darkBrown,
                letterSpacing: 0.5,
              ),
            ),
            if (_profile != null)
              Text(
                'Hi, ${_profile!.name.split(' ').first}',
                style: const TextStyle(fontSize: 16, color: mutedBrown),
              ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: const BoxDecoration(
            color: softNude,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.person_rounded,
            color: primaryBrown,
            size: 28,
          ),
        ),
      ],
    );
  }

  Widget _buildProfileContent() {
    if (_profile == null) return const SizedBox.shrink();

    return SingleChildScrollView(
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: primaryBrown.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text(
                      _profile!.name.isNotEmpty
                          ? _profile!.name[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: primaryBrown,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  _profile!.name,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: darkBrown,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  _profile!.regNo,
                  style: const TextStyle(
                    fontSize: 14,
                    color: mutedBrown,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 24),
                _buildDetailRow('Department', _profile!.department),
                const Divider(height: 24, color: softNude),
                _buildDetailRow('Year', _profile!.year),
                const Divider(height: 24, color: softNude),
                _buildDetailRow('Role', _profile!.role.toUpperCase()),

                const SizedBox(height: 32),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Contact Information',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: primaryBrown,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Email Field
                _buildEditableField(
                  controller: _emailController,
                  label: 'Email Address',
                  icon: Icons.email_outlined,
                  hint: 'Enter your institutional email',
                ),
                const SizedBox(height: 16),

                // Phone Field
                _buildEditableField(
                  controller: _phoneController,
                  label: 'Phone Number',
                  icon: Icons.phone_outlined,
                  hint: 'Enter your phone number',
                ),

                if (_profileError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _profileError!,
                    style: const TextStyle(
                      color: errorRed,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],

                if (_profileSuccess != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _profileSuccess!,
                    style: const TextStyle(
                      color: successGreen,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],

                const SizedBox(height: 24),

                // Save Button
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : _updateProfile,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: darkBrown,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text(
                            'SAVE CONTACT INFO',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _profile!.faceRegistered
                  ? successGreen.withValues(alpha: 0.1)
                  : softNude.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _profile!.faceRegistered
                    ? successGreen.withValues(alpha: 0.3)
                    : primaryBrown.withValues(alpha: 0.2),
              ),
            ),
            child: Column(
              children: [
                Icon(
                  _profile!.faceRegistered
                      ? Icons.check_circle_rounded
                      : Icons.face_retouching_natural_rounded,
                  size: 40,
                  color: _profile!.faceRegistered ? successGreen : primaryBrown,
                ),
                const SizedBox(height: 12),
                Text(
                  _profile!.faceRegistered
                      ? 'Face Registered'
                      : 'Face Not Registered',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: _profile!.faceRegistered ? successGreen : darkBrown,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _profile!.faceRegistered
                      ? 'You are all set for attendance marking.'
                      : (_profile!.registrationCount ?? 0) >= 3
                      ? 'Registration limit reached (3/3). Contact Admin.'
                      : 'Register your face to start marking attendance via facial recognition.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color:
                        (_profile!.registrationCount ?? 0) >= 3 &&
                            !_profile!.faceRegistered
                        ? errorRed
                        : mutedBrown.withValues(alpha: 0.8),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                if (_profile!.registrationCount != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: (_profile!.registrationCount ?? 0) >= 3
                          ? errorRed.withValues(alpha: 0.1)
                          : primaryBrown.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Attempts Used: ${_profile!.registrationCount}/3',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: (_profile!.registrationCount ?? 0) >= 3
                            ? errorRed
                            : primaryBrown,
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                if (!_profile!.faceRegistered)
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed:
                          (_isRegistering ||
                              (_profile!.registrationCount ?? 0) >= 3)
                          ? null
                          : _handleAddFace,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: (_profile!.registrationCount ?? 0) >= 3
                            ? mutedBrown
                            : primaryBrown,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: _isRegistering
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : Icon(
                              (_profile!.registrationCount ?? 0) >= 3
                                  ? Icons.lock_outline
                                  : Icons.camera_alt_rounded,
                              color: Colors.white,
                            ),
                      label: Text(
                        _isRegistering
                            ? _registerStatus
                            : (_profile!.registrationCount ?? 0) >= 3
                            ? 'Limit Reached'
                            : 'Start Registration',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  )
                else
                  Column(
                    children: [
                      Text(
                        'Stored Samples: ${_profile!.embeddingCount}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: mutedBrown,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed:
                              (_isRegistering ||
                                  (_profile!.registrationCount ?? 0) >= 3)
                              ? null
                              : _handleReRegister,
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: (_profile!.registrationCount ?? 0) >= 3
                                  ? mutedBrown
                                  : errorRed,
                              width: 1.2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: Icon(
                            Icons.refresh_rounded,
                            color: (_profile!.registrationCount ?? 0) >= 3
                                ? mutedBrown
                                : errorRed,
                            size: 20,
                          ),
                          label: Text(
                            (_profile!.registrationCount ?? 0) >= 3
                                ? 'LIMIT REACHED'
                                : 'RE-REGISTER FACE',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: (_profile!.registrationCount ?? 0) >= 3
                                  ? mutedBrown
                                  : errorRed,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 14, color: mutedBrown)),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: darkBrown,
          ),
        ),
      ],
    );
  }

  Widget _buildEditableField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String hint,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: mutedBrown,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: backgroundColor.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: softNude),
          ),
          child: TextField(
            controller: controller,
            style: const TextStyle(
              fontSize: 14,
              color: darkBrown,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(color: Colors.grey, fontSize: 14),
              prefixIcon: Icon(icon, color: primaryBrown, size: 20),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
