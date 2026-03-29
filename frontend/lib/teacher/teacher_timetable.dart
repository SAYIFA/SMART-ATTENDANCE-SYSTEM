import 'package:flutter/material.dart';
import 'generate_qr.dart';
import 'create_timetable_screen.dart';
import '../services/api_service.dart';
import '../services/api_exception.dart';
import '../models/timetable_model.dart';
import 'session_details_screen.dart';

class TeacherTimetableScreen extends StatefulWidget {
  const TeacherTimetableScreen({super.key});

  @override
  State<TeacherTimetableScreen> createState() => _TeacherTimetableScreenState();
}

class _TeacherTimetableScreenState extends State<TeacherTimetableScreen> {
  // ─── Theme ───────────────────────────────────────────────────────────
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFAF6F1);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color borderBrown = Color(0xFFD4C4B5);
  static const Color softNude = Color(0xFFE8D5C4);
  static const Color activeCell = Color(
    0xFFD4EDD4,
  ); // green tint for current period
  static const Color headerBg = Color(0xFF5D4037);
  static const Color whiteBg = Color(0xFFFFFFFF);
  static const Color errorColor = Color(0xFFD32F2F);

  // ─── Data ─────────────────────────────────────────────────────────────
  List<TimetableSlotModel> _slots = [];
  bool _isLoading = true;
  String? _errorMessage;

  static const List<Map<String, dynamic>> _daysInfo = [
    {'day': 1, 'name': 'Monday'},
    {'day': 2, 'name': 'Tuesday'},
    {'day': 3, 'name': 'Wednesday'},
    {'day': 4, 'name': 'Thursday'},
    {'day': 5, 'name': 'Friday'},
    {'day': 6, 'name': 'Saturday'},
  ];

  static const List<Map<String, dynamic>> _periods = [
    {'num': 1, 'time': '09:00 - 10:00'},
    {'num': 2, 'time': '10:00 - 11:00'},
    {'num': 3, 'time': '11:00 - 12:00'},
    {'num': 4, 'time': '13:00 - 14:00'},
    {'num': 5, 'time': '14:00 - 15:00'},
  ];

  @override
  void initState() {
    super.initState();
    _fetchTimetable();
  }

  Future<void> _fetchTimetable() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final slots = await ApiService.getTeacherTimetables();
      if (mounted) {
        setState(() {
          _slots = slots;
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
          _errorMessage = 'Failed to load timetable: $e';
        });
      }
    }
  }

  // Find an assigned slot for a specific day + period
  TimetableSlotModel? _slotFor(int day, int periodNum) {
    try {
      return _slots.firstWhere(
        (s) =>
            s.dayOfWeek == day &&
            s.periodNumber == periodNum &&
            s.subjectId > 0 &&
            s.classGroupId > 0,
      );
    } catch (_) {
      return null;
    }
  }

  // Determine whether a given slot is currently the active period
  bool _isCurrentPeriod(TimetableSlotModel slot) {
    final now = TimeOfDay.now();
    final start = _parseTime(slot.startTime);
    final end = _parseTime(slot.endTime);
    if (start == null || end == null) return false;
    final nowMin = now.hour * 60 + now.minute;
    final startMin = start.hour * 60 + start.minute;
    final endMin = end.hour * 60 + end.minute;
    final todayIso = DateTime.now().weekday;
    return slot.dayOfWeek == todayIso && nowMin >= startMin && nowMin < endMin;
  }

  TimeOfDay? _parseTime(String t) {
    try {
      final parts = t.split(':');
      return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    } catch (_) {
      return null;
    }
  }

  // ─── Build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: _navIcon(Icons.arrow_back_ios_new),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'My Timetable',
          style: TextStyle(
            color: darkBrown,
            fontSize: 22,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const CreateTimetableScreen(),
                ),
              );
              _fetchTimetable();
            },
            icon: _navIcon(Icons.add_rounded, color: primaryBrown),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: primaryBrown))
          : _errorMessage != null
          ? _buildError()
          : RefreshIndicator(
              onRefresh: _fetchTimetable,
              color: primaryBrown,
              child: _slots.isEmpty ? _buildEmptyState() : _buildGrid(),
            ),
    );
  }

  Widget _navIcon(IconData icon, {Color color = darkBrown}) {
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
      child: Icon(icon, color: color, size: 18),
    );
  }

  // ─── Grid Body ────────────────────────────────────────────────────────
  Widget _buildGrid() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Legend row
          _buildLegend(),
          const SizedBox(height: 16),

          // Scrollable grid table
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: _buildTable(),
          ),

          const SizedBox(height: 20),
          _buildFooter(),
        ],
      ),
    );
  }

  Widget _buildLegend() {
    return Row(
      children: [
        _legendDot(activeCell, 'Current Period'),
        const SizedBox(width: 16),
        _legendDot(whiteBg, 'Scheduled'),
        const SizedBox(width: 16),
        _legendDot(softNude.withValues(alpha: 0.4), 'Free'),
      ],
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: borderBrown.withValues(alpha: 0.5)),
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11, color: mutedBrown)),
      ],
    );
  }

  Widget _buildTable() {
    // Each period column = 130 wide; Day column = 80 wide
    const double dayColW = 80;
    const double periodColW = 130;
    const double rowH = 80;
    const double headerH = 44;

    final int numPeriods = _periods.length;

    return Table(
      border: TableBorder.all(
        color: borderBrown.withValues(alpha: 0.35),
        width: 1,
        borderRadius: BorderRadius.circular(12),
      ),
      columnWidths: {
        0: const FixedColumnWidth(dayColW),
        for (int i = 1; i <= numPeriods; i++)
          i: const FixedColumnWidth(periodColW),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        // ── Header Row ──
        TableRow(
          decoration: const BoxDecoration(
            color: headerBg,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(11),
              topRight: Radius.circular(11),
            ),
          ),
          children: [
            // Corner cell
            SizedBox(
              height: headerH,
              child: const Center(
                child: Text(
                  'Day',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
            // Period header cells
            for (final p in _periods)
              SizedBox(
                height: headerH,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'P${p['num']}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        p['time'],
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),

        // ── Data Rows (one per day) ──
        for (final dayInfo in _daysInfo)
          TableRow(
            decoration: const BoxDecoration(color: whiteBg),
            children: [
              // Day label
              SizedBox(
                height: rowH,
                child: Container(
                  color: softNude.withValues(alpha: 0.45),
                  alignment: Alignment.center,
                  child: Text(
                    (dayInfo['name'] as String).substring(0, 3).toUpperCase(),
                    style: const TextStyle(
                      color: darkBrown,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
              // Period cells
              for (final period in _periods)
                _buildCell(dayInfo['day'], period['num'], rowH),
            ],
          ),
      ],
    );
  }

  Widget _buildCell(int day, int periodNum, double height) {
    final slot = _slotFor(day, periodNum);
    final isActive = slot != null && _isCurrentPeriod(slot);
    final isFree = slot == null;

    Color cellBg = isFree
        ? softNude.withValues(alpha: 0.18)
        : isActive
        ? activeCell
        : whiteBg;

    return GestureDetector(
      onTap: slot != null ? () => _showSlotBottomSheet(context, slot) : null,
      child: Container(
        height: height,
        color: cellBg,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: isFree
            ? Center(
                child: Text(
                  'Free',
                  style: TextStyle(
                    color: mutedBrown.withValues(alpha: 0.5),
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isActive)
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(right: 4),
                          decoration: const BoxDecoration(
                            color: Color(0xFF388E3C),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Text(
                          'LIVE',
                          style: const TextStyle(
                            color: Color(0xFF388E3C),
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  Text(
                    slot.subjectName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: darkBrown,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    slot.className,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: mutedBrown.withValues(alpha: 0.8),
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Icon(
                        Icons.touch_app_rounded,
                        size: 9,
                        color: primaryBrown.withValues(alpha: 0.6),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        'Tap',
                        style: TextStyle(
                          color: primaryBrown.withValues(alpha: 0.7),
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  // ─── States ───────────────────────────────────────────────────────────
  Widget _buildEmptyState() {
    return ListView(
      children: [
        const SizedBox(height: 120),
        Center(
          child: Column(
            children: [
              Icon(
                Icons.calendar_today_rounded,
                size: 64,
                color: mutedBrown.withValues(alpha: 0.4),
              ),
              const SizedBox(height: 16),
              Text(
                'No timetable entries yet',
                style: TextStyle(
                  color: mutedBrown.withValues(alpha: 0.7),
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Tap the + button to create your first slot',
                style: TextStyle(
                  color: mutedBrown.withValues(alpha: 0.5),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _errorMessage!,
              style: const TextStyle(color: errorColor, fontSize: 14),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _fetchTimetable,
              style: ElevatedButton.styleFrom(backgroundColor: primaryBrown),
              child: const Text('Retry', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.schedule_rounded,
          color: mutedBrown.withValues(alpha: 0.55),
          size: 13,
        ),
        const SizedBox(width: 5),
        Text(
          'Tap any scheduled cell to generate QR or edit attendance',
          style: TextStyle(
            color: mutedBrown.withValues(alpha: 0.6),
            fontSize: 11,
            fontStyle: FontStyle.italic,
          ),
        ),
      ],
    );
  }

  void _showSlotBottomSheet(BuildContext context, TimetableSlotModel slot) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _SlotBottomSheet(
        slot: slot,
        onDelete: () async {
          Navigator.pop(sheetContext); // Close bottom sheet

          setState(() => _isLoading = true);
          try {
            await ApiService.deleteTimetable(slot.id);
            if (!context.mounted) return;

            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Timetable slot deleted successfully'),
                backgroundColor: Color(0xFFA67B5B), // primaryBrown
              ),
            );
            _fetchTimetable();
          } on ApiException catch (e) {
            if (!context.mounted) return;
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(e.message),
                backgroundColor: "errorColor" == "errorColor"
                    ? Color(0xFFD32F2F)
                    : Colors.red,
              ),
            );
          } catch (_) {
            if (!context.mounted) return;
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Failed to delete slot'),
                backgroundColor: Color(0xFFD32F2F),
              ),
            );
          }
        },
        onDeleteSession: () async {
          if (slot.activeSessionId == null) return;
          Navigator.pop(sheetContext); // Close bottom sheet

          setState(() => _isLoading = true);
          try {
            await ApiService.deleteSession(slot.activeSessionId!);
            if (!context.mounted) return;

            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Attendance session deleted successfully'),
                backgroundColor: Color(0xFFA67B5B),
              ),
            );
            _fetchTimetable();
          } on ApiException catch (e) {
            if (!context.mounted) return;
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(e.message), backgroundColor: Colors.red),
            );
          } catch (_) {
            if (!context.mounted) return;
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Failed to delete session'),
                backgroundColor: Colors.red,
              ),
            );
          }
        },
      ),
    );
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// Bottom Sheet — unchanged from original (mostly)
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class _SlotBottomSheet extends StatelessWidget {
  final TimetableSlotModel slot;
  final VoidCallback onDelete;
  final VoidCallback onDeleteSession;

  const _SlotBottomSheet({
    required this.slot,
    required this.onDelete,
    required this.onDeleteSession,
  });

  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color softNude = Color(0xFFE8D5C4);
  static const Color whiteColor = Color(0xFFFFFFFF);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: whiteColor,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 20,
            offset: Offset(0, -5),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle
          Container(
            margin: const EdgeInsets.only(top: 12),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: mutedBrown.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 24),

          // Slot Info Card
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: softNude.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: primaryBrown.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.schedule_rounded,
                    color: primaryBrown,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${slot.subjectName} — ${slot.className}',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: darkBrown,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${slot.dayOfWeek} · ${slot.startTime} – ${slot.endTime}',
                        style: TextStyle(
                          fontSize: 13,
                          color: mutedBrown.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),

          // Action Buttons
          if (slot.activeSessionId == null)
            _actionButton(
              context: context,
              label: 'General QR Code (Start Session)',
              icon: Icons.qr_code_2_rounded,
              bgColor: primaryBrown,
              fgColor: whiteColor,
              onPressed: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GenerateQRScreen(
                      subject: slot.subjectName,
                      classSection: slot.className,
                      day: slot.dayOfWeekName,
                      period: '${slot.startTime} - ${slot.endTime}',
                      timetableId: slot.id,
                    ),
                  ),
                );
              },
            )
          else if (slot.activeSessionStatus == 'OPEN')
            _actionButton(
              context: context,
              label: 'Resume Active Session',
              icon: Icons.play_circle_outline_rounded,
              bgColor: Colors.orange.shade700,
              fgColor: whiteColor,
              onPressed: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GenerateQRScreen(
                      subject: slot.subjectName,
                      classSection: slot.className,
                      day: slot.dayOfWeekName,
                      period: '${slot.startTime} - ${slot.endTime}',
                      timetableId: slot.id,
                    ),
                  ),
                );
              },
            )
          else if (slot.activeSessionStatus == 'CLOSED') ...[
            _actionButton(
              context: context,
              label: 'View Attendance',
              icon: Icons.assignment_rounded,
              bgColor: Colors.blue.shade700,
              fgColor: whiteColor,
              onPressed: () {
                final summary = {
                  'timetable_id': slot.id,
                  'subject': slot.subjectName,
                  'class_name': slot.className,
                  'period': '${slot.startTime} - ${slot.endTime}',
                };
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SessionDetailsScreen(
                      summaryData: summary,
                      selectedDate: DateTime.now(), // Today
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            _actionButton(
              context: context,
              label: 'Start New Session (Restart)',
              icon: Icons.refresh_rounded,
              bgColor: primaryBrown,
              fgColor: whiteColor,
              onPressed: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GenerateQRScreen(
                      subject: slot.subjectName,
                      classSection: slot.className,
                      day: slot.dayOfWeekName,
                      period: '${slot.startTime} - ${slot.endTime}',
                      timetableId: slot.id,
                    ),
                  ),
                );
              },
            ),
          ],

          const SizedBox(height: 12),

          // Delete Session Button (if session exists)
          if (slot.activeSessionId != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: TextButton.icon(
                  onPressed: () => showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Delete Session?'),
                      content: const Text(
                        'This will permanently delete today\'s attendance session and all its records.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Cancel'),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            onDeleteSession();
                          },
                          child: const Text(
                            'Delete',
                            style: TextStyle(color: Colors.red),
                          ),
                        ),
                      ],
                    ),
                  ),
                  icon: const Icon(
                    Icons.delete_forever_rounded,
                    size: 20,
                    color: Colors.orange,
                  ),
                  label: const Text(
                    'Delete Attendance Session',
                    style: TextStyle(fontSize: 14, color: Colors.orange),
                  ),
                ),
              ),
            ),

          const SizedBox(height: 12),

          // Delete Slot Button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: TextButton.icon(
                onPressed: () => showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Delete Timetable Entry?'),
                    content: const Text(
                      'This timetable slot will be permanently removed.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          onDelete();
                        },
                        child: const Text(
                          'Delete',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ],
                  ),
                ),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: Colors.red,
                ),
                label: const Text(
                  'Delete Timetable Entry',
                  style: TextStyle(fontSize: 14, color: Colors.red),
                ),
              ),
            ),
          ),

          const SizedBox(height: 32),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
        ],
      ),
    );
  }

  Widget _actionButton({
    required BuildContext context,
    required String label,
    required IconData icon,
    required Color bgColor,
    required Color fgColor,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: SizedBox(
        width: double.infinity,
        height: 56,
        child: ElevatedButton.icon(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: bgColor,
            foregroundColor: fgColor,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          icon: Icon(icon, size: 22),
          label: Text(
            label,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}
