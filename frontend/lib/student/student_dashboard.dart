import 'package:flutter/material.dart';
import 'mark_attendance.dart';
import 'view_attendance.dart';
import 'student_profile.dart';
import '../utils/auth_utils.dart';
import '../services/api_service.dart';
import '../models/student_profile_model.dart';

class StudentDashboard extends StatefulWidget {
  final String studentName;

  const StudentDashboard({super.key, this.studentName = 'John Smith'});

  @override
  State<StudentDashboard> createState() => _StudentDashboardState();
}

class _StudentDashboardState extends State<StudentDashboard> {
  // Theme Colors
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color avatarBg = Color(0xFFD4C4B5);
  static const Color successColor = Color(0xFF4CAF50);
  static const Color errorColor = Color(0xFFD32F2F);

  StudentProfileModel? _profile;

  @override
  void initState() {
    super.initState();
    _fetchProfile();
  }

  Future<void> _fetchProfile() async {
    try {
      final profile = await ApiService.getStudentProfile();
      if (mounted) {
        setState(() {
          _profile = profile;
        });
      }
    } catch (e) {
      // Handle error gracefully if needed
    }
  }

  void _handleMarkAttendance() {
    if (_profile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Checking profile status...')),
      );
      return;
    }

    if (!_profile!.faceRegistered) {
      _showRegistrationRequiredDialog();
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MarkAttendanceScreen(profile: _profile),
      ),
    );
  }

  void _showRegistrationRequiredDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Registration Required'),
        content: const Text(
          'You must register your face before you can mark attendance. '
          'Would you like to go to your profile now?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Later'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const StudentProfileScreen()),
              ).then((_) => _fetchProfile());
            },
            style: ElevatedButton.styleFrom(backgroundColor: primaryBrown),
            child: const Text(
              'Go to Profile',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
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
              _buildHeader(context),
              const SizedBox(height: 20),
              _buildStatusBadges(),
              const SizedBox(height: 30),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    _buildDashboardButton(
                      title: 'Mark Attendance',
                      icon: Icons.qr_code_scanner_rounded,
                      onTap: _handleMarkAttendance,
                    ),
                    const SizedBox(height: 20),
                    _buildDashboardButton(
                      title: 'View Attendance',
                      icon: Icons.calendar_month_rounded,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const ViewAttendanceScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _buildLogoutButton(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Welcome,',
              style: TextStyle(fontSize: 16, color: mutedBrown),
            ),
            const SizedBox(height: 4),
            Text(
              widget.studentName,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w600,
                color: darkBrown,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const StudentProfileScreen()),
          ).then((_) => _fetchProfile()),
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: avatarBg,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(
              Icons.person_rounded,
              color: primaryBrown,
              size: 28,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBadges() {
    final isRegistered = _profile?.faceRegistered ?? false;
    return Row(
      children: [
        _buildBadge(
          icon: isRegistered
              ? Icons.face_retouching_natural
              : Icons.face_outlined,
          label: isRegistered ? 'Face Registered' : 'Not Registered',
          isActive: isRegistered,
        ),
        const SizedBox(width: 12),
        _buildBadge(
          icon: Icons.location_on,
          label: 'Location Enabled',
          isActive: true,
        ),
      ],
    );
  }

  Widget _buildBadge({
    required IconData icon,
    required String label,
    bool isActive = false,
  }) {
    final color = isActive ? successColor : errorColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardButton({
    required String title,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 24),
          decoration: BoxDecoration(
            color: primaryBrown,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: primaryBrown.withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white.withValues(alpha: 0.9), size: 24),
              const SizedBox(width: 12),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogoutButton(BuildContext context) {
    return Center(
      child: TextButton.icon(
        onPressed: () => AuthUtils.confirmLogout(context),
        icon: Icon(
          Icons.logout_rounded,
          color: mutedBrown.withValues(alpha: 0.8),
          size: 20,
        ),
        label: Text(
          'Logout',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: mutedBrown.withValues(alpha: 0.8),
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }
}
