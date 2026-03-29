import 'package:flutter/material.dart';

class TimetableScreen extends StatefulWidget {
  const TimetableScreen({super.key});

  @override
  State<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends State<TimetableScreen> {
  // Theme Colors
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFAF6F1);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color borderBrown = Color(0xFFD4C4B5);

  String selectedSection = 'UG';
  int selectedSemester = 1;

  final List<String> days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
  final List<String> periods = ['1', '2', '3', '4', '5'];

  // Mock data for timetable
  final Map<String, List<List<List<String>>>> timetableData = {
    'UG': List.generate(
      8,
      (sem) => [
        ['RR', 'SV', 'AK', 'MC', 'KV'], // Mon
        ['SV', 'RR', 'AK', 'MC', 'KV'], // Tue
        ['AK', 'SV', 'RR', 'MC', 'KV'], // Wed
        ['MC', 'SV', 'AK', 'RR', 'KV'], // Thu
        ['KV', 'SV', 'AK', 'MC', 'RR'], // Fri
      ],
    ),
    'PG': List.generate(
      4,
      (sem) => [
        ['AK', 'MC', 'KV', 'RR', 'SV'], // Mon
        ['MC', 'AK', 'KV', 'RR', 'SV'], // Tue
        ['KV', 'AK', 'MC', 'RR', 'SV'], // Wed
        ['RR', 'AK', 'MC', 'KV', 'SV'], // Thu
        ['SV', 'AK', 'MC', 'KV', 'RR'], // Fri
      ],
    ),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: darkBrown),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Timetable',
          style: TextStyle(
            color: darkBrown,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          children: [
            // Filter Controls
            Row(
              children: [
                Expanded(child: _buildSectionDropdown()),
                const SizedBox(width: 12),
                Expanded(child: _buildSemesterDropdown()),
              ],
            ),
            const SizedBox(height: 24),

            // Timetable Grid
            _buildTimetableGrid(),

            const SizedBox(height: 20),
            const Text(
              '* Managed by Administrator',
              style: TextStyle(
                color: mutedBrown,
                fontSize: 12,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionDropdown() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selectedSection,
          icon: const Icon(Icons.keyboard_arrow_down, color: primaryBrown),
          isExpanded: true,
          style: const TextStyle(
            color: darkBrown,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          items: ['UG', 'PG'].map((String value) {
            return DropdownMenuItem<String>(
              value: value,
              child: Text('Section: $value'),
            );
          }).toList(),
          onChanged: (newValue) {
            setState(() {
              selectedSection = newValue!;
              // Reset semester if it exceeds range
              int maxSem = selectedSection == 'UG' ? 8 : 4;
              if (selectedSemester > maxSem) {
                selectedSemester = 1;
              }
            });
          },
        ),
      ),
    );
  }

  Widget _buildSemesterDropdown() {
    int maxSem = selectedSection == 'UG' ? 8 : 4;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: selectedSemester,
          icon: const Icon(Icons.keyboard_arrow_down, color: primaryBrown),
          isExpanded: true,
          style: const TextStyle(
            color: darkBrown,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          items: List.generate(maxSem, (index) => index + 1).map((int value) {
            return DropdownMenuItem<int>(
              value: value,
              child: Text('Semester: $value'),
            );
          }).toList(),
          onChanged: (newValue) {
            setState(() {
              selectedSemester = newValue!;
            });
          },
        ),
      ),
    );
  }

  Widget _buildTimetableGrid() {
    return Container(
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Table(
          border: TableBorder(
            horizontalInside: BorderSide(
              color: borderBrown.withValues(alpha: 0.5),
              width: 1,
            ),
            verticalInside: BorderSide(
              color: borderBrown.withValues(alpha: 0.5),
              width: 1,
            ),
          ),
          children: [
            // Header Row
            TableRow(
              decoration: BoxDecoration(color: borderBrown.withValues(alpha: 0.3)),
              children: [
                _buildHeaderCell(''),
                ...periods.map((p) => _buildHeaderCell(p)),
              ],
            ),
            // Data Rows
            ...List.generate(days.length, (dayIndex) {
              return TableRow(
                children: [
                  _buildSideHeaderCell(days[dayIndex]),
                  ...List.generate(periods.length, (periodIndex) {
                    final data =
                        timetableData[selectedSection]![selectedSemester -
                            1][dayIndex][periodIndex];
                    return _buildDataCell(data);
                  }),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCell(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: darkBrown,
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
      ),
    );
  }

  Widget _buildSideHeaderCell(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      color: borderBrown.withValues(alpha: 0.1),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: darkBrown,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    );
  }

  Widget _buildDataCell(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: mutedBrown,
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
      ),
    );
  }
}
