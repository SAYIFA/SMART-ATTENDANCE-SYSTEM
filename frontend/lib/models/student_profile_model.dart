class StudentProfileModel {
  final String regNo;
  final String name;
  final String role;
  final String department;
  final String email;
  final String phone;
  final bool faceRegistered;
  final DateTime?
  faceRegisteredAt; // nullable — not set until face is registered
  final String year;
  final int embeddingCount;
  final int? registrationCount;
  final int? classGroupId;
  final String? className;

  StudentProfileModel({
    required this.regNo,
    required this.name,
    required this.role,
    required this.department,
    required this.email,
    required this.phone,
    required this.faceRegistered,
    this.faceRegisteredAt,
    this.year = 'N/A',
    this.embeddingCount = 0,
    this.registrationCount = 0,
    this.classGroupId,
    this.className,
  });

  factory StudentProfileModel.fromJson(Map<String, dynamic> json) {
    return StudentProfileModel(
      regNo: (json['reg_no'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      role: (json['role'] ?? '').toString(),
      department: (json['department'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      faceRegistered: json['face_registered'] ?? false,
      faceRegisteredAt: json['face_registered_at'] != null
          ? DateTime.tryParse(json['face_registered_at'].toString())
          : null,
      year: (json['year'] ?? 'N/A').toString(),
      embeddingCount: (json['embedding_count'] as num?)?.toInt() ?? 0,
      registrationCount: (json['registration_count'] as num?)?.toInt() ?? 0,
      classGroupId: (json['class_group'] as num?)?.toInt(),
      className: json['class_group_details']?['name']?.toString(),
    );
  }

  StudentProfileModel copyWith({
    String? regNo,
    String? name,
    String? role,
    String? department,
    String? email,
    String? phone,
    bool? faceRegistered,
    DateTime? faceRegisteredAt,
    String? year,
    int? embeddingCount,
    int? registrationCount,
    int? classGroupId,
    String? className,
  }) {
    return StudentProfileModel(
      regNo: regNo ?? this.regNo,
      name: name ?? this.name,
      role: role ?? this.role,
      department: department ?? this.department,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      faceRegistered: faceRegistered ?? this.faceRegistered,
      faceRegisteredAt: faceRegisteredAt ?? this.faceRegisteredAt,
      year: year ?? this.year,
      embeddingCount: embeddingCount ?? this.embeddingCount,
      registrationCount: registrationCount ?? this.registrationCount,
      classGroupId: classGroupId ?? this.classGroupId,
      className: className ?? this.className,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'reg_no': regNo,
      'name': name,
      'role': role,
      'department': department,
      'email': email,
      'phone': phone,
      'face_registered': faceRegistered,
      'embedding_count': embeddingCount,
      'registration_count': registrationCount,
      'face_registered_at': faceRegisteredAt?.toIso8601String(),
      'year': year,
      'class_group': classGroupId,
      'class_group_details': className != null ? {'name': className} : null,
    };
  }
}
