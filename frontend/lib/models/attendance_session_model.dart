/// Model for POST /api/teacher/qr/generate/ response
class AttendanceSessionModel {
  final String sessionId;
  final String className;
  final String qrCodeBase64;
  final String createdAt;
  final String expiresAt;
  final bool isActive;

  AttendanceSessionModel({
    required this.sessionId,
    required this.className,
    required this.qrCodeBase64,
    required this.createdAt,
    required this.expiresAt,
    required this.isActive,
  });

  factory AttendanceSessionModel.fromJson(Map<String, dynamic> json) {
    final session = json['session'] ?? {};
    final classInfo = session['class'] ?? {};

    return AttendanceSessionModel(
      sessionId: session['session_id'] ?? json['session_id'] ?? '',
      className: classInfo['name'] ?? '',
      qrCodeBase64: json['qr_code'] ?? '',
      createdAt: session['created_at'] ?? json['created_at'] ?? '',
      expiresAt: json['expires_at'] ?? '',
      isActive: session['is_active'] ?? json['is_active'] ?? true,
    );
  }
}

/// Model for GET /api/teacher/sessions/active/ response items
class ActiveSessionModel {
  final String sessionId;
  final String className;
  final String createdAt;
  final int durationMinutes;
  final int presentCount;
  final int totalStudents;
  final double attendancePercentage;

  ActiveSessionModel({
    required this.sessionId,
    required this.className,
    required this.createdAt,
    required this.durationMinutes,
    required this.presentCount,
    required this.totalStudents,
    required this.attendancePercentage,
  });

  factory ActiveSessionModel.fromJson(Map<String, dynamic> json) {
    final attendance = json['attendance'] ?? {};
    return ActiveSessionModel(
      sessionId: json['session_id'] ?? '',
      className: json['class'] ?? '',
      createdAt: json['created_at'] ?? '',
      durationMinutes: json['duration_minutes'] ?? 0,
      presentCount: attendance['present'] ?? 0,
      totalStudents: attendance['total'] ?? 0,
      attendancePercentage: (attendance['percentage'] ?? 0).toDouble(),
    );
  }
}

/// Model for POST /api/teacher/session/close/ response
class SessionCloseResult {
  final bool success;
  final String message;
  final int totalStudents;
  final int present;
  final int absent;
  final double attendancePercentage;

  SessionCloseResult({
    required this.success,
    required this.message,
    required this.totalStudents,
    required this.present,
    required this.absent,
    required this.attendancePercentage,
  });

  factory SessionCloseResult.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] ?? {};
    return SessionCloseResult(
      success: json['success'] ?? false,
      message: json['message'] ?? '',
      totalStudents: stats['total_students'] ?? 0,
      present: stats['present'] ?? 0,
      absent: stats['absent'] ?? 0,
      attendancePercentage: (stats['attendance_percentage'] ?? 0).toDouble(),
    );
  }
}
