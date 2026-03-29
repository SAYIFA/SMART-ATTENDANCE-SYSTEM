import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CameraVerifyDialog extends StatefulWidget {
  final Function(XFile) onCapture;
  final Function(List<XFile>)? onMultiCapture;
  final bool isRegistrationMode;

  const CameraVerifyDialog({
    super.key,
    required this.onCapture,
    this.onMultiCapture,
    this.isRegistrationMode = false,
  });

  @override
  State<CameraVerifyDialog> createState() => _CameraVerifyDialogState();
}

class _CameraVerifyDialogState extends State<CameraVerifyDialog>
    with SingleTickerProviderStateMixin {
  CameraController? _controller;
  bool _isInitialized = false;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  Timer? _autoCaptureTimer;
  int _countdown = 2;

  // Multi-capture state
  int _capturedCount = 0;
  final int _targetCount = 20;
  final List<XFile> _capturedImages = [];
  bool _isCapturingBatch = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
    _pulseController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.1).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      _controller = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
      );

      await _controller!.initialize();
      if (mounted) {
        setState(() => _isInitialized = true);
        _startAutoCaptureCountdown();
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
    }
  }

  void _startAutoCaptureCountdown() {
    _autoCaptureTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_countdown > 1) {
          _countdown--;
        } else {
          timer.cancel();
          if (widget.isRegistrationMode) {
            _startMultiCapture();
          } else {
            _capture();
          }
        }
      });
    });
  }

  Future<void> _capture() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      final image = await _controller!.takePicture();
      if (mounted) {
        HapticFeedback.mediumImpact();
        widget.onCapture(image);
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
    }
  }

  Future<void> _startMultiCapture() async {
    setState(() => _isCapturingBatch = true);

    for (int i = 0; i < _targetCount; i++) {
      if (!mounted) return;
      try {
        final image = await _controller!.takePicture();
        _capturedImages.add(image);
        setState(() => _capturedCount = i + 1);

        // Tactile feedback for every frame
        HapticFeedback.lightImpact();

        // Small delay to allow user to shift angle slightly
        await Future.delayed(const Duration(milliseconds: 150));
      } catch (e) {
        debugPrint('Multi-capture error at frame $i: $e');
      }
    }

    if (mounted && _capturedImages.isNotEmpty) {
      widget.onMultiCapture?.call(_capturedImages);
      Navigator.pop(context);
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _autoCaptureTimer?.cancel();
    _controller?.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_isInitialized && _controller != null)
            Center(
              child: AspectRatio(
                aspectRatio: 1 / _controller!.value.aspectRatio,
                child: CameraPreview(_controller!),
              ),
            )
          else
            const Center(
              child: CircularProgressIndicator(color: Color(0xFFA67B5B)),
            ),

          // Face Guide Overlay
          IgnorePointer(
            child: CustomPaint(
              painter: FaceGuidePainter(animationValue: _pulseAnimation.value),
              child: Container(),
            ),
          ),

          // Header
          Positioned(
            top: 40,
            left: 0,
            right: 0,
            child: Column(
              children: [
                const Text(
                  'Face Verification',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                if (!widget.isRegistrationMode)
                  Text(
                    _countdown > 0
                        ? 'Hold steady... $_countdown'
                        : 'Verifying...',
                    style: const TextStyle(color: Colors.white70, fontSize: 16),
                  )
                else
                  Column(
                    children: [
                      Text(
                        _countdown > 0
                            ? 'Starting in $_countdown...'
                            : 'Capturing Samples: $_capturedCount/$_targetCount',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 16,
                        ),
                      ),
                      if (_isCapturingBatch)
                        Container(
                          margin: const EdgeInsets.only(top: 12),
                          width: 200,
                          height: 4,
                          child: LinearProgressIndicator(
                            value: _capturedCount / _targetCount,
                            backgroundColor: Colors.white24,
                            valueColor: const AlwaysStoppedAnimation(
                              Color(0xFFA67B5B),
                            ),
                          ),
                        ),
                      if (_isCapturingBatch)
                        const Padding(
                          padding: EdgeInsets.only(top: 8.0),
                          child: Text(
                            'Turn your head slightly',
                            style: TextStyle(
                              color: Color(0xFFA67B5B),
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),

          // Close Button
          Positioned(
            top: 40,
            right: 20,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 30),
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}

class FaceGuidePainter extends CustomPainter {
  final double animationValue;

  FaceGuidePainter({required this.animationValue});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black.withValues(alpha: 0.7)
      ..style = PaintingStyle.fill;

    final guidePaint = Paint()
      ..color = const Color(0xFFA67B5B).withValues(alpha: 0.8 * animationValue)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0;

    final centerX = size.width / 2;
    final centerY = size.height / 2;
    final radius = size.width * 0.35;

    // Create a path for the background with a hole
    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));

    final eyePath = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(centerX, centerY), radius: radius),
      );

    final finalPath = Path.combine(
      PathOperation.difference,
      backgroundPath,
      eyePath,
    );
    canvas.drawPath(finalPath, paint);

    // Draw the guide circle
    canvas.drawCircle(Offset(centerX, centerY), radius, guidePaint);

    // Optional: add a scanning horizontal line effect if desired
    // (Simpler pulsing for now as requested)
  }

  @override
  bool shouldRepaint(FaceGuidePainter oldDelegate) =>
      oldDelegate.animationValue != animationValue;
}
