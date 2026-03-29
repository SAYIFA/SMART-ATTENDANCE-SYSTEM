import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../login_ui.dart';
import '../config/api_config.dart';
import '../services/auth_storage.dart';

/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/// Auth Utilities — Centralized Session & Logout Management
/// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
///
/// USAGE:
///   - Manual logout:   AuthUtils.logout(context);
///   - With confirm:    AuthUtils.confirmLogout(context);
///   - Auto (401):      AuthUtils.forceLogout();  // uses global navigator key
///
/// SECURITY:
///   - Clears JWT tokens, role, username, all session data
///   - Blacklists refresh token on backend (if available)
///   - Prevents back-navigation to dashboard via pushAndRemoveUntil
///   - Handles expired tokens automatically via 401 interceptor
class AuthUtils {
  AuthUtils._(); // Prevent instantiation

  /// Global navigator key — set this on MaterialApp
  /// so that 401 auto-logout can navigate without BuildContext.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  // ── Theme colors (consistent with app) ──
  static const Color _darkBrown = Color(0xFF5D4037);
  static const Color _mutedBrown = Color(0xFF8D7B6C);
  static const Color _errorColor = Color(0xFFD32F2F);

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // PUBLIC API
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// Read stored JWT access token
  static Future<String?> getToken() => AuthStorage.getAccessToken();

  /// Read stored user role
  static Future<String?> getUserRole() => AuthStorage.getUserRole();

  /// Clear all session data from storage
  static Future<void> clearSession() => AuthStorage.clearAll();

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // LOGOUT (with context)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// Full logout: clear storage → redirect to login → blacklist token in background.
  /// Use this when you have a BuildContext available.
  static Future<void> logout(BuildContext context) async {
    // 1. Clear all local auth data FIRST — this always works even without network
    await AuthStorage.clearAll();

    // 2. Navigate to login and remove all routes from stack
    if (context.mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false, // Remove ALL routes — prevents back navigation
      );
    }

    // 3. Blacklist refresh token on backend in background (best-effort)
    // Done AFTER navigation so it doesn't block the UI
    _blacklistTokenOnServer();
  }

  /// Show a styled confirmation dialog, then logout if confirmed.
  static Future<void> confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: _errorColor.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.logout_rounded, color: _errorColor, size: 28),
        ),
        title: const Text(
          'Logout',
          style: TextStyle(
            color: _darkBrown,
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
        content: const Text(
          'Are you sure you want to logout?\nYou will need to login again to access the app.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _mutedBrown, fontSize: 14, height: 1.5),
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          // Cancel button
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: OutlinedButton.styleFrom(
              foregroundColor: _mutedBrown,
              side: BorderSide(color: _mutedBrown.withValues(alpha: 0.3)),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Cancel',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 12),
          // Logout button
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _errorColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
            child: const Text(
              'Logout',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await logout(context);
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // FORCE LOGOUT (401 auto-logout — no BuildContext needed)
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// Force logout triggered by 401 interceptor.
  /// Uses the global navigatorKey — no BuildContext required.
  static Future<void> forceLogout() async {
    // 1. Clear all stored tokens & session data
    await AuthStorage.clearAll();

    // 2. Navigate to login using global navigator key
    final navigator = navigatorKey.currentState;
    if (navigator != null) {
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
  // PRIVATE HELPERS
  // ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

  /// Best-effort: tell the backend to blacklist the refresh token.
  /// Fails silently if network is unavailable or token is already expired.
  static Future<void> _blacklistTokenOnServer() async {
    try {
      final token = await AuthStorage.getAccessToken();
      final refreshToken = await AuthStorage.getRefreshToken();

      if (token == null || refreshToken == null) return;

      await http
          .post(
            Uri.parse(ApiConfig.logout),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'refresh': refreshToken}),
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Fail silently
    }
  }
}
