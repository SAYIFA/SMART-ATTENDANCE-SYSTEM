import 'package:flutter/material.dart';
import 'teacher_timetable.dart';
import 'create_timetable_screen.dart';
import 'teacher_profile.dart';
import 'all_sessions_screen.dart';
import '../utils/auth_utils.dart';
import '../services/api_service.dart';
import '../models/attendance_session_model.dart';
// Removed unused imports

class TeacherDashboard extends StatefulWidget {
  final String teacherName;

  const TeacherDashboard({super.key, this.teacherName = 'Dr. Sarah Johnson'});

  @override
  State<TeacherDashboard> createState() => _TeacherDashboardState();
}

class _TeacherDashboardState extends State<TeacherDashboard> {
  // Theme Colors
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFAF6F1);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color avatarBg = Color(0xFFD4C4B5);
  static const Color softNude = Color(0xFFE8D5C4);
  static const Color errorColor = Color(0xFFD32F2F);

  // State
  List<ActiveSessionModel> _activeSessions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchActiveSessions();
  }

  Future<void> _fetchActiveSessions() async {
    try {
      final sessions = await ApiService.getActiveSessions();
      if (mounted) {
        setState(() {
          _activeSessions = sessions;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleCloseSession(String sessionId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End Session?'),
        content: const Text('This will stop attendance marking. Are you sure?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: mutedBrown)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: errorColor),
            child: const Text(
              'End Session',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    if (!mounted) return;

    // Show loading
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          const Center(child: CircularProgressIndicator(color: primaryBrown)),
    );

    try {
      final result = await ApiService.closeSession(sessionId);
      if (!mounted) return;
      Navigator.pop(context); // Pop loading

      // Show result
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Session Ended'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildStatRow('Total Students', '${result.totalStudents}'),
              _buildStatRow('Present', '${result.present}'),
              _buildStatRow('Absent', '${result.absent}'),
              const SizedBox(height: 8),
              Text(
                'Attendance: ${result.attendancePercentage.toStringAsFixed(1)}%',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: primaryBrown,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done', style: TextStyle(color: darkBrown)),
            ),
          ],
        ),
      );

      _fetchActiveSessions(); // Refresh list
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context); // Pop loading
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: errorColor),
      );
    }
  }

  Widget _buildStatRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: mutedBrown)),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: darkBrown,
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
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context),
              const SizedBox(height: 32),

              if (_isLoading)
                const Center(
                  child: LinearProgressIndicator(color: primaryBrown),
                ),

              if (!_isLoading && _activeSessions.isNotEmpty) ...[
                const Text(
                  'Active Sessions',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: mutedBrown,
                  ),
                ),
                const SizedBox(height: 12),
                ..._activeSessions.map((s) => _buildActiveSessionCard(s)),
                const SizedBox(height: 24),
              ],

              // View Timetable
              _buildActionCard(
                context,
                label: 'View Timetable',
                subLabel: 'Weekly schedule',
                icon: Icons.calendar_view_month_rounded,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const TeacherTimetableScreen(),
                    ),
                  );
                },
              ),

              const SizedBox(height: 16),

              // View & Edit Attendance
              _buildActionCard(
                context,
                label: 'View & Edit Attendance',
                subLabel: 'All sessions — open & closed',
                icon: Icons.edit_note_rounded,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AllSessionsScreen(),
                    ),
                  );
                },
              ),

              const SizedBox(height: 16),

              // Create Timetable (RESTORED)
              _buildActionCard(
                context,
                label: 'Create Timetable',
                subLabel: 'Set up class schedule',
                icon: Icons.edit_calendar_rounded,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CreateTimetableScreen(),
                    ),
                  );
                },
              ),

              const SizedBox(height: 48), // Spacing before logout

              _buildLogoutButton(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveSessionCard(ActiveSessionModel session) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: softNude,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: primaryBrown.withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: primaryBrown.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.6),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.timer_outlined, color: darkBrown, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.className,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: darkBrown,
                  ),
                ),
                Text(
                  'Started ${session.createdAt}',
                  style: TextStyle(
                    fontSize: 12,
                    color: darkBrown.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _handleCloseSession(session.sessionId),
            style: TextButton.styleFrom(
              backgroundColor: errorColor.withValues(alpha: 0.1),
              foregroundColor: errorColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('End'),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hi, ${widget.teacherName}',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: darkBrown,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Welcome back!',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: mutedBrown,
              ),
            ),
          ],
        ),
        GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TeacherProfileScreen()),
            );
          },
          child: Container(
            width: 50,
            height: 50,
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

  Widget _buildActionCard(
    BuildContext context, {
    required String label,
    required String subLabel,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: mutedBrown.withValues(alpha: 0.1)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 15,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: mutedBrown.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: mutedBrown, size: 26),
              ),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: mutedBrown,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subLabel,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                      color: mutedBrown.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: mutedBrown.withValues(alpha: 0.3),
                size: 16,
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
          ),
        ),
      ),
    );
  }
}
