import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/api_exception.dart';
import '../utils/auth_utils.dart';
import 'teacher_dashboard.dart';

class TeacherProfileScreen extends StatefulWidget {
  final bool isMandatory;
  const TeacherProfileScreen({super.key, this.isMandatory = false});

  @override
  State<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends State<TeacherProfileScreen> {
  // Theme Colors
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFAF6F1);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color avatarBg = Color(0xFFD4C4B5);
  static const Color softNude = Color(0xFFE8D5C4);
  static const Color borderBrown = Color(0xFFD4C4B5);
  static const Color errorRed = Color(0xFFD32F2F);
  static const Color successGreen = Color(0xFF2E7D32);

  Map<String, dynamic>? _profile;
  bool _isLoading = true;
  String? _errorMessage;

  // Edit fields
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
      final profile = await ApiService.getUserProfile();
      if (mounted) {
        setState(() {
          _profile = profile;
          _emailController.text = (profile['email'] ?? '').toString();
          _phoneController.text = (profile['phone'] ?? '').toString();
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
        setState(() {
          _errorMessage = 'Failed to load profile: $e';
          _isLoading = false;
        });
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
          if (_profile != null) {
            _profile!['email'] = email;
            _profile!['phone'] = phone;
          }

          if (widget.isMandatory) {
            // Wait a moment then go to dashboard
            Future.delayed(const Duration(seconds: 1), () {
              if (mounted) {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(
                    builder: (_) => TeacherDashboard(
                      teacherName: (_profile?['name'] ?? '').toString(),
                    ),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        leading: widget.isMandatory
            ? null
            : IconButton(
                icon: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.arrow_back_ios_new,
                    color: darkBrown,
                    size: 18,
                  ),
                ),
                onPressed: () => Navigator.pop(context),
              ),
        title: const Text(
          'Profile',
          style: TextStyle(
            color: darkBrown,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryBrown))
          : _errorMessage != null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(_errorMessage!, style: const TextStyle(color: errorRed)),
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
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                children: [
                  if (widget.isMandatory) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: errorRed.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: errorRed.withValues(alpha: 0.3),
                        ),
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
                  // Profile Avatar
                  _buildProfileAvatar(),

                  const SizedBox(height: 24),

                  // Teacher Name
                  Text(
                    _profile?['name'] ?? 'N/A',
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: darkBrown,
                      letterSpacing: 0.3,
                    ),
                  ),

                  const SizedBox(height: 4),

                  Text(
                    'Faculty - ${_profile?['department'] ?? 'N/A'}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: mutedBrown.withValues(alpha: 0.9),
                    ),
                  ),

                  const SizedBox(height: 32),

                  // Profile Details Card
                  _buildProfileDetailsCard(),
                ],
              ),
            ),
    );
  }

  Widget _buildProfileAvatar() {
    return Container(
      width: 100,
      height: 100,
      decoration: BoxDecoration(
        color: avatarBg,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: primaryBrown.withValues(alpha: 0.2),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: const Icon(Icons.person_rounded, color: primaryBrown, size: 50),
    );
  }

  Widget _buildProfileDetailsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildDetailRow(
            icon: Icons.badge_outlined,
            label: 'Employee ID',
            value: _profile?['reg_no'] ?? 'N/A',
          ),
          _buildDivider(),
          _buildDetailRow(
            icon: Icons.school_outlined,
            label: 'Department',
            value: _profile?['department'] ?? 'N/A',
          ),
          _buildDivider(),
          _buildDetailRow(
            icon: Icons.person_pin_outlined,
            label: 'Role',
            value: (_profile?['role'] ?? 'N/A').toString().toUpperCase(),
          ),

          const SizedBox(height: 24),
          const Divider(color: softNude, thickness: 1.5),
          const SizedBox(height: 24),

          const Text(
            'CONTACT INFORMATION',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: primaryBrown,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 16),

          _buildEditableField(
            controller: _emailController,
            label: 'Email',
            icon: Icons.email_outlined,
            hint: 'Enter your email',
          ),
          const SizedBox(height: 16),
          _buildEditableField(
            controller: _phoneController,
            label: 'Phone',
            icon: Icons.phone_outlined,
            hint: 'Enter your phone',
          ),

          if (_profileError != null) ...[
            const SizedBox(height: 12),
            Text(
              _profileError!,
              style: const TextStyle(color: errorRed, fontSize: 13),
            ),
          ],
          if (_profileSuccess != null) ...[
            const SizedBox(height: 12),
            Text(
              _profileSuccess!,
              style: const TextStyle(color: successGreen, fontSize: 13),
            ),
          ],

          const SizedBox(height: 24),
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
                      'SAVE PROFILE CHANGES',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
            ),
          ),
        ],
      ),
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
          style: TextStyle(
            fontSize: 12,
            color: mutedBrown.withValues(alpha: 0.8),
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

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: softNude.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: primaryBrown, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: mutedBrown.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: darkBrown,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDivider() {
    return Divider(color: borderBrown.withValues(alpha: 0.4), height: 1);
  }
}
