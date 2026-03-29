/// Result from POST /api/accounts/student/face/verify/
class AttendanceResultModel {
  final bool success;
  final String message;
  final bool faceMatch;
  final double faceDistance;
  final double matchPercentage;
  final bool gpsValid;
  final double gpsDistanceM;
  final String sessionId;

  AttendanceResultModel({
    required this.success,
    required this.message,
    required this.faceMatch,
    required this.faceDistance,
    required this.matchPercentage,
    required this.gpsValid,
    required this.gpsDistanceM,
    required this.sessionId,
  });

  factory AttendanceResultModel.fromJson(Map<String, dynamic> json) {
    return AttendanceResultModel(
      success: json['message'] != null,
      message: json['message'] ?? json['error'] ?? 'Unknown error',
      faceMatch: json['face_match'] ?? false,
      faceDistance: (json['face_distance'] ?? 0).toDouble(),
      matchPercentage: (json['match_percentage'] ?? 0).toDouble(),
      gpsValid: json['gps_valid'] ?? false,
      gpsDistanceM: (json['gps_distance_m'] ?? 0).toDouble(),
      sessionId: json['session_id'] ?? '',
    );
  }
}
