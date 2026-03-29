import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/api_exception.dart';

class ViewEditAttendanceScreen extends StatefulWidget {
  final String sessionId;
  final String subject;
  final String classSection;
  final String day;
  final String period;

  const ViewEditAttendanceScreen({
    super.key,
    required this.sessionId,
    required this.subject,
    required this.classSection,
    required this.day,
    required this.period,
  });

  @override
  State<ViewEditAttendanceScreen> createState() =>
      _ViewEditAttendanceScreenState();
}

class _ViewEditAttendanceScreenState extends State<ViewEditAttendanceScreen> {
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFFFFFF);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color softNude = Color(0xFFE8D5C4);
  static const Color borderBrown = Color(0xFFD4C4B5);
  static const Color presentGreen = Color(0xFF66BB6A);
  static const Color absentGrey = Color(0xFFBDBDBD);

  List<_StudentAtt> _students = [];
  bool _isLoading = true;
  bool _isSaving = false;
  bool _hasChanges = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchAttendance();
  }

  Future<void> _fetchAttendance() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await ApiService.getSessionAttendance(widget.sessionId);
      final students = (data['students'] as List).map((s) {
        return _StudentAtt(
          profileId: s['student_profile_id'],
          regNo: s['reg_no'] ?? '',
          name: s['name'] ?? '',
          isPresent: s['status'] == 'PRESENT',
          markedBy: s['marked_by'] ?? 'none',
          originalStatus: s['status'] == 'PRESENT',
        );
      }).toList();

      if (mounted) {
        setState(() {
          _students = students;
          _isLoading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to load attendance: $e';
        });
      }
    }
  }

  void _toggleAttendance(int index) {
    setState(() {
      _students[index].isPresent = !_students[index].isPresent;
      _hasChanges = true;
    });
  }

  Future<void> _saveAttendance() async {
    // Collect all changes (students whose status differs from original)
    final updates = <Map<String, dynamic>>[];
    for (final s in _students) {
      if (s.isPresent != s.originalStatus) {
        updates.add({
          'student_profile_id': s.profileId,
          'status': s.isPresent ? 'PRESENT' : 'ABSENT',
        });
      }
    }

    if (updates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('No changes to save'),
          backgroundColor: mutedBrown,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final result = await ApiService.updateSessionAttendance(
        widget.sessionId,
        updates,
      );
      if (mounted) {
        // Update original status to reflect saved state
        for (final s in _students) {
          s.originalStatus = s.isPresent;
        }
        setState(() {
          _isSaving = false;
          _hasChanges = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Text(result['message'] ?? 'Attendance saved!'),
              ],
            ),
            backgroundColor: presentGreen,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.message),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  int get _presentCount => _students.where((s) => s.isPresent).length;
  int get _absentCount => _students.where((s) => !s.isPresent).length;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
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
          onPressed: () {
            if (_hasChanges) {
              _showUnsavedChangesDialog();
            } else {
              Navigator.pop(context);
            }
          },
        ),
        title: const Text(
          'View & Edit Attendance',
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
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.red.shade300,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: darkBrown, fontSize: 16),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _fetchAttendance,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryBrown,
                      ),
                      child: const Text(
                        'Retry',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                _buildClassInfoHeader(),
                _buildStatsRow(),
                Expanded(
                  child: _students.isEmpty
                      ? const Center(
                          child: Text(
                            'No students found in this class',
                            style: TextStyle(color: mutedBrown, fontSize: 16),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                          itemCount: _students.length,
                          itemBuilder: (context, index) =>
                              _buildStudentCard(_students[index], index),
                        ),
                ),
              ],
            ),
      bottomSheet: (!_isLoading && _errorMessage == null)
          ? _buildBottomSection()
          : null,
    );
  }

  Widget _buildClassInfoHeader() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: softNude.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: primaryBrown.withValues(alpha: 0.12)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: primaryBrown.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.class_rounded,
              color: primaryBrown,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.subject} - ${widget.classSection}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: darkBrown,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${widget.day} · ${widget.period}',
                  style: TextStyle(
                    fontSize: 12,
                    color: mutedBrown.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: _buildStatCard(
              'Present',
              _presentCount.toString(),
              presentGreen,
              Icons.check_circle_outline_rounded,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard(
              'Absent',
              _absentCount.toString(),
              Colors.red.shade400,
              Icons.cancel_outlined,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildStatCard(
              'Total',
              _students.length.toString(),
              primaryBrown,
              Icons.people_outline_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    String label,
    String value,
    Color color,
    IconData icon,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: mutedBrown.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudentCard(_StudentAtt student, int index) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: student.isPresent
              ? presentGreen.withValues(alpha: 0.3)
              : borderBrown.withValues(alpha: 0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: student.isPresent
                  ? presentGreen.withValues(alpha: 0.12)
                  : borderBrown.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(
                student.name.isNotEmpty ? student.name[0].toUpperCase() : '?',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: student.isPresent ? presentGreen : mutedBrown,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  student.regNo,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: mutedBrown.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  student.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: darkBrown,
                  ),
                ),
                if (student.markedBy != 'none') ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: student.markedBy == 'auto'
                          ? Colors.blue.withValues(alpha: 0.1)
                          : primaryBrown.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      student.markedBy == 'auto' ? 'Auto (Face)' : 'Manual',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: student.markedBy == 'auto'
                            ? Colors.blue.shade600
                            : primaryBrown,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Column(
            children: [
              Transform.scale(
                scale: 0.9,
                child: Switch(
                  value: student.isPresent,
                  onChanged: (_) => _toggleAttendance(index),
                  activeThumbColor: presentGreen,
                  activeTrackColor: presentGreen.withValues(alpha: 0.3),
                  inactiveThumbColor: absentGrey,
                  inactiveTrackColor: absentGrey.withValues(alpha: 0.3),
                ),
              ),
              Text(
                student.isPresent ? 'Present' : 'Absent',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: student.isPresent ? presentGreen : absentGrey,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: backgroundColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: mutedBrown.withValues(alpha: 0.6),
                  size: 14,
                ),
                const SizedBox(width: 6),
                Text(
                  'Toggle switches to edit, then tap Save.',
                  style: TextStyle(
                    fontSize: 11,
                    color: mutedBrown.withValues(alpha: 0.7),
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _isSaving ? null : _saveAttendance,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryBrown,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded, size: 20),
              label: Text(
                _isSaving
                    ? 'Saving...'
                    : _hasChanges
                    ? 'Save Attendance *'
                    : 'Save Attendance',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          SizedBox(height: MediaQuery.of(context).padding.bottom),
        ],
      ),
    );
  }

  void _showUnsavedChangesDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cardColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Unsaved Changes',
          style: TextStyle(color: darkBrown, fontWeight: FontWeight.w600),
        ),
        content: const Text(
          'You have unsaved changes. Save before leaving?',
          style: TextStyle(color: mutedBrown),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: Text(
              'Discard',
              style: TextStyle(
                color: Colors.red.shade400,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              final navigator = Navigator.of(context);
              navigator.pop();
              _saveAttendance().then((_) {
                if (mounted) navigator.pop();
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryBrown,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _StudentAtt {
  final int profileId;
  final String regNo;
  final String name;
  bool isPresent;
  String markedBy;
  bool originalStatus;

  _StudentAtt({
    required this.profileId,
    required this.regNo,
    required this.name,
    required this.isPresent,
    required this.markedBy,
    required this.originalStatus,
  });
}
