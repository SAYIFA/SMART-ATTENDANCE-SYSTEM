import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../models/student_profile_model.dart';
import '../services/api_service.dart';
import '../services/api_exception.dart';
import '../utils/permission_utils.dart';
import '../widgets/camera_verify_dialog.dart';

class MarkAttendanceScreen extends StatefulWidget {
  final StudentProfileModel? profile;
  const MarkAttendanceScreen({super.key, this.profile});

  @override
  State<MarkAttendanceScreen> createState() => _MarkAttendanceScreenState();
}

class _MarkAttendanceScreenState extends State<MarkAttendanceScreen> {
  // Soft nude/neutral color palette (matching theme)
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFAF6F1);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color borderBrown = Color(0xFFD4C4B5);
  static const Color verifiedGreen = Color(0xFF8FBC8F);
  static const Color unverifiedColor = Color(0xFFE8E0D8);
  static const Color errorRed = Color(0xFFD32F2F);

  // Status states
  bool isQrScanned = false;
  bool isGpsVerified = false;
  bool isFaceVerified = false;
  bool isScanning = false;
  bool isVerifyingFace = false;
  bool isSubmitting = false;

  // Data from QR + GPS
  String? _sessionId;
  double? _latitude;
  double? _longitude;
  double? _accuracy;

  // Camera for face capture (mobile only)
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;

  // Result message
  String? _resultMessage;
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      _initCamera();
    }
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    super.dispose();
  }

  Future<void> _initCamera() async {
    final hasPermission = await PermissionUtils.requestCamera(context);
    if (!hasPermission) return;

    try {
      _cameras = await availableCameras();
      if (_cameras != null && _cameras!.isNotEmpty) {
        // Prefer front camera for face capture
        final frontCamera = _cameras!.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => _cameras!.first,
        );
        _cameraController = CameraController(
          frontCamera,
          ResolutionPreset.medium,
        );
        await _cameraController!.initialize();
        if (mounted) setState(() {});
      }
    } catch (e) {
      debugPrint('Camera init error: $e');
    }
  }

  /// Opens QR scanner and extracts session_id
  void _startQrScan() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _QrScannerPage(
          onScanned: (String scannedData) {
            Navigator.pop(context);
            _processQrData(scannedData);
          },
        ),
      ),
    );
  }

  void _processQrData(String qrData) async {
    setState(() => isScanning = true);

    try {
      // QR payload may be JSON with session_id, or just the session_id UUID
      String sessionId = qrData;
      try {
        final decoded = Uri.decodeFull(qrData);
        // Try parsing as JSON
        if (decoded.startsWith('{')) {
          final map = Map<String, dynamic>.from((decoded as dynamic) as Map);
          sessionId = map['session_id'] ?? qrData;
        }
      } catch (_) {
        // Not JSON — use as-is (likely a UUID)
      }

      _sessionId = sessionId;

      // ── New: Fetch Session Info & Verify Class Group ──
      try {
        final sessionInfo = await ApiService.getSessionInfo(sessionId);
        final sessionClassId = sessionInfo['class_id'] as int?;
        final sessionClassName = sessionInfo['class_name'] as String?;

        if (widget.profile?.classGroupId != null && sessionClassId != null) {
          if (widget.profile!.classGroupId != sessionClassId) {
            final errorMsg = 'Class Mismatch: This session is for $sessionClassName, but you are in ${widget.profile!.className}.';
            if (mounted) {
              setState(() {
                isScanning = false;
                _resultMessage = errorMsg;
                _isSuccess = false;
              });
              _showError(errorMsg);
            }
            return;
          }
        }
      } catch (e) {
        debugPrint('Session info fetch error: $e');
        // If we can't verify on frontend, we'll let the backend handle it during submission
      }

      // Get GPS location
      await _getGpsLocation();

      if (mounted) {
        setState(() {
          isScanning = false;
          isQrScanned = true;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('QR Code verified for your class! ✅'),
            backgroundColor: verifiedGreen,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => isScanning = false);
        _showError('Failed to process QR code: $e');
      }
    }
  }

  Future<void> _getGpsLocation() async {
    try {
      // 1. Check Location Permission
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _showError('Location access is required to mark attendance.');
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _showError(
          'Location access is permanently denied. Please enable it in Settings.',
        );
        return;
      }

      // 2. Check Service Status
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showError('Location services are disabled. Please enable GPS.');
        return;
      }

      // Get position with a 30-second timeout (allowing more time for indoor lock)
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
        timeLimit: const Duration(seconds: 30),
      );

      // 3. Accuracy check (Relaxing to 200m to allow indoor usage)
      if (position.accuracy > 200) {
        _showError(
          'Very low accuracy (${position.accuracy.toStringAsFixed(1)}m). Please move near a window or door.',
        );
        return;
      }

      _latitude = position.latitude;
      _longitude = position.longitude;
      _accuracy = position.accuracy;

      if (mounted) {
        setState(() => isGpsVerified = true);
      }
    } catch (e) {
      if (mounted) {
        if (e is TimeoutException ||
            e.toString().contains('TimeoutException')) {
          _showError('Location request timed out. Please try again.');
        } else {
          _showError('GPS Error: $e');
        }
      }
    }
  }

  /// Capture face image and submit attendance.
  void _startFaceVerification() async {
    if (!isQrScanned) {
      _showError('Please scan QR code first');
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => CameraVerifyDialog(
        onCapture: (XFile file) async {
          final bytes = await file.readAsBytes();
          _submitFinalAttendance(bytes, file.name);
        },
      ),
    );
  }

  Future<void> _submitFinalAttendance(
    Uint8List imageBytes,
    String fileName,
  ) async {
    setState(() => isSubmitting = true);

    try {
      final result = await ApiService.submitAttendance(
        faceImageBytes: imageBytes,
        fileName: fileName,
        sessionId: _sessionId!,
        latitude: _latitude ?? 0.0,
        longitude: _longitude ?? 0.0,
        locationAccuracy: _accuracy ?? 0.0,
      );

      if (mounted) {
        setState(() {
          isFaceVerified = true;
          isSubmitting = false;
          _isSuccess = true;
          _resultMessage = result.message;
        });
        // Success state is updated in UI directly, no popups or snackbars
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          isSubmitting = false;
          _isSuccess = false;
          _resultMessage = e.message;
        });
        _showError(e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          isSubmitting = false;
          _isSuccess = false;
          _resultMessage = 'An unexpected error occurred.';
        });
        _showError('Verification failed: $e');
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: errorRed,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: darkBrown),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Mark Attendance v2.1',
          style: TextStyle(
            color: darkBrown,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 20),

            // QR Scanner Section
            _buildQrScannerSection(),

            const SizedBox(height: 16),

            // Scan QR Code Label
            Text(
              'Scan QR Code',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: mutedBrown,
                letterSpacing: 0.3,
              ),
            ),

            const SizedBox(height: 40),

            // GPS Status Section
            _buildGpsStatusSection(),

            const SizedBox(height: 24),

            // Face Authentication Status Section
            _buildStatusSection(
              label: 'Face Status:',
              isVerified: isFaceVerified,
              isLoading: isVerifyingFace || isSubmitting,
              onVerifyTap: _startFaceVerification,
            ),

            const SizedBox(height: 24),

            // Result message
            if (_resultMessage != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _isSuccess
                      ? verifiedGreen.withValues(alpha: 0.15)
                      : errorRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _isSuccess
                        ? verifiedGreen.withValues(alpha: 0.4)
                        : errorRed.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _isSuccess
                          ? Icons.check_circle_rounded
                          : Icons.error_outline_rounded,
                      color: _isSuccess ? verifiedGreen : errorRed,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _resultMessage!,
                        style: TextStyle(
                          color: _isSuccess ? darkBrown : errorRed,
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

            const SizedBox(height: 40),

            // Submit Button (shown when all verified)
            if (isQrScanned && isGpsVerified && isFaceVerified)
              _buildSubmitButton(),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildQrScannerSection() {
    return GestureDetector(
      onTap: isScanning ? null : _startQrScan,
      child: Container(
        width: double.infinity,
        height: 280,
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: borderBrown,
            width: 2,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 15,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Inner dashed border effect
            Container(
              width: double.infinity,
              height: double.infinity,
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: primaryBrown.withValues(alpha: 0.4),
                  width: 2,
                ),
              ),
            ),

            // Scanner content
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isScanning)
                  SizedBox(
                    width: 60,
                    height: 60,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      valueColor: AlwaysStoppedAnimation<Color>(primaryBrown),
                    ),
                  )
                else if (isQrScanned)
                  Icon(
                    Icons.check_circle_rounded,
                    size: 70,
                    color: verifiedGreen,
                  )
                else
                  Icon(
                    Icons.qr_code_scanner_rounded,
                    size: 70,
                    color: mutedBrown.withValues(alpha: 0.6),
                  ),

                const SizedBox(height: 16),

                Text(
                  isScanning
                      ? 'Scanning...'
                      : isQrScanned
                      ? 'QR Scanned ✓'
                      : 'Tap to Scan',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: isQrScanned ? verifiedGreen : mutedBrown,
                  ),
                ),
              ],
            ),

            // Corner decorations
            Positioned(
              top: 24,
              left: 24,
              child: _buildCornerDecoration(true, true),
            ),
            Positioned(
              top: 24,
              right: 24,
              child: _buildCornerDecoration(true, false),
            ),
            Positioned(
              bottom: 24,
              left: 24,
              child: _buildCornerDecoration(false, true),
            ),
            Positioned(
              bottom: 24,
              right: 24,
              child: _buildCornerDecoration(false, false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCornerDecoration(bool isTop, bool isLeft) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        border: Border(
          top: isTop
              ? BorderSide(color: primaryBrown, width: 3)
              : BorderSide.none,
          bottom: !isTop
              ? BorderSide(color: primaryBrown, width: 3)
              : BorderSide.none,
          left: isLeft
              ? BorderSide(color: primaryBrown, width: 3)
              : BorderSide.none,
          right: !isLeft
              ? BorderSide(color: primaryBrown, width: 3)
              : BorderSide.none,
        ),
      ),
    );
  }

  Widget _buildGpsStatusSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Location Access Status',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: darkBrown,
          ),
        ),
        const SizedBox(height: 12),
        if (isGpsVerified && _latitude != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: verifiedGreen.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: verifiedGreen.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      color: verifiedGreen,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Location Access Granted',
                      style: TextStyle(
                        color: verifiedGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildGpsDetailRow(
                  Icons.pin_drop,
                  'Lat: ${_latitude?.toStringAsFixed(6)}',
                ),
                const SizedBox(height: 6),
                _buildGpsDetailRow(
                  Icons.pin_drop_outlined,
                  'Lng: ${_longitude?.toStringAsFixed(6)}',
                ),
                const SizedBox(height: 6),
                _buildGpsDetailRow(
                  Icons.radar,
                  'Accuracy: ${_accuracy?.toStringAsFixed(1)}m',
                ),
              ],
            ),
          )
        else
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: _getGpsLocation,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderBrown, width: 1.5),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.location_on, size: 18, color: mutedBrown),
                        const SizedBox(width: 6),
                        Text(
                          'Detect Current Location',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: mutedBrown,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildGpsDetailRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 16, color: darkBrown.withValues(alpha: 0.7)),
        const SizedBox(width: 8),
        Text(
          text,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: darkBrown,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }

  Widget _buildStatusSection({
    required String label,
    required bool isVerified,
    bool isLoading = false,
    VoidCallback? onVerifyTap,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: darkBrown,
          ),
        ),

        const SizedBox(height: 12),

        Row(
          children: [
            // Verified Button
            Expanded(
              child: GestureDetector(
                onTap: isLoading ? null : onVerifyTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: isVerified
                        ? verifiedGreen.withValues(alpha: 0.2)
                        : cardColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isVerified ? verifiedGreen : borderBrown,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isLoading)
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              primaryBrown,
                            ),
                          ),
                        )
                      else
                        Icon(
                          Icons.check,
                          size: 18,
                          color: isVerified ? verifiedGreen : mutedBrown,
                        ),
                      const SizedBox(width: 6),
                      Text(
                        isLoading
                            ? 'Verifying...'
                            : isVerified
                            ? 'Verified'
                            : 'Tap to Verify',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: isVerified ? verifiedGreen : mutedBrown,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(width: 12),

            // Not Verified Button
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: !isVerified ? unverifiedColor : cardColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: !isVerified
                        ? mutedBrown.withValues(alpha: 0.5)
                        : borderBrown,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.close,
                      size: 18,
                      color: !isVerified
                          ? mutedBrown
                          : mutedBrown.withValues(alpha: 0.4),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Not Verified',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: !isVerified
                            ? mutedBrown
                            : mutedBrown.withValues(alpha: 0.4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Attendance marked successfully!'),
              backgroundColor: verifiedGreen,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          );
          Navigator.pop(context);
        },
        style: ElevatedButton.styleFrom(
          backgroundColor: verifiedGreen,
          foregroundColor: Colors.white,
          elevation: 4,
          shadowColor: verifiedGreen.withValues(alpha: 0.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: const Text(
          'SUBMIT ATTENDANCE',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }
}

// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
// QR Scanner Full-Screen Page
// ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

class _QrScannerPage extends StatefulWidget {
  final Function(String) onScanned;

  const _QrScannerPage({required this.onScanned});

  @override
  State<_QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<_QrScannerPage> {
  bool _hasScanned = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan QR Code'),
        backgroundColor: const Color(0xFF5D4037),
        foregroundColor: Colors.white,
      ),
      body: MobileScanner(
        onDetect: (capture) {
          if (_hasScanned) return;
          final barcodes = capture.barcodes;
          if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
            _hasScanned = true;
            widget.onScanned(barcodes.first.rawValue!);
          }
        },
      ),
    );
  }
}
