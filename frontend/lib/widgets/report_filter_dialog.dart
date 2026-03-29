import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import '../services/api_service.dart';
import '../services/api_exception.dart';
import '../models/class_model.dart';
import 'package:intl/intl.dart';

class ReportFilterDialog extends StatefulWidget {
  const ReportFilterDialog({super.key});

  @override
  State<ReportFilterDialog> createState() => _ReportFilterDialogState();
}

class _ReportFilterDialogState extends State<ReportFilterDialog> {
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color cardColor = Color(0xFFFAF6F1);
  static const Color borderBrown = Color(0xFFD4C4B5);

  bool _isLoading = false;
  bool _isDownloading = false;

  List<ClassModel> _classes = [];
  ClassModel? _selectedClass;

  List<dynamic> _subjects = [];
  Map<String, dynamic>? _selectedSubject;

  String _selectedRange = 'weekly'; // 'weekly', 'monthly', or 'custom'
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 7));
  DateTime _endDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _fetchClasses();
  }

  Future<void> _fetchClasses() async {
    setState(() => _isLoading = true);
    try {
      final classes = await ApiService.getTeacherClasses();
      setState(() {
        _classes = classes;
        if (_classes.isNotEmpty) {
          _selectedClass = _classes[0];
          _fetchSubjectsForClass(_selectedClass!.id);
        }
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to load classes: $e')));
        debugPrint('FETCH_CLASSES_ERROR: $e');
      }
    }
  }

  Future<void> _fetchSubjectsForClass(int classId) async {
    // Note: We don't have a direct "getSubjectsByClass" endpoint,
    // but TodayTimetableView returns slots with subject info.
    // For a generic report, we can fetch all subjects or derive from all slots.
    // Let's use the timetable slots for this teacher to find relevant subjects.
    try {
      final slots = await ApiService.getTeacherTimetables();
      debugPrint(
        'FETCH_SUBJECTS: Found ${slots.length} total slots for teacher',
      );

      // Filter subjects that belong to the selected class
      final subjectsMap = <int, Map<String, dynamic>>{};
      for (var slot in slots) {
        debugPrint(
          'SLOT_CHECK: slot.classGroupId=${slot.classGroupId} target=$classId',
        );
        if (slot.classGroupId == classId || slot.classGroupId == 0) {
          // Lenient check
          subjectsMap[slot.subjectId] = {
            'id': slot.subjectId,
            'name': slot.subjectName,
            'code': slot.subjectCode,
          };
        }
      }

      if (subjectsMap.isEmpty) {
        debugPrint(
          'FETCH_SUBJECTS: No subjects matched class ID $classId. Attempting fallback to all subjects.',
        );
        // Fallback: If no subjects found for this teacher/class combination in timetable,
        // we can try to find subjects associated with this teacher in any slot.
        for (var slot in slots) {
          subjectsMap[slot.subjectId] = {
            'id': slot.subjectId,
            'name': slot.subjectName,
            'code': slot.subjectCode,
          };
        }
      }

      setState(() {
        _subjects = subjectsMap.values.toList();
        if (_subjects.isNotEmpty) {
          _selectedSubject = _subjects[0];
        } else {
          _selectedSubject = null;
        }
      });
    } catch (e) {
      debugPrint('FETCH_SUBJECTS_ERROR: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to load subjects: $e')));
      }
    }
  }

  Future<void> _downloadReport() async {
    if (_selectedClass == null || _selectedSubject == null) return;

    setState(() => _isDownloading = true);
    try {
      final bytes = await ApiService.downloadAttendanceReport(
        classId: _selectedClass!.id,
        subjectId: _selectedSubject!['id'],
        range: _selectedRange,
        startDate: _selectedRange == 'custom' ? _startDate : null,
        endDate: _selectedRange == 'custom' ? _endDate : null,
      );

      final directory = await getApplicationDocumentsDirectory();
      final fileName =
          'Attendance_${_selectedClass!.name}_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final file = File('${directory.path}/$fileName');
      await file.writeAsBytes(bytes);

      if (mounted) {
        setState(() => _isDownloading = false);
        Navigator.pop(context); // Close dialog

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Report downloaded successfully!'),
            action: SnackBarAction(
              label: 'Open',
              onPressed: () => OpenFilex.open(file.path),
            ),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _isDownloading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isDownloading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(Icons.summarize_rounded, color: primaryBrown),
          SizedBox(width: 12),
          Text(
            'Download Report',
            style: TextStyle(color: darkBrown, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      content: _isLoading
          ? const SizedBox(
              height: 200,
              child: Center(
                child: CircularProgressIndicator(color: primaryBrown),
              ),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Select Class',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: darkBrown,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildDropdown<ClassModel>(
                    value: _selectedClass,
                    items: _classes,
                    onChanged: (val) {
                      setState(() {
                        _selectedClass = val;
                        _fetchSubjectsForClass(val!.id);
                      });
                    },
                    itemLabel: (val) => val.name,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Select Subject',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: darkBrown,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildDropdown<Map<String, dynamic>>(
                    value: _selectedSubject,
                    items: _subjects.cast<Map<String, dynamic>>(),
                    onChanged: (val) => setState(() => _selectedSubject = val),
                    itemLabel: (val) => val['name'],
                    hint: _subjects.isEmpty
                        ? 'No subjects found'
                        : 'Select Subject',
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Time Range',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: darkBrown,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      _RangeChip(
                        label: 'Weekly',
                        selected: _selectedRange == 'weekly',
                        onTap: () => setState(() => _selectedRange = 'weekly'),
                      ),
                      _RangeChip(
                        label: 'Monthly',
                        selected: _selectedRange == 'monthly',
                        onTap: () => setState(() => _selectedRange = 'monthly'),
                      ),
                      _RangeChip(
                        label: 'Custom',
                        selected: _selectedRange == 'custom',
                        onTap: () => setState(() => _selectedRange = 'custom'),
                      ),
                    ],
                  ),
                  if (_selectedRange == 'custom') ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _buildDatePicker(
                            label: 'From',
                            date: _startDate,
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _startDate,
                                firstDate: DateTime(2020),
                                lastDate: DateTime.now(),
                                builder: (context, child) => Theme(
                                  data: Theme.of(context).copyWith(
                                    colorScheme: const ColorScheme.light(
                                      primary: primaryBrown,
                                    ),
                                  ),
                                  child: child!,
                                ),
                              );
                              if (picked != null) {
                                setState(() => _startDate = picked);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildDatePicker(
                            label: 'To',
                            date: _endDate,
                            onTap: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: _endDate,
                                firstDate: _startDate,
                                lastDate: DateTime.now(),
                                builder: (context, child) => Theme(
                                  data: Theme.of(context).copyWith(
                                    colorScheme: const ColorScheme.light(
                                      primary: primaryBrown,
                                    ),
                                  ),
                                  child: child!,
                                ),
                              );
                              if (picked != null) {
                                setState(() => _endDate = picked);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          onPressed: (_isDownloading || _selectedSubject == null)
              ? null
              : _downloadReport,
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryBrown,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: _isDownloading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Text(
                  'Download PDF',
                  style: TextStyle(color: Colors.white),
                ),
        ),
      ],
    );
  }

  Widget _buildDropdown<T>({
    required T? value,
    required List<T> items,
    required void Function(T?) onChanged,
    required String Function(T) itemLabel,
    String hint = 'Select',
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderBrown),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          hint: Text(hint, style: const TextStyle(fontSize: 14)),
          items: items.map((T item) {
            return DropdownMenuItem<T>(
              value: item,
              child: Text(
                itemLabel(item),
                style: const TextStyle(fontSize: 14),
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildDatePicker({
    required String label,
    required DateTime date,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderBrown),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 10, color: Colors.grey),
            ),
            const SizedBox(height: 2),
            Text(
              DateFormat('MMM dd, yyyy').format(date),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: darkBrown,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RangeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RangeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFA67B5B) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? Colors.transparent : const Color(0xFFD4C4B5),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : const Color(0xFF5D4037),
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
