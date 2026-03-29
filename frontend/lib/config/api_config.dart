// HOW TO SWITCH BASE URL FOR PRODUCTION:
//   1. Change [baseUrl] below to your production server URL.
//   2. For Android emulator → use 10.0.2.2 instead of localhost.
//   3. For real device on same Wi-Fi → use your PC's local IP.
//   4. For production → use your deployed server URL (https://your-domain.com/api).

class ApiConfig {
  // ── Base URL ──────────────────────────────────────────────────────
  // Development (local machine — Django default port)
  // static const String baseUrl = 'http://192.168.0.110:8000/api';

  // Android Emulator (uncomment for emulator testing)
  // static const String baseUrl = 'http://192.168.0.110:8000/api';

  // Physical Device Testing via USB (uses `adb reverse tcp:8000 tcp:8000`)
  // static const String baseUrl = 'http://192.168.0.110:8000/api';

  // Ngrok tunnel — works on any network incl. Mobile Data
  // static const String baseUrl =
  //     'https://samual-nonprescribed-lydia.ngrok-free.dev/api';

  // Auto-injected by deploy script for Wi-Fi testing
  static const String baseUrl = 'http://192.168.1.40:8000/api';

  // Production (uncomment and set your production URL)
  // static const String baseUrl = 'https://your-production-server.com/api';

  // ── Auth Endpoints (login-only, no registration) ──────────────────
  static const String login = '$baseUrl/accounts/login/';
  static const String logout = '$baseUrl/accounts/logout/';
  static const String tokenRefresh = '$baseUrl/accounts/token/refresh/';
  static const String changePassword = '$baseUrl/accounts/change-password/';
  static const String forgotPassword = '$baseUrl/accounts/forgot-password/';
  static const String resetPassword = '$baseUrl/accounts/reset-password/';
  static const String profile = '$baseUrl/accounts/profile/';
  static const String profileUpdate = '$baseUrl/accounts/profile/update/';
  static const String studentProfile = '$baseUrl/accounts/student/profile/';

  // ── Face Endpoints ────────────────────────────────────────────────
  static const String faceRegister = '$baseUrl/accounts/student/face/register/';
  static const String faceVerify = '$baseUrl/accounts/student/face/verify/';

  // ── Core API (DRF Router) ─────────────────────────────────────────
  static const String users = '$baseUrl/users/';
  static const String departments = '$baseUrl/departments/';
  static const String classes = '$baseUrl/classes/';
  static const String subjects = '$baseUrl/subjects/';
  static const String studentProfiles = '$baseUrl/student-profiles/';
  static const String timetables = '$baseUrl/timetables/';
  static const String timetableSlots = '$baseUrl/timetable-slots/';
  static const String timetablesToday = '$baseUrl/timetables/today/';
  static const String attendanceSessions = '$baseUrl/attendance-sessions/';
  static const String sessionInfo =
      '$baseUrl/attendance-sessions/session-info/';
  static const String attendanceRecords = '$baseUrl/attendance-records/';

  // ── Core API Custom Actions ───────────────────────────────────────
  static const String registerFaceProfile =
      '$baseUrl/student-profiles/register_face/';
  static const String generateQrSession =
      '$baseUrl/attendance-sessions/generate_qr/';
  static const String markAttendance =
      '$baseUrl/attendance-records/mark_attendance/';
  static String toggleStatus(int recordId) =>
      '$baseUrl/attendance-records/$recordId/toggle_status/';
  static const String attendanceReport = '$baseUrl/attendance-records/report/';

  // ── Teacher Dedicated Endpoints ───────────────────────────────────
  static const String teacherGenerateQr = '$baseUrl/teacher/qr/generate/';
  static const String teacherCloseSession = '$baseUrl/teacher/session/close/';
  static const String teacherDeleteSession = '$baseUrl/teacher/session/delete/';
  static const String teacherActiveSessions =
      '$baseUrl/teacher/sessions/active/';
  static const String teacherClasses = '$baseUrl/teacher/classes/';
  static const String teacherTodayTimetable =
      '$baseUrl/teacher/timetable/today/';
  static String sessionAttendance(String sessionId) =>
      '$baseUrl/teacher/session/$sessionId/attendance/';
  static String updateSessionAttendance(String sessionId) =>
      '$baseUrl/teacher/session/$sessionId/attendance/update/';

  // ── Manual Attendance (Date Search) ──
  static const String teacherAttendanceSearch =
      '$baseUrl/teacher/attendance/search/';
  static const String teacherAttendanceDetails =
      '$baseUrl/teacher/attendance/details/';
  static const String teacherAttendanceUpdate =
      '$baseUrl/teacher/attendance/update/';
  static const String teacherAttendanceReport =
      '$baseUrl/teacher/attendance/report/';

  static const String myAttendance =
      '$baseUrl/attendance-records/my_attendance/';

  // ── Timeouts ──────────────────────────────────────────────────────
  static const Duration connectTimeout = Duration(seconds: 30);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration uploadTimeout = Duration(seconds: 120);
}
