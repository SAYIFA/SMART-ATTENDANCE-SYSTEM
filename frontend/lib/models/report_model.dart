/// Single row in GET /api/attendance-records/report/?class_id=X
class ReportEntryModel {
  final int studentId;
  final String regNo;
  final String name;
  final int totalClasses;
  final int attended;
  final double percentage;

  ReportEntryModel({
    required this.studentId,
    required this.regNo,
    required this.name,
    required this.totalClasses,
    required this.attended,
    required this.percentage,
  });

  factory ReportEntryModel.fromJson(Map<String, dynamic> json) {
    return ReportEntryModel(
      studentId: json['student_id'] ?? 0,
      regNo: json['reg_no'] ?? '',
      name: json['name'] ?? '',
      totalClasses: json['total_classes'] ?? 0,
      attended: json['attended'] ?? 0,
      percentage: (json['percentage'] ?? 0).toDouble(),
    );
  }
}
