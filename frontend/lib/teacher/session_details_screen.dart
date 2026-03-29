import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../services/api_exception.dart';

class SessionDetailsScreen extends StatefulWidget {
  final Map<String, dynamic> summaryData;
  final DateTime selectedDate;

  const SessionDetailsScreen({
    super.key,
    required this.summaryData,
    required this.selectedDate,
  });

  @override
  State<SessionDetailsScreen> createState() => _SessionDetailsScreenState();
}

class _SessionDetailsScreenState extends State<SessionDetailsScreen> {
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFAF6F1);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color softNude = Color(0xFFE8D5C4);
  static const Color openGreen = Color(0xFF4CAF50);
  static const Color errorColor = Color(0xFFD32F2F);

  bool _isLoadingDetails = false;
  String? _detailsError;
  List<Map<String, dynamic>>? _students;

  bool _isEditing = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _fetchDetails();
  }

  Future<void> _fetchDetails() async {
    setState(() {
      _isLoadingDetails = true;
      _detailsError = null;
    });

    final dateStr = DateFormat('yyyy-MM-dd').format(widget.selectedDate);
    final timetableId = widget.summaryData['timetable_id'];

    try {
      final res = await ApiService.getAttendanceDetails(dateStr, timetableId);
      if (mounted) {
        setState(() {
          _students = List<Map<String, dynamic>>.from(res['students'] ?? []);
          _isLoadingDetails = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _detailsError = 'Failed to load details: $e';
          _isLoadingDetails = false;
        });
      }
    }
  }

  Future<void> _saveChanges() async {
    if (_students == null) return;

    setState(() => _isSaving = true);
    final dateStr = DateFormat('yyyy-MM-dd').format(widget.selectedDate);
    final timetableId = widget.summaryData['timetable_id'];

    try {
      final res = await ApiService.updateAttendanceByDate(
        date: dateStr,
        timetableId: timetableId,
        students: _students!,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'Attendance updated successfully.'),
            backgroundColor: openGreen,
          ),
        );
        setState(() {
          _isEditing = false;
          _isSaving = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: errorColor),
        );
        setState(() => _isSaving = false);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update: $e'),
            backgroundColor: errorColor,
          ),
        );
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _navIcon(IconData icon) {
    return Container(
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
      child: Icon(icon, color: darkBrown, size: 18),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subject = widget.summaryData['subject'] ?? 'Unknown Subject';
    final className = widget.summaryData['class_name'] ?? '-';
    final period = widget.summaryData['period'] ?? '-';
    final dateStr = DateFormat('MMMM d, yyyy').format(widget.selectedDate);
    final dayStr = DateFormat('EEEE').format(widget.selectedDate);

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: _navIcon(Icons.arrow_back_ios_new),
          onPressed: () => Navigator.pop(context, true),
        ),
        title: Text(
          subject,
          style: const TextStyle(
            color: darkBrown,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$dayStr, $dateStr',
                  style: const TextStyle(
                    fontSize: 16,
                    color: darkBrown,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      className,
                      style: TextStyle(
                        color: darkBrown.withValues(alpha: 0.7),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Icon(
                      Icons.access_time_rounded,
                      size: 14,
                      color: mutedBrown,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      period,
                      style: const TextStyle(color: mutedBrown, fontSize: 13),
                    ),
                  ],
                ),
              ],
            ),
          ),

          Expanded(child: _buildDetailsArea()),
        ],
      ),
    );
  }

  Widget _buildDetailsArea() {
    if (_isLoadingDetails) {
      return const Center(
        child: CircularProgressIndicator(color: primaryBrown),
      );
    }

    if (_detailsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _detailsError!,
                style: const TextStyle(color: errorColor, fontSize: 13),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _fetchDetails,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_students == null || _students!.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No students found for this class.',
            style: TextStyle(color: mutedBrown),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (!_isEditing)
                  ElevatedButton.icon(
                    onPressed: () => setState(() => _isEditing = true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: softNude,
                      foregroundColor: darkBrown,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: const Text(
                      'Manual Edit',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: () {
                      _fetchDetails();
                      setState(() => _isEditing = false);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: mutedBrown,
                      side: const BorderSide(color: mutedBrown),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Cancel Edit'),
                  ),
              ],
            ),
          ),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: softNude.withValues(alpha: 0.3),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text('Student ID', style: _colHeaderStyle()),
                ),
                Expanded(
                  flex: 3,
                  child: Text('Name', style: _colHeaderStyle()),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    'Status',
                    style: _colHeaderStyle(),
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1),

          Expanded(
            child: ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: _students!.length,
              separatorBuilder: (_, index) =>
                  const Divider(height: 1, thickness: 1),
              itemBuilder: (ctx, idx) {
                final s = _students![idx];
                final isPresent = s['status'] == 'PRESENT';

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          s['reg_no'] ?? '-',
                          style: const TextStyle(
                            fontWeight: FontWeight.w500,
                            fontSize: 13,
                            color: darkBrown,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 3,
                        child: Text(
                          s['student_name'] ?? '-',
                          style: TextStyle(
                            fontSize: 14,
                            color: darkBrown.withValues(alpha: 0.9),
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            height: 36,
                            padding: EdgeInsets.symmetric(
                              horizontal: _isEditing ? 8 : 12,
                            ),
                            decoration: BoxDecoration(
                              color: isPresent
                                  ? openGreen.withValues(alpha: 0.1)
                                  : errorColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: isPresent
                                    ? openGreen.withValues(alpha: 0.3)
                                    : errorColor.withValues(alpha: 0.3),
                              ),
                            ),
                            child: _isEditing
                                ? DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: s['status'],
                                      icon: Icon(
                                        Icons.arrow_drop_down,
                                        color: isPresent
                                            ? openGreen
                                            : errorColor,
                                      ),
                                      isDense: true,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: isPresent
                                            ? openGreen
                                            : errorColor,
                                      ),
                                      onChanged: (String? newValue) {
                                        if (newValue != null) {
                                          setState(() {
                                            s['status'] = newValue;
                                          });
                                        }
                                      },
                                      items: const [
                                        DropdownMenuItem(
                                          value: 'PRESENT',
                                          child: Text('Present'),
                                        ),
                                        DropdownMenuItem(
                                          value: 'ABSENT',
                                          child: Text('Absent'),
                                        ),
                                      ],
                                    ),
                                  )
                                : Center(
                                    child: Text(
                                      isPresent ? 'Present' : 'Absent',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: isPresent
                                            ? openGreen
                                            : errorColor,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          if (_isEditing)
            Padding(
              padding: const EdgeInsets.all(16),
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _saveChanges,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryBrown,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.save_rounded),
                label: Text(
                  _isSaving ? 'Saving...' : 'Save Changes',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  TextStyle _colHeaderStyle() {
    return TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: mutedBrown.withValues(alpha: 0.8),
      letterSpacing: 0.5,
    );
  }
}
