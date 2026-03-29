import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:http_parser/http_parser.dart';
import '../config/api_config.dart';
import '../models/user_model.dart';
import '../models/attendance_result_model.dart';
import '../models/attendance_session_model.dart';
import '../models/student_profile_model.dart';
import '../models/report_model.dart';
import 'auth_storage.dart';
import 'api_exception.dart';
import '../utils/auth_utils.dart';
import '../models/class_model.dart';
import '../models/timetable_model.dart';

/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// Centralized API Service
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
///
/// All backend communication flows through this single class.
///
/// ERROR HANDLING STRATEGY:
///   1. Network errors (no internet) → throws ApiException(isNetworkError: true)
///   2. 401 Unauthorized → attempts token refresh once, retries original request
///   3. 403 Forbidden → throws ApiException(isForbidden: true)
///   4. 400 Bad Request → parses DRF error body, throws ApiException with message
///   5. 500 Server Error → throws ApiException(isServerError: true)
///   6. All exceptions bubble up to UI layer for display
///
/// USAGE:
///   try {
///     final user = await ApiService.login('STU001', 'password');
///   } on ApiException catch (e) {
///     showError(e.message);
///     if (e.isUnauthorized) navigateToLogin();
///   }
class ApiService {
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // PRIVATE HELPERS
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// Build common headers (JSON content type + JWT if available)
  static Future<Map<String, String>> _headers({bool requireAuth = true}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      'ngrok-skip-browser-warning': 'true', // Bypass ngrok interstitial
    };

    if (requireAuth) {
      final token = await AuthStorage.getAccessToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  /// Build multipart headers (no Content-Type — http package sets it)
  static Future<Map<String, String>> _authHeaders() async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'ngrok-skip-browser-warning': 'true',
    };
    final token = await AuthStorage.getAccessToken();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  /// Unified response handler
  static dynamic _handleResponse(http.Response response) {
    final body = response.body.isNotEmpty ? jsonDecode(response.body) : null;

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return body;
    }

    final message = ApiException.extractMessage(body);

    throw ApiException(
      message: message,
      statusCode: response.statusCode,
      data: body,
    );
  }

  /// Unified GET request with auto-retry on 401
  static Future<dynamic> _get(String url, {bool requireAuth = true}) async {
    try {
      final response = await http
          .get(
            Uri.parse(url),
            headers: await _headers(requireAuth: requireAuth),
          )
          .timeout(ApiConfig.receiveTimeout);

      // Auto-refresh on 401
      if (response.statusCode == 401 && requireAuth) {
        final refreshed = await _tryRefreshToken();
        if (refreshed) {
          final retryResponse = await http
              .get(Uri.parse(url), headers: await _headers(requireAuth: true))
              .timeout(ApiConfig.receiveTimeout);
          return _handleResponse(retryResponse);
        }
      }

      return _handleResponse(response);
    } on TimeoutException {
      throw ApiException(
        message:
            'Request timed out. Please check your Wi-Fi connection and ensure the server is reachable.',
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Connection failed. Please check your network.',
      );
    }
  }

  /// Unified GET request returning raw response for file downloads
  static Future<http.Response> _getRaw(
    String url, {
    bool requireAuth = true,
  }) async {
    try {
      final response = await http
          .get(
            Uri.parse(url),
            headers: await _headers(requireAuth: requireAuth),
          )
          .timeout(ApiConfig.receiveTimeout);

      if (response.statusCode == 401 && requireAuth) {
        final refreshed = await _tryRefreshToken();
        if (refreshed) {
          return await http
              .get(
                Uri.parse(url),
                headers: await _headers(requireAuth: requireAuth),
              )
              .timeout(ApiConfig.receiveTimeout);
        }
      }
      return response;
    } on TimeoutException {
      throw ApiException(
        message: 'Request timed out. Please check your Wi-Fi connection.',
        statusCode: 408,
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Connection failed. Please check your network.',
      );
    }
  }

  /// Unified POST request with auto-retry on 401
  static Future<dynamic> _post(
    String url,
    Map<String, dynamic> body, {
    bool requireAuth = true,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse(url),
            headers: await _headers(requireAuth: requireAuth),
            body: jsonEncode(body),
          )
          .timeout(ApiConfig.receiveTimeout);

      // Auto-refresh on 401
      if (response.statusCode == 401 && requireAuth) {
        final refreshed = await _tryRefreshToken();
        if (refreshed) {
          final retryResponse = await http
              .post(
                Uri.parse(url),
                headers: await _headers(requireAuth: true),
                body: jsonEncode(body),
              )
              .timeout(ApiConfig.receiveTimeout);
          return _handleResponse(retryResponse);
        }
      }

      return _handleResponse(response);
    } on TimeoutException {
      throw ApiException(
        message:
            'Request timed out. Please check your Wi-Fi connection and ensure the server is reachable.',
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Connection failed. Please check your network.',
      );
    }
  }

  /// Unified PUT request with auto-retry on 401
  static Future<dynamic> _put(
    String url,
    Map<String, dynamic> body, {
    bool requireAuth = true,
  }) async {
    try {
      final response = await http
          .put(
            Uri.parse(url),
            headers: await _headers(requireAuth: requireAuth),
            body: jsonEncode(body),
          )
          .timeout(ApiConfig.receiveTimeout);

      if (response.statusCode == 401 && requireAuth) {
        final refreshed = await _tryRefreshToken();
        if (refreshed) {
          final retryResponse = await http
              .put(
                Uri.parse(url),
                headers: await _headers(requireAuth: true),
                body: jsonEncode(body),
              )
              .timeout(ApiConfig.receiveTimeout);
          return _handleResponse(retryResponse);
        }
      }

      return _handleResponse(response);
    } on TimeoutException {
      throw ApiException(
        message: 'Request timed out. Please check your Wi-Fi connection.',
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Connection failed. Please check your network.',
      );
    }
  }

  /// Unified DELETE request with auto-retry on 401
  static Future<dynamic> _delete(
    String url, {
    bool requireAuth = true,
    Map<String, dynamic>? body,
  }) async {
    try {
      final request = http.Request('DELETE', Uri.parse(url));
      request.headers.addAll(await _headers(requireAuth: requireAuth));
      if (body != null) {
        request.body = jsonEncode(body);
      }
      final streamResponse = await http.Client()
          .send(request)
          .timeout(ApiConfig.receiveTimeout);
      final response = await http.Response.fromStream(streamResponse);

      if (response.statusCode == 401 && requireAuth) {
        final refreshed = await _tryRefreshToken();
        if (refreshed) {
          final retryReq = http.Request('DELETE', Uri.parse(url));
          retryReq.headers.addAll(await _headers(requireAuth: true));
          if (body != null) {
            retryReq.body = jsonEncode(body);
          }
          final retryStream = await http.Client()
              .send(retryReq)
              .timeout(ApiConfig.receiveTimeout);
          final retryResponse = await http.Response.fromStream(retryStream);
          return _handleResponse(retryResponse);
        }
      }

      return _handleResponse(response);
    } on TimeoutException {
      throw ApiException(
        message: 'Request timed out. Please check your network.',
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Connection failed. Please check your network.',
      );
    }
  }

  /// Attempt to refresh the JWT access token
  static Future<bool> _tryRefreshToken() async {
    try {
      final refreshToken = await AuthStorage.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) return false;

      final response = await http
          .post(
            Uri.parse(ApiConfig.tokenRefresh),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh': refreshToken}),
          )
          .timeout(ApiConfig.receiveTimeout);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        await AuthStorage.updateAccessToken(data['access']);
        return true;
      }
      // Refresh token is also expired → force logout
      await AuthUtils.forceLogout();
      return false;
    } catch (_) {
      await AuthUtils.forceLogout();
      return false;
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 1. AUTHENTICATION (login-only, no registration)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// POST /api/accounts/login/
  /// Returns UserModel with JWT tokens, role, and must_change_password flag.
  static Future<UserModel> login(String regNo, String password) async {
    final data = await _post(ApiConfig.login, {
      'reg_no': regNo,
      'password': password,
    }, requireAuth: false);

    final user = UserModel.fromJson(data);
    await AuthStorage.saveAuthData(user);
    return user;
  }

  /// POST /api/accounts/change-password/
  /// Used for first-login password change enforcement.
  static Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    await _post(ApiConfig.changePassword, {
      'old_password': oldPassword,
      'new_password': newPassword,
    });
  }

  /// Clear stored tokens
  static Future<void> logout() async {
    await AuthStorage.clearAll();
  }

  /// POST /api/accounts/forgot-password/
  static Future<Map<String, dynamic>> forgotPassword(
    String registerNumber,
  ) async {
    final data = await _post(ApiConfig.forgotPassword, {
      'register_number': registerNumber,
    }, requireAuth: false);
    return {
      'message': data['message'] ?? 'Code generated.',
      'temp_code': data['temp_code'] ?? '',
      'email_sent': data['email_sent'] ?? false,
    };
  }

  /// POST /api/accounts/reset-password/
  static Future<void> resetPassword({
    required String newPassword,
    required String confirmPassword,
  }) async {
    await _post(ApiConfig.resetPassword, {
      'new_password': newPassword,
      'confirm_password': confirmPassword,
    });
    // Clear flags after success
    await AuthStorage.clearResetPasswordFlag();
    await AuthStorage.clearPasswordChangeFlag();
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 3. GENERAL PROFILE
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// GET /api/accounts/profile/
  static Future<Map<String, dynamic>> getUserProfile() async {
    return await _get(ApiConfig.profile);
  }

  /// POST /api/accounts/profile/update/
  static Future<void> updateProfile({
    required String email,
    required String phone,
  }) async {
    await _post(ApiConfig.profileUpdate, {'email': email, 'phone': phone});
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 4. ATTENDANCE SUBMISSION (Face Verify + GPS + Session)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// POST /api/accounts/student/face/verify/
  ///
  /// Sends:
  ///   - image: face photo (multipart bytes)
  ///   - session_id: from scanned QR code
  ///   - latitude: GPS latitude
  ///   - longitude: GPS longitude
  ///
  /// Returns: AttendanceResultModel with success/failure details.
  static Future<AttendanceResultModel> submitAttendance({
    required Uint8List faceImageBytes,
    required String fileName,
    required String sessionId,
    required double latitude,
    required double longitude,
    required double locationAccuracy,
  }) async {
    try {
      final uri = Uri.parse(ApiConfig.faceVerify);
      final request = http.MultipartRequest('POST', uri);
      request.headers.addAll(await _authHeaders());

      // Add face image (bytes — works on Web + Mobile)
      request.files.add(
        http.MultipartFile.fromBytes(
          'image',
          faceImageBytes,
          filename: fileName,
          contentType: MediaType('image', 'jpeg'),
        ),
      );

      // Add form fields
      request.fields['session_id'] = sessionId;
      request.fields['latitude'] = latitude.toString();
      request.fields['longitude'] = longitude.toString();
      request.fields['location_accuracy'] = locationAccuracy.toString();

      final streamedResponse = await request.send().timeout(
        ApiConfig.uploadTimeout,
      );
      final response = await http.Response.fromStream(streamedResponse);

      // Auto-refresh on 401 (expired token)
      if (response.statusCode == 401) {
        final refreshed = await _tryRefreshToken();
        if (refreshed) {
          // Retry with new token
          final retryRequest = http.MultipartRequest('POST', uri);
          retryRequest.headers.addAll(await _authHeaders());
          retryRequest.files.add(
            http.MultipartFile.fromBytes(
              'image',
              faceImageBytes,
              filename: fileName,
              contentType: MediaType('image', 'jpeg'),
            ),
          );
          retryRequest.fields['session_id'] = sessionId;
          retryRequest.fields['latitude'] = latitude.toString();
          retryRequest.fields['longitude'] = longitude.toString();
          retryRequest.fields['location_accuracy'] = locationAccuracy
              .toString();

          final retryStreamedResponse = await retryRequest.send().timeout(
            ApiConfig.uploadTimeout,
          );
          final retryResponse = await http.Response.fromStream(
            retryStreamedResponse,
          );

          if (retryResponse.statusCode >= 200 &&
              retryResponse.statusCode < 300) {
            final body = jsonDecode(retryResponse.body);
            return AttendanceResultModel.fromJson(body);
          }
          final body = retryResponse.body.isNotEmpty
              ? jsonDecode(retryResponse.body)
              : null;
          throw ApiException(
            message: ApiException.extractMessage(body),
            statusCode: retryResponse.statusCode,
            data: body,
          );
        } else {
          throw ApiException(
            message: 'Session expired. Please log in again.',
            statusCode: 401,
          );
        }
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final body = jsonDecode(response.body);
        return AttendanceResultModel.fromJson(body);
      }

      // Parse error responses with specific messages
      final body = response.body.isNotEmpty ? jsonDecode(response.body) : null;
      final errorMsg = ApiException.extractMessage(body);

      throw ApiException(
        message: errorMsg,
        statusCode: response.statusCode,
        data: body,
      );
    } on http.ClientException {
      throw ApiException(
        message: 'Connection failed. Please check your network.',
      );
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 5. TEACHER: SESSION MANAGEMENT
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// POST /api/teacher/qr/generate/
  /// Creates attendance session and returns QR code.
  static Future<AttendanceSessionModel> createSession({
    required int classId,
    int? periodId,
  }) async {
    final body = <String, dynamic>{'class_id': classId};
    if (periodId != null) body['period_id'] = periodId;

    final data = await _post(ApiConfig.teacherGenerateQr, body);
    return AttendanceSessionModel.fromJson(data);
  }

  /// POST /api/teacher/session/close/
  static Future<SessionCloseResult> closeSession(String sessionId) async {
    final data = await _post(ApiConfig.teacherCloseSession, {
      'session_id': sessionId,
    });
    return SessionCloseResult.fromJson(data);
  }

  /// DELETE /api/teacher/session/delete/
  static Future<void> deleteSession(String sessionId) async {
    await _delete(
      ApiConfig.teacherDeleteSession,
      body: {'session_id': sessionId},
    );
  }

  /// GET /api/teacher/sessions/active/
  static Future<List<ActiveSessionModel>> getActiveSessions() async {
    final data = await _get(ApiConfig.teacherActiveSessions);
    final sessions = (data['active_sessions'] as List)
        .map((s) => ActiveSessionModel.fromJson(s))
        .toList();
    return sessions;
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 5. TEACHER: SESSIONS & QR
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// GET /api/teacher/classes/
  static Future<List<ClassModel>> getTeacherClasses() async {
    final data = await _get(ApiConfig.teacherClasses);
    if (data is List) {
      return data.map((json) => ClassModel.fromJson(json)).toList();
    }
    return [];
  }

  /// Creates an attendance session and generates a QR code
  static Future<AttendanceSessionModel> generateQrSession({
    required int timetableId,
    double? latitude,
    double? longitude,
    double? locationAccuracy,
  }) async {
    final Map<String, dynamic> bodyData = {'timetable_id': timetableId};
    if (latitude != null) bodyData['latitude'] = latitude;
    if (longitude != null) bodyData['longitude'] = longitude;
    if (locationAccuracy != null) {
      bodyData['location_accuracy'] = locationAccuracy;
    }

    final data = await _post(ApiConfig.teacherGenerateQr, bodyData);
    return AttendanceSessionModel.fromJson(data['session'] ?? data);
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 6. STUDENT: PROFILE & FACE REGISTRATION
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// GET /api/student/profile/
  static Future<StudentProfileModel> getStudentProfile() async {
    final data = await _get(ApiConfig.studentProfile);
    return StudentProfileModel.fromJson(data);
  }

  /// POST /api/student/face/register/
  /// Accepts raw bytes + filename (works on Web + Mobile).
  static Future<void> registerFace(
    Uint8List imageBytes,
    String fileName,
  ) async {
    final token = await AuthStorage.getAccessToken();
    if (token == null) {
      throw ApiException(message: 'No auth token', statusCode: 401);
    }

    var request = http.MultipartRequest(
      'POST',
      Uri.parse(ApiConfig.faceRegister),
    );
    request.headers.addAll({'Authorization': 'Bearer $token'});

    // Add image bytes (works on Web + Mobile — no dart:io needed)
    request.files.add(
      http.MultipartFile.fromBytes(
        'images', // Key 'images' expected by backend (list)
        imageBytes,
        filename: fileName,
        contentType: MediaType('image', 'jpeg'),
      ),
    );

    final streamedResponse = await request.send().timeout(
      ApiConfig.uploadTimeout,
    );
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 401) {
      // Handle 401: Refresh token
      final refreshed = await _tryRefreshToken();
      if (refreshed) {
        return registerFace(imageBytes, fileName); // Retry
      } else {
        await AuthUtils.forceLogout();
        throw ApiException(message: 'Session expired', statusCode: 401);
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return; // Success
    } else {
      Map<String, dynamic> errorData = {};
      try {
        errorData = jsonDecode(response.body);
      } catch (_) {}

      final message = ApiException.extractMessage(errorData);
      throw ApiException(
        message: message,
        statusCode: response.statusCode,
        data: errorData,
      );
    }
  }

  /// DELETE /api/accounts/student/face/register/
  /// Clears face data for the current student.
  static Future<void> deleteFaceData() async {
    await _delete(ApiConfig.faceRegister);
  }

  /// POST /api/student/face/register/
  /// Sends multiple captured frames as separate multipart file parts.
  /// Used by the multi-frame camera capture flow (mobile/desktop).
  static Future<void> registerFaceMulti(List<Uint8List> images) async {
    final token = await AuthStorage.getAccessToken();
    if (token == null) {
      throw ApiException(message: 'No auth token', statusCode: 401);
    }

    var request = http.MultipartRequest(
      'POST',
      Uri.parse(ApiConfig.faceRegister),
    );
    request.headers.addAll({'Authorization': 'Bearer $token'});

    // Add each frame as a separate file part under 'images' key
    for (int i = 0; i < images.length; i++) {
      request.files.add(
        http.MultipartFile.fromBytes(
          'images',
          images[i],
          filename: 'frame_$i.jpg',
          contentType: MediaType('image', 'jpeg'),
        ),
      );
    }

    final streamedResponse = await request.send().timeout(
      ApiConfig.uploadTimeout,
    );
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode == 401) {
      final refreshed = await _tryRefreshToken();
      if (refreshed) {
        return registerFaceMulti(images);
      } else {
        await AuthUtils.forceLogout();
        throw ApiException(message: 'Session expired', statusCode: 401);
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return;
    } else {
      Map<String, dynamic> errorData = {};
      try {
        errorData = jsonDecode(response.body);
      } catch (_) {}

      final message = ApiException.extractMessage(errorData);
      throw ApiException(
        message: message,
        statusCode: response.statusCode,
        data: errorData,
      );
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 6. TEACHER: ATTENDANCE REPORT
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// GET /api/attendance-records/report/?class_id=X
  static Future<List<ReportEntryModel>> getAttendanceReport(int classId) async {
    final data = await _get('${ApiConfig.attendanceReport}?class_id=$classId');
    if (data is List) {
      return data.map((e) => ReportEntryModel.fromJson(e)).toList();
    }
    return [];
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 7. TEACHER: TOGGLE ATTENDANCE STATUS
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// POST /api/attendance-records/{id}/toggle_status/
  static Future<Map<String, dynamic>> toggleAttendanceStatus(
    int recordId,
  ) async {
    return await _post(ApiConfig.toggleStatus(recordId), {});
  }

  static Future<Map<String, dynamic>> getSessionInfo(String sessionId) async {
    final data = await _get('${ApiConfig.sessionInfo}?session_id=$sessionId');
    if (data is Map<String, dynamic>) {
      return data;
    }
    throw ApiException(message: 'Invalid session info response');
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 8. CORE: CLASSES, DEPARTMENTS, TIMETABLES
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// GET /api/classes/
  static Future<List<Map<String, dynamic>>> getClasses() async {
    final data = await _get(ApiConfig.classes);
    if (data is List) {
      return data.cast<Map<String, dynamic>>();
    }
    // DRF paginated response
    if (data is Map && data.containsKey('results')) {
      return (data['results'] as List).cast<Map<String, dynamic>>();
    }
    return [];
  }

  /// GET /api/departments/
  static Future<List<Map<String, dynamic>>> getDepartments() async {
    final data = await _get(ApiConfig.departments);
    if (data is List) {
      return data.cast<Map<String, dynamic>>();
    }
    if (data is Map && data.containsKey('results')) {
      return (data['results'] as List).cast<Map<String, dynamic>>();
    }
    return [];
  }

  /// GET /api/timetable-slots/  — typed list
  static Future<List<TimetableSlotModel>> getTeacherTimetables() async {
    // Increase limit to 100 to ensure we get all slots for a teacher's weekly schedule
    final data = await _get('${ApiConfig.timetableSlots}?limit=100');
    List<dynamic> list;
    if (data is List) {
      list = data;
    } else if (data is Map && data.containsKey('results')) {
      list = data['results'] as List;
    } else {
      return [];
    }
    return list.map((json) => TimetableSlotModel.fromJson(json)).toList();
  }

  /// GET /api/timetables/ (raw map version, kept for backward compat)
  static Future<List<Map<String, dynamic>>> getTimetables() async {
    final data = await _get(ApiConfig.timetables);
    if (data is List) {
      return data.cast<Map<String, dynamic>>();
    }
    if (data is Map && data.containsKey('results')) {
      return (data['results'] as List).cast<Map<String, dynamic>>();
    }
    return [];
  }

  /// POST /api/timetable-slots/assign/
  /// The teacher assigns themselves to an open 5x5 slot.
  static Future<void> assignTimetableSlot({
    required int classGroupId,
    required int subjectId,
    required int dayOfWeek,
    required int periodNumber,
  }) async {
    final body = {
      'class_id': classGroupId,
      'subject_id': subjectId,
      'day_of_week': dayOfWeek,
      'period_number': periodNumber,
    };
    await _post('${ApiConfig.timetableSlots}assign/', body);
  }

  /// DELETE /api/timetables/{id}/ (Unassigns teacher/subject)
  static Future<void> deleteTimetable(int id) async {
    final url = '${ApiConfig.timetableSlots}$id/';
    try {
      final response = await http
          .delete(Uri.parse(url), headers: await _headers(requireAuth: true))
          .timeout(ApiConfig.receiveTimeout);
      if (response.statusCode == 401) {
        final refreshed = await _tryRefreshToken();
        if (refreshed) {
          final retryResponse = await http
              .delete(
                Uri.parse(url),
                headers: await _headers(requireAuth: true),
              )
              .timeout(ApiConfig.receiveTimeout);
          if (retryResponse.statusCode >= 200 &&
              retryResponse.statusCode < 300) {
            return;
          }
          _handleResponse(retryResponse);
        }
      }
      if (response.statusCode >= 200 && response.statusCode < 300) return;
      _handleResponse(response);
    } on http.ClientException {
      throw ApiException(
        message: 'Connection failed. Please check your network.',
      );
    }
  }

  /// GET /api/teacher/timetable/today/
  static Future<TodayTimetableResponse> getTodayTimetable() async {
    final data = await _get(ApiConfig.teacherTodayTimetable);
    return TodayTimetableResponse.fromJson(data);
  }

  /// GET /api/subjects/
  static Future<List<Map<String, dynamic>>> getSubjects() async {
    final data = await _get(ApiConfig.subjects);
    if (data is List) {
      return data.cast<Map<String, dynamic>>();
    }
    if (data is Map && data.containsKey('results')) {
      return (data['results'] as List).cast<Map<String, dynamic>>();
    }
    return [];
  }

  /// GET /api/users/
  static Future<List<Map<String, dynamic>>> getUsers() async {
    final data = await _get(ApiConfig.users);
    if (data is List) {
      return data.cast<Map<String, dynamic>>();
    }
    if (data is Map && data.containsKey('results')) {
      return (data['results'] as List).cast<Map<String, dynamic>>();
    }
    return [];
  }

  /// GET /api/attendance-sessions/
  static Future<List<Map<String, dynamic>>> getAttendanceSessions() async {
    final data = await _get(ApiConfig.attendanceSessions);
    if (data is List) {
      return data.cast<Map<String, dynamic>>();
    }
    if (data is Map && data.containsKey('results')) {
      return (data['results'] as List).cast<Map<String, dynamic>>();
    }
    return [];
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 9. TEACHER: SESSION ATTENDANCE VIEW/EDIT
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// GET /api/teacher/session/{sessionId}/attendance/
  static Future<Map<String, dynamic>> getSessionAttendance(
    String sessionId,
  ) async {
    return await _get(ApiConfig.sessionAttendance(sessionId));
  }

  /// POST /api/teacher/session/{sessionId}/attendance/update/
  static Future<Map<String, dynamic>> updateSessionAttendance(
    String sessionId,
    List<Map<String, dynamic>> updates,
  ) async {
    return await _post(ApiConfig.updateSessionAttendance(sessionId), {
      'updates': updates,
    });
  }

  /// GET /api/teacher/attendance/search/?date=YYYY-MM-DD
  static Future<Map<String, dynamic>> searchAttendanceByDate(
    String date,
  ) async {
    final url = '${ApiConfig.teacherAttendanceSearch}?date=$date';
    return await _get(url);
  }

  /// GET /api/teacher/attendance/details/?date=YYYY-MM-DD&timetable_id=X
  static Future<Map<String, dynamic>> getAttendanceDetails(
    String date,
    int timetableId,
  ) async {
    final url =
        '${ApiConfig.teacherAttendanceDetails}?date=$date&timetable_id=$timetableId';
    return await _get(url);
  }

  /// PUT /api/teacher/attendance/update/
  static Future<Map<String, dynamic>> updateAttendanceByDate({
    required String date,
    required int timetableId,
    required List<Map<String, dynamic>> students,
  }) async {
    return await _put(ApiConfig.teacherAttendanceUpdate, {
      'date': date,
      'timetable_id': timetableId,
      'students': students,
    });
  }

  /// GET /api/teacher/attendance/report/?class_id=X&subject_id=Y&range=weekly
  static Future<Uint8List> downloadAttendanceReport({
    required int classId,
    required int subjectId,
    required String range,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    String url =
        '${ApiConfig.teacherAttendanceReport}?class_id=$classId&subject_id=$subjectId&range=$range';

    if (startDate != null) {
      url += '&start_date=${DateFormat('yyyy-MM-dd').format(startDate)}';
    }
    if (endDate != null) {
      url += '&end_date=${DateFormat('yyyy-MM-dd').format(endDate)}';
    }

    final response = await _getRaw(url);
    if (response.statusCode == 200) {
      return response.bodyBytes;
    } else {
      throw ApiException(
        message: 'Failed to download report: ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // 10. STUDENT: MY ATTENDANCE HISTORY
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// GET /api/attendance-records/my_attendance/
  static Future<Map<String, dynamic>> getMyAttendance() async {
    return await _get(ApiConfig.myAttendance);
  }
}
