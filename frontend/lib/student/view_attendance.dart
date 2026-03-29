import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/api_exception.dart';

class ViewAttendanceScreen extends StatefulWidget {
  const ViewAttendanceScreen({super.key});

  @override
  State<ViewAttendanceScreen> createState() => _ViewAttendanceScreenState();
}

class _ViewAttendanceScreenState extends State<ViewAttendanceScreen> {
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFAF6F1);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color borderBrown = Color(0xFFD4C4B5);
  static const Color presentGreen = Color(0xFF4CAF50);
  static const Color absentRed = Color(0xFFE57373);

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _records = [];
  Map<String, dynamic> _summary = {};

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
      final data = await ApiService.getMyAttendance();
      if (mounted) {
        setState(() {
          _records =
              (data['records'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _summary = data['summary'] ?? {};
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
          _errorMessage = 'Failed to load: $e';
        });
      }
    }
  }

  int get totalClasses => _summary['total_sessions'] ?? 0;
  int get presentClasses => _summary['present'] ?? 0;
  int get absentClasses => _summary['absent'] ?? 0;
  double get percentage => (_summary['percentage'] ?? 0).toDouble();

  int get classesNeededFor75 {
    if (percentage >= 75) return 0;
    if (totalClasses == 0) return 0;
    double needed = (0.75 * totalClasses - presentClasses) / 0.25;
    return needed.ceil();
  }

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
          'Attendance',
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
          : RefreshIndicator(
              onRefresh: _fetchAttendance,
              color: primaryBrown,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                child: Column(
                  children: [
                    _buildPercentageCard(),
                    const SizedBox(height: 24),
                    _buildSummaryCard(),
                    const SizedBox(height: 24),
                    _buildRecordsList(),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildPercentageCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            '${percentage.toStringAsFixed(0)}%',
            style: TextStyle(
              fontSize: 56,
              fontWeight: FontWeight.w700,
              color: percentage >= 75 ? presentGreen : darkBrown,
              height: 1,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            percentage >= 75
                ? 'Great! You have good attendance'
                : totalClasses > 0
                ? 'Classes needed to reach 75%: $classesNeededFor75'
                : 'No attendance records yet',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: mutedBrown,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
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
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildSummaryItem(
            icon: Icons.calendar_month_rounded,
            label: 'Total',
            value: totalClasses.toString(),
          ),
          Container(width: 1, height: 50, color: borderBrown),
          _buildSummaryItem(
            icon: Icons.check_circle_rounded,
            label: 'Present',
            value: presentClasses.toString(),
            color: presentGreen,
          ),
          Container(width: 1, height: 50, color: borderBrown),
          _buildSummaryItem(
            icon: Icons.cancel_rounded,
            label: 'Absent',
            value: absentClasses.toString(),
            color: absentRed,
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem({
    required IconData icon,
    required String label,
    required String value,
    Color? color,
  }) {
    return Column(
      children: [
        Icon(icon, size: 24, color: color ?? primaryBrown),
        const SizedBox(height: 6),
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: color ?? darkBrown,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: mutedBrown)),
      ],
    );
  }

  Widget _buildRecordsList() {
    if (_records.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Column(
          children: [
            Icon(Icons.event_busy_rounded, size: 48, color: mutedBrown),
            SizedBox(height: 12),
            Text(
              'No attendance records yet',
              style: TextStyle(color: mutedBrown, fontSize: 16),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Recent Records',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: darkBrown,
          ),
        ),
        const SizedBox(height: 12),
        ..._records.map((r) => _buildRecordCard(r)),
      ],
    );
  }

  Widget _buildRecordCard(Map<String, dynamic> record) {
    final isPresent = record['status'] == 'PRESENT';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isPresent
              ? presentGreen.withValues(alpha: 0.3)
              : absentRed.withValues(alpha: 0.3),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isPresent
                  ? presentGreen.withValues(alpha: 0.12)
                  : absentRed.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isPresent ? Icons.check : Icons.close,
              color: isPresent ? presentGreen : absentRed,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record['subject'] ?? '',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: darkBrown,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${record['date'] ?? ''} · ${record['period'] ?? ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: mutedBrown.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isPresent
                  ? presentGreen.withValues(alpha: 0.12)
                  : absentRed.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              isPresent ? 'Present' : 'Absent',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isPresent ? presentGreen : absentRed,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
