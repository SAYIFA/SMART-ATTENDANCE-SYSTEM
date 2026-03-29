import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:geolocator/geolocator.dart';
import '../services/api_service.dart';
import '../services/api_exception.dart';
import '../models/attendance_session_model.dart';

class GenerateQRScreen extends StatefulWidget {
  final String subject;
  final String classSection;
  final String day;
  final String period;
  final String teacherId;
  final int timetableId; // Backend timetable slot ID for API call

  const GenerateQRScreen({
    super.key,
    this.subject = 'Attendance Session',
    required this.classSection,
    this.day = '',
    this.period = '',
    this.teacherId = 'TCH001',
    required this.timetableId,
  });

  @override
  State<GenerateQRScreen> createState() => _GenerateQRScreenState();
}

class _GenerateQRScreenState extends State<GenerateQRScreen>
    with TickerProviderStateMixin {
  // Theme Colors
  static const Color backgroundColor = Color(0xFFF5E6D3);
  static const Color cardColor = Color(0xFFFFFFFF);
  static const Color primaryBrown = Color(0xFFA67B5B);
  static const Color darkBrown = Color(0xFF5D4037);
  static const Color mutedBrown = Color(0xFF8D7B6C);
  static const Color softNude = Color(0xFFE8D5C4);
  static const Color borderBrown = Color(0xFFD4C4B5);
  static const Color errorRed = Color(0xFFD32F2F);

  // Timer variables
  static const int qrValidityMinutes = 5;
  late int _remainingSeconds;
  Timer? _countdownTimer;
  bool _isExpired = false;
  String _qrData = '';
  late DateTime _generatedAt;

  // API state
  bool _isLoading = false;
  String? _errorMessage;
  AttendanceSessionModel? _session;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = qrValidityMinutes * 60;
    _generatedAt = DateTime.now();

    // Pulse animation for timer
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _pulseController.repeat(reverse: true);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  /// ── Call backend to create session + generate QR ──
  Future<void> _createSessionAndGenerateQR() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // 1. Check if location services are enabled
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage =
                'GPS is disabled! Please enable "Location" in your phone settings and try again.';
          });
        }
        return;
      }

      // 2. Handle Location Permissions
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            setState(() {
              _isLoading = false;
              _errorMessage =
                  'Location permission is required to start an attendance session.';
            });
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage =
                'Location permissions are permanently denied. Please enable them in your app settings to proceed.';
          });
        }
        return;
      }

      // 3. Get Position (High Accuracy)
      // Increasing timeout to 30s as first lock can be slow indoors
      Position position;
      try {
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.best,
          timeLimit: const Duration(seconds: 30),
        ).timeout(const Duration(seconds: 30));
      } catch (e) {
        // Fallback to last known position if current request timed out
        final lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null) {
          position = lastKnown;
        } else {
          throw Exception(
            'Timeout fetching location. Please move near a window.',
          );
        }
      }

      double lat = position.latitude;
      double lng = position.longitude;
      double accuracy = position.accuracy;

      // 4. Call API (passing location and accuracy)
      final session = await ApiService.generateQrSession(
        timetableId: widget.timetableId,
        latitude: lat,
        longitude: lng,
        locationAccuracy: accuracy,
      );

      if (!mounted) return;

      setState(() {
        _session = session;
        _qrData = session.sessionId; // QR shows the session_id UUID

        // Calculate remaining seconds if resuming
        final createdAt = DateTime.tryParse(session.createdAt);
        if (createdAt != null) {
          _generatedAt = createdAt.toLocal();
          final diff = DateTime.now().difference(_generatedAt).inSeconds;
          _remainingSeconds = (qrValidityMinutes * 60) - diff;
          if (_remainingSeconds < 0) _remainingSeconds = 0;
        } else {
          _generatedAt = DateTime.now();
          _remainingSeconds = qrValidityMinutes * 60;
        }

        _isLoading = false;
        _isExpired = _remainingSeconds <= 0;
      });

      _startCountdown();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Failed to generate QR code. Please try again.';
        });
      }
    }
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 0) {
        setState(() {
          _remainingSeconds--;
        });
      } else {
        setState(() {
          _isExpired = true;
        });
        timer.cancel();

        // Auto-close session on backend
        if (_session != null) {
          ApiService.closeSession(_session!.sessionId).ignore();
        }
      }
    });
  }

  void _handleRegenerateQR() {
    _countdownTimer?.cancel();
    _createSessionAndGenerateQR();
  }

  String _formatTime(int totalSeconds) {
    int minutes = totalSeconds ~/ 60;
    int seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        leading: IconButton(
          icon: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(10),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(
              Icons.arrow_back_ios_new,
              color: darkBrown,
              size: 18,
            ),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'QR Code',
          style: TextStyle(
            color: darkBrown,
            fontSize: 22,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: primaryBrown),
                  SizedBox(height: 16),
                  Text(
                    'Creating attendance session...',
                    style: TextStyle(color: mutedBrown, fontSize: 14),
                  ),
                ],
              ),
            )
          : _session == null && _errorMessage == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: softNude.withValues(alpha: 0.5),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.pin_drop_rounded,
                        size: 64,
                        color: primaryBrown,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Ready to start attendance?',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: darkBrown,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Location access is required so students can verify they are in the classroom.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        color: mutedBrown.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(height: 32),
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton.icon(
                        onPressed: _createSessionAndGenerateQR,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryBrown,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(
                          Icons.share_location_rounded,
                          size: 22,
                        ),
                        label: const Text(
                          'Start Session & Share Location',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error_outline, size: 64, color: errorRed),
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: errorRed,
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _handleRegenerateQR,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryBrown,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Try Again'),
                    ),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Column(
                children: [
                  _buildInfoCard(),
                  const SizedBox(height: 24),
                  _buildQRCard(),
                  const SizedBox(height: 16),
                  // ── Location Tracking Indicator ──
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 16,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF8FBC8F).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF8FBC8F).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.my_location_rounded,
                          color: Color(0xFF8FBC8F),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Teacher Location Sharing Active',
                          style: TextStyle(
                            color: Color(0xFF5D4037),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildTimerDisplay(),
                  const SizedBox(height: 24),
                  if (_isExpired) _buildRegenerateButton(),
                  const SizedBox(height: 32),
                  _buildSecurityNote(),
                ],
              ),
            ),
    );
  }

  Widget _buildInfoCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: softNude.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: primaryBrown.withValues(alpha: 0.12),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: primaryBrown.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.class_rounded,
              color: primaryBrown,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.subject} - ${widget.classSection}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: darkBrown,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.day} · ${widget.period}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: mutedBrown.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQRCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          // QR Code
          Stack(
            alignment: Alignment.center,
            children: [
              // QR Code
              AnimatedOpacity(
                duration: const Duration(milliseconds: 300),
                opacity: _isExpired ? 0.15 : 1.0,
                child: ColorFiltered(
                  colorFilter: _isExpired
                      ? const ColorFilter.mode(
                          Colors.grey,
                          BlendMode.saturation,
                        )
                      : const ColorFilter.mode(
                          Colors.transparent,
                          BlendMode.dst,
                        ),
                  child: QrImageView(
                    data: _qrData,
                    version: QrVersions.auto,
                    size: 220,
                    backgroundColor: Colors.white,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: darkBrown,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: darkBrown,
                    ),
                  ),
                ),
              ),

              // Expired Overlay
              if (_isExpired)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_off_rounded,
                        color: Colors.red.shade400,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'QR Code Expired',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.red.shade400,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),

          const SizedBox(height: 16),

          // Date and Time
          Text(
            'Generated at ${_formatDateTime(_generatedAt)}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: mutedBrown.withValues(alpha: 0.7),
            ),
          ),

          if (_session != null) ...[
            const SizedBox(height: 8),
            Text(
              'Session: ${_session!.sessionId.substring(0, 8)}...',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: mutedBrown.withValues(alpha: 0.5),
                fontFamily: 'monospace',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimerDisplay() {
    final isLowTime = _remainingSeconds <= 60 && !_isExpired;

    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: isLowTime ? _pulseAnimation.value : 1.0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
            decoration: BoxDecoration(
              color: _isExpired
                  ? Colors.red.shade50
                  : isLowTime
                  ? Colors.orange.shade50
                  : softNude.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _isExpired
                    ? Colors.red.shade200
                    : isLowTime
                    ? Colors.orange.shade200
                    : primaryBrown.withValues(alpha: 0.15),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _isExpired ? Icons.timer_off_rounded : Icons.timer_rounded,
                  color: _isExpired
                      ? Colors.red.shade400
                      : isLowTime
                      ? Colors.orange.shade600
                      : primaryBrown,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isExpired ? 'Expired' : 'Valid for',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: _isExpired
                            ? Colors.red.shade400
                            : mutedBrown.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _isExpired ? '00:00' : _formatTime(_remainingSeconds),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: _isExpired
                            ? Colors.red.shade400
                            : isLowTime
                            ? Colors.orange.shade600
                            : darkBrown,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Text(
                  'minutes',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: _isExpired
                        ? Colors.red.shade300
                        : mutedBrown.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRegenerateButton() {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: _handleRegenerateQR,
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryBrown,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: const Icon(Icons.refresh_rounded, size: 22),
        label: const Text(
          'Generate New QR',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
      ),
    );
  }

  Widget _buildSecurityNote() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: borderBrown.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            Icons.security_rounded,
            color: mutedBrown.withValues(alpha: 0.7),
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'QR code is time-limited to prevent proxy attendance.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: mutedBrown.withValues(alpha: 0.8),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    final hour = dateTime.hour > 12
        ? dateTime.hour - 12
        : (dateTime.hour == 0 ? 12 : dateTime.hour);
    final period = dateTime.hour >= 12 ? 'PM' : 'AM';
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '$hour:$minute $period';
  }
}
