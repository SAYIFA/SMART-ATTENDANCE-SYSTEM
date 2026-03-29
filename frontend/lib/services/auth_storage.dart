import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';

/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// Token & User Storage
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
///
/// Uses SharedPreferences for cross-platform compatibility (Web + Mobile).
class AuthStorage {
  // ── Keys ────────────────────────────────────────────────────────
  static const _keyAccessToken = 'access_token';
  static const _keyRefreshToken = 'refresh_token';
  static const _keyUserRole = 'user_role';
  static const _keyRegNo = 'reg_no';
  static const _keyUserName = 'user_name';
  static const _keyMustChangePassword = 'must_change_password';
  static const _keyMustResetPassword = 'must_reset_password';
  static const _keyEmail = 'user_email';
  static const _keyPhone = 'user_phone';
  static const _keyFaceRegistered = 'face_registered';

  // ── Save ────────────────────────────────────────────────────────

  /// Persist all auth data from login response
  static Future<void> saveAuthData(UserModel user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAccessToken, user.accessToken);
    await prefs.setString(_keyRefreshToken, user.refreshToken);
    await prefs.setString(_keyUserRole, user.role);
    await prefs.setString(_keyRegNo, user.regNo);
    await prefs.setString(_keyUserName, user.name);
    await prefs.setBool(_keyMustChangePassword, user.mustChangePassword);
    await prefs.setBool(_keyMustResetPassword, user.mustResetPassword);
    if (user.email != null) await prefs.setString(_keyEmail, user.email!);
    if (user.phone != null) await prefs.setString(_keyPhone, user.phone!);
    await prefs.setBool(_keyFaceRegistered, user.faceRegistered);
  }

  /// Update access token (after refresh)
  static Future<void> updateAccessToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAccessToken, token);
  }

  /// Clear the must_change_password flag after successful password change
  static Future<void> clearPasswordChangeFlag() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyMustChangePassword, false);
  }

  /// Clear the must_reset_password flag after successful password reset
  static Future<void> clearResetPasswordFlag() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyMustResetPassword, false);
  }

  // ── Read ────────────────────────────────────────────────────────

  static Future<String?> getAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAccessToken);
  }

  static Future<String?> getRefreshToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyRefreshToken);
  }

  static Future<String?> getUserRole() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyUserRole);
  }

  static Future<String?> getRegNo() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyRegNo);
  }

  static Future<String?> getUserName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyUserName);
  }

  static Future<String?> getEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyEmail);
  }

  static Future<String?> getPhone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyPhone);
  }

  static Future<bool> getMustChangePassword() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyMustChangePassword) ?? false;
  }

  static Future<bool> getMustResetPassword() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyMustResetPassword) ?? false;
  }

  /// Reconstruct UserModel from stored data (for auto-login)
  static Future<UserModel?> getSavedUser() async {
    final prefs = await SharedPreferences.getInstance();
    final access = prefs.getString(_keyAccessToken);
    final refresh = prefs.getString(_keyRefreshToken);
    final role = prefs.getString(_keyUserRole);
    final regNo = prefs.getString(_keyRegNo);
    final name = prefs.getString(_keyUserName);
    final email = prefs.getString(_keyEmail);
    final phone = prefs.getString(_keyPhone);
    final mustChange = prefs.getBool(_keyMustChangePassword) ?? false;
    final mustReset = prefs.getBool(_keyMustResetPassword) ?? false;
    final faceRegistered = prefs.getBool(_keyFaceRegistered) ?? false;

    if (access == null || role == null || regNo == null) return null;

    return UserModel(
      accessToken: access,
      refreshToken: refresh ?? '',
      role: role,
      regNo: regNo,
      name: name ?? '',
      email: email,
      phone: phone,
      faceRegistered: faceRegistered,
      mustChangePassword: mustChange,
      mustResetPassword: mustReset,
    );
  }

  // ── Clear ───────────────────────────────────────────────────────

  /// Clear all auth data on logout
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyAccessToken);
    await prefs.remove(_keyRefreshToken);
    await prefs.remove(_keyUserRole);
    await prefs.remove(_keyRegNo);
    await prefs.remove(_keyUserName);
    await prefs.remove(_keyMustChangePassword);
    await prefs.remove(_keyMustResetPassword);
    await prefs.remove(_keyEmail);
    await prefs.remove(_keyPhone);
    await prefs.remove(_keyFaceRegistered);
  }

  // ── Check ───────────────────────────────────────────────────────

  /// Check if a user session exists
  static Future<bool> isLoggedIn() async {
    final token = await getAccessToken();
    return token != null && token.isNotEmpty;
  }
}
