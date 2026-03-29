/// User model matching the backend's login response.
/// Used after successful authentication to store user data.
class UserModel {
  final String accessToken;
  final String refreshToken;
  final String role;
  final String regNo;
  final String name;
  final String? email;
  final String? phone;
  final bool mustChangePassword;
  final bool mustResetPassword;

  final bool faceRegistered;

  UserModel({
    required this.accessToken,
    required this.refreshToken,
    required this.role,
    required this.regNo,
    required this.name,
    this.email,
    this.phone,
    this.faceRegistered = false,
    required this.mustChangePassword,
    required this.mustResetPassword,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      accessToken: json['access'] ?? '',
      refreshToken: json['refresh'] ?? '',
      role: json['role'] ?? '',
      regNo: json['reg_no'] ?? '',
      name: json['name'] ?? '',
      email: json['email'],
      phone: json['phone'],
      faceRegistered: json['face_registered'] ?? false,
      mustChangePassword: json['must_change_password'] ?? false,
      mustResetPassword: json['must_reset_password'] ?? false,
    );
  }
}
