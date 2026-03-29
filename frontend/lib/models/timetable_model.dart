/// Mirrors the new backend TimetableSlot model (individual 5x5 grid cell).
class TimetableSlotModel {
  final int id;
  final int timetableId;
  final int? teacherId;
  final String teacherName;
  final String teacherRegNo;
  final int classGroupId;
  final String className;
  final int subjectId;
  final String subjectName;
  final String subjectCode;
  final int dayOfWeek; // 1 to 5
  final String dayOfWeekName; // 'Monday', etc.
  final int periodNumber; // 1 to 5
  final String startTime;
  final String endTime;
  final String academicYear;
  final bool? sessionAlreadyCreated;
  final String? activeSessionId;
  final String? activeSessionStatus;

  TimetableSlotModel({
    required this.id,
    this.timetableId = 0,
    this.teacherId,
    this.teacherName = '',
    this.teacherRegNo = '',
    required this.classGroupId,
    this.className = '',
    required this.subjectId,
    this.subjectName = '',
    this.subjectCode = '',
    required this.dayOfWeek,
    this.dayOfWeekName = '',
    required this.periodNumber,
    this.startTime = '',
    this.endTime = '',
    this.academicYear = '',
    this.sessionAlreadyCreated,
    this.activeSessionId,
    this.activeSessionStatus,
  });

  factory TimetableSlotModel.fromJson(Map<String, dynamic> json) {
    return TimetableSlotModel(
      id: json['id'] ?? 0,
      timetableId: json['timetable'] ?? 0,
      teacherId: json['teacher'],
      teacherName: json['teacher_name'] ?? '',
      teacherRegNo: json['teacher_reg_no'] ?? '',
      classGroupId: json['class_group'] ?? json['class_id'] ?? 0,
      className: json['class_name'] ?? '',
      subjectId: json['subject'] ?? json['subject_id'] ?? 0,
      subjectName: json['subject_name'] ?? '',
      subjectCode: json['subject_code'] ?? '',
      dayOfWeek: json['day_of_week'] is int ? json['day_of_week'] : 0,
      dayOfWeekName: json['day_of_week'] is String ? json['day_of_week'] : '',
      periodNumber: json['period_number'] ?? 0,
      startTime: json['start_time'] ?? '',
      endTime: json['end_time'] ?? '',
      academicYear: json['academic_year'] ?? '',
      sessionAlreadyCreated: json['session_already_created'],
      activeSessionId: json['active_session_id'],
      activeSessionStatus: json['active_session_status'],
    );
  }
}

/// Represents the overall 6-month Timetable.
class TimetableModel {
  final int id;
  final int classGroupId;
  final String className;
  final String academicYear;
  final int semester;
  final List<TimetableSlotModel> slots;

  TimetableModel({
    required this.id,
    required this.classGroupId,
    required this.className,
    required this.academicYear,
    required this.semester,
    this.slots = const [],
  });

  factory TimetableModel.fromJson(Map<String, dynamic> json) {
    return TimetableModel(
      id: json['id'] ?? 0,
      classGroupId: json['class_group'] ?? 0,
      className: json['class_name'] ?? '',
      academicYear: json['academic_year'] ?? '',
      semester: json['semester'] ?? 1,
      slots: (json['slots'] as List? ?? [])
          .map((s) => TimetableSlotModel.fromJson(s))
          .toList(),
    );
  }
}

/// Response from GET /api/teacher/timetable/today/
class TodayTimetableResponse {
  final String today;
  final String date;
  final List<TimetableSlotModel> slots;
  final int count;

  TodayTimetableResponse({
    required this.today,
    required this.date,
    required this.slots,
    required this.count,
  });

  factory TodayTimetableResponse.fromJson(Map<String, dynamic> json) {
    return TodayTimetableResponse(
      today: json['today'] ?? '',
      date: json['date'] ?? '',
      slots: (json['slots'] as List? ?? [])
          .map((s) => TimetableSlotModel.fromJson(s))
          .toList(),
      count: json['count'] ?? 0,
    );
  }
}
