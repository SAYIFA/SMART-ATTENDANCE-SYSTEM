import 'package:flutter/material.dart';
import '../models/user_model.dart';
import '../services/api_service.dart';
import '../services/auth_storage.dart';
import '../services/api_exception.dart';

/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// AuthProvider — ChangeNotifier-based auth state
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
///
/// Use with Provider or ListenableBuilder if you adopt Provider pattern.
/// Also works standalone — screens can instantiate directly.
///
/// USAGE:
///   final auth = AuthProvider();
///   await auth.login('STU001', 'pass');
///   if (auth.isLoggedIn) { ... }
class AuthProvider extends ChangeNotifier {
  UserModel? _user;
  bool _isLoading = false;
  String? _errorMessage;

  // ── Getters ────────────────────────────────────────────────────
  UserModel? get user => _user;
  bool get isLoggedIn => _user != null;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get displayName =>
      _user?.name.isNotEmpty == true ? _user!.name : (_user?.regNo ?? '');
  String get role => _user?.role ?? '';

  // ── Init (check saved session) ────────────────────────────────
  Future<void> init() async {
    _user = await AuthStorage.getSavedUser();
    notifyListeners();
  }

  // ── Login ─────────────────────────────────────────────────────
  Future<bool> login(String regNo, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _user = await ApiService.login(regNo, password);
      _isLoading = false;
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Connection failed. Please try again.';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ── Logout ────────────────────────────────────────────────────
  Future<void> logout() async {
    _user = null;
    _errorMessage = null;
    await ApiService.logout();
    notifyListeners();
  }

  // ── Clear error ───────────────────────────────────────────────
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }
}
