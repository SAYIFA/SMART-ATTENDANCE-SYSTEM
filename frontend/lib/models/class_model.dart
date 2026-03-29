class ClassModel {
  final int id;
  final String department;
  final String program;
  final int year;
  final String section;
  final String name;

  ClassModel({
    required this.id,
    required this.department,
    required this.program,
    required this.year,
    required this.section,
    required this.name,
  });

  factory ClassModel.fromJson(Map<String, dynamic> json) {
    return ClassModel(
      id: json['id'],
      department: json['department'],
      program: json['program'],
      year: json['year'],
      section: json['section'],
      name: json['name'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'department': department,
      'program': program,
      'year': year,
      'section': section,
      'name': name,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClassModel && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return name;
  }
}
