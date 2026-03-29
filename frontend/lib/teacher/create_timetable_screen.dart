import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/api_exception.dart';

class CreateTimetableScreen extends StatefulWidget {
  const CreateTimetableScreen({super.key});

  @override
  State<CreateTimetableScreen> createState() => _CreateTimetableScreenState();
}

class _CreateTimetableScreenState extends State<CreateTimetableScreen> {
  // Theme Colors
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFFFFFF);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);

  static const Color successColor = Color(0xFF66BB6A);
  static const Color errorColor = Color(0xFFD32F2F);

  // Form state
  int? _selectedClassId;
  int? _selectedSubjectId;
  int? _selectedDay; // 1=Mon .. 5=Fri
  int? _selectedPeriod; // 1..5

  // Data from API
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _subjects = [];
  bool _isLoadingData = true;
  bool _isSaving = false;
  String? _errorMessage;
  String? _successMessage;

  static const List<Map<String, dynamic>> _daysOfWeek = [
    {'value': 1, 'label': 'Monday'},
    {'value': 2, 'label': 'Tuesday'},
    {'value': 3, 'label': 'Wednesday'},
    {'value': 4, 'label': 'Thursday'},
    {'value': 5, 'label': 'Friday'},
    {'value': 6, 'label': 'Saturday'},
  ];

  static const List<Map<String, dynamic>> _periodOptions = [
    {'value': 1, 'label': 'Period 1  (09:00 – 10:00)'},
    {'value': 2, 'label': 'Period 2  (10:00 – 11:00)'},
    {'value': 3, 'label': 'Period 3  (11:00 – 12:00)'},
    {'value': 4, 'label': 'Period 4  (13:00 – 14:00)'},
    {'value': 5, 'label': 'Period 5  (14:00 – 15:00)'},
  ];

  @override
  void initState() {
    super.initState();
    _loadFormData();
  }

  Future<void> _loadFormData() async {
    try {
      final results = await Future.wait([
        ApiService.getClasses(),
        ApiService.getSubjects(),
      ]);
      if (mounted) {
        setState(() {
          _classes = results[0];
          _subjects = results[1];
          _isLoadingData = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingData = false;
          _errorMessage = 'Failed to load form data: $e';
        });
      }
    }
  }

  bool get _canSave =>
      _selectedClassId != null &&
      _selectedSubjectId != null &&
      _selectedDay != null &&
      _selectedPeriod != null;

  Future<void> _saveTimetable() async {
    if (!_canSave) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      await ApiService.assignTimetableSlot(
        classGroupId: _selectedClassId!,
        subjectId: _selectedSubjectId!,
        dayOfWeek: _selectedDay!,
        periodNumber: _selectedPeriod!,
      );

      if (mounted) {
        setState(() {
          _isSaving = false;
          _successMessage = 'Timetable slot assigned successfully!';
        });
        await Future.delayed(const Duration(milliseconds: 1200));
        if (mounted) Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = 'Failed to save: $e';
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
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Add Timetable Slot',
          style: TextStyle(
            color: darkBrown,
            fontSize: 22,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoadingData
          ? const Center(child: CircularProgressIndicator(color: primaryBrown))
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Error / Success messages
                    if (_errorMessage != null)
                      _buildMessage(_errorMessage!, isError: true),
                    if (_successMessage != null)
                      _buildMessage(_successMessage!, isError: false),

                    // ── Class Dropdown ──
                    _buildLabel('Class'),
                    _buildDropdown<int>(
                      value: _selectedClassId,
                      hint: 'Select a class',
                      items: _classes.map((c) {
                        final name = c['department_name'] != null
                            ? '${c['program']} Y${c['year']} ${c['section']} (${c['department_name']})'
                            : 'Class ${c['id']}';
                        return DropdownMenuItem<int>(
                          value: c['id'],
                          child: Text(name),
                        );
                      }).toList(),
                      onChanged: (v) => setState(() => _selectedClassId = v),
                    ),

                    const SizedBox(height: 16),

                    // ── Subject Dropdown ──
                    _buildLabel('Subject'),
                    _buildDropdown<int>(
                      value: _selectedSubjectId,
                      hint: 'Select a subject',
                      items: _subjects.map((s) {
                        return DropdownMenuItem<int>(
                          value: s['id'],
                          child: Text('${s['name']} (${s['code']})'),
                        );
                      }).toList(),
                      onChanged: (v) => setState(() => _selectedSubjectId = v),
                    ),

                    const SizedBox(height: 16),

                    // ── Day of Week ──
                    _buildLabel('Day of Week'),
                    _buildDropdown<int>(
                      value: _selectedDay,
                      hint: 'Select day',
                      items: _daysOfWeek.map((d) {
                        return DropdownMenuItem<int>(
                          value: d['value'] as int,
                          child: Text(d['label'] as String),
                        );
                      }).toList(),
                      onChanged: (v) => setState(() => _selectedDay = v),
                    ),

                    const SizedBox(height: 16),

                    // ── Period Number ──
                    _buildLabel('Period'),
                    _buildDropdown<int>(
                      value: _selectedPeriod,
                      hint: 'Select period',
                      items: _periodOptions.map((p) {
                        return DropdownMenuItem<int>(
                          value: p['value'] as int,
                          child: Text(p['label'] as String),
                        );
                      }).toList(),
                      onChanged: (v) => setState(() => _selectedPeriod = v),
                    ),

                    const SizedBox(height: 32),

                    // ── Save Button ──
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: _canSave && !_isSaving
                            ? _saveTimetable
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _successMessage != null
                              ? successColor
                              : primaryBrown,
                          disabledBackgroundColor: primaryBrown.withValues(
                            alpha: 0.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: _canSave ? 4 : 0,
                        ),
                        child: _isSaving
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : _successMessage != null
                            ? const Icon(
                                Icons.check_rounded,
                                color: Colors.white,
                                size: 28,
                              )
                            : const Text(
                                'Save Timetable Slot',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  letterSpacing: 0.5,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  // ── UI Helpers ───────────────────────────────────────────────────

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          color: darkBrown,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _buildDropdown<T>({
    required T? value,
    required String hint,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: mutedBrown.withValues(alpha: 0.2)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: DropdownButton<T>(
        value: value,
        hint: Text(
          hint,
          style: TextStyle(color: mutedBrown.withValues(alpha: 0.6)),
        ),
        isExpanded: true,
        underline: const SizedBox(),
        icon: Icon(
          Icons.expand_more_rounded,
          color: mutedBrown.withValues(alpha: 0.7),
        ),
        items: items,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildMessage(String message, {required bool isError}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isError
            ? errorColor.withValues(alpha: 0.1)
            : successColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isError
              ? errorColor.withValues(alpha: 0.3)
              : successColor.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            color: isError ? errorColor : successColor,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isError ? errorColor : successColor,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
