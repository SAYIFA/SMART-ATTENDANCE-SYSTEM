import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import 'student_registration_screen.dart';

/// Role Selection Screen
/// The entry point where users select their role (Student or Teacher)
class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen>
    with TickerProviderStateMixin {
  late AnimationController _logoController;
  late AnimationController _cardsController;
  late Animation<double> _logoAnimation;
  late Animation<double> _cardsAnimation;

  @override
  void initState() {
    super.initState();
    _setupAnimations();
  }

  void _setupAnimations() {
    // Logo pulse animation
    _logoController = AnimationController(
      duration: const Duration(seconds: 3),
      vsync: this,
    )..repeat(reverse: true);

    _logoAnimation = Tween<double>(begin: 0.9, end: 1.1).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeInOut),
    );

    // Cards entrance animation
    _cardsController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _cardsAnimation = CurvedAnimation(
      parent: _cardsController,
      curve: Curves.easeOutCubic,
    );

    // Start cards animation after a delay
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) _cardsController.forward();
    });
  }

  @override
  void dispose() {
    _logoController.dispose();
    _cardsController.dispose();
    super.dispose();
  }

  void _navigateToRole(String role) {
    HapticFeedback.lightImpact();

    if (role == 'student') {
      Navigator.push(
        context,
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) =>
              const StudentRegistrationScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return SlideTransition(
              position:
                  Tween<Offset>(
                    begin: const Offset(1.0, 0.0),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ),
              child: child,
            );
          },
          transitionDuration: const Duration(milliseconds: 400),
        ),
      );
    } else {
      // Show coming soon for other roles
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${role.toUpperCase()} login coming soon!'),
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.all(16),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppTheme.backgroundGradient),
        child: Stack(
          children: [
            // Background pattern
            _buildBackgroundPattern(),

            // Main content
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    const SizedBox(height: 60),

                    // Header with logo and title
                    _buildHeader(),

                    const SizedBox(height: 48),

                    // Role selection cards
                    Expanded(child: _buildRoleCards()),

                    // Footer
                    _buildFooter(),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackgroundPattern() {
    return Positioned.fill(
      child: CustomPaint(painter: BackgroundPatternPainter()),
    );
  }

  Widget _buildHeader() {
    return Column(
      children: [
        // Animated logo
        AnimatedBuilder(
          animation: _logoAnimation,
          builder: (context, child) {
            return Transform.scale(
              scale: _logoAnimation.value,
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primary500.withValues(alpha: 0.3),
                      blurRadius: 30 * _logoAnimation.value,
                      spreadRadius: 0,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 44,
                  color: Colors.white,
                ),
              ),
            );
          },
        ),

        const SizedBox(height: 24),

        // App title with gradient
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => const LinearGradient(
            colors: [AppTheme.primary700, AppTheme.teal600],
          ).createShader(bounds),
          child: Text(
            'Smart Attendance System',
            style: AppTheme.displaySmall.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
        ),

        const SizedBox(height: 8),

        // Subtitle
        Text(
          'Select your role to continue',
          style: AppTheme.bodyLarge.copyWith(color: AppTheme.neutral500),
        ),
      ],
    );
  }

  Widget _buildRoleCards() {
    return AnimatedBuilder(
      animation: _cardsAnimation,
      builder: (context, child) {
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildRoleCard(
              role: 'student',
              title: 'Student',
              description: 'Access attendance, view records & manage profile',
              icon: Icons.school_rounded,
              color: AppTheme.primary600,
              delay: 0,
            ),
            const SizedBox(height: 16),
            _buildRoleCard(
              role: 'teacher',
              title: 'Teacher',
              description: 'Manage classes, take attendance & view reports',
              icon: Icons.person_outline_rounded,
              color: AppTheme.teal600,
              delay: 1,
            ),
          ],
        );
      },
    );
  }

  Widget _buildRoleCard({
    required String role,
    required String title,
    required String description,
    required IconData icon,
    required Color color,
    required int delay,
  }) {
    final animationValue = _cardsAnimation.value;
    final delayedValue = (animationValue - (delay * 0.15)).clamp(0.0, 1.0);

    return Transform.translate(
      offset: Offset(0, 30 * (1 - delayedValue)),
      child: Opacity(
        opacity: delayedValue,
        child: _RoleCardWidget(
          role: role,
          title: title,
          description: description,
          icon: icon,
          color: color,
          onTap: () => _navigateToRole(role),
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Text(
      '© 2026 Smart Attendance System. All rights reserved.',
      style: AppTheme.bodySmall.copyWith(color: AppTheme.neutral400),
      textAlign: TextAlign.center,
    );
  }
}

/// Role Card Widget with hover/press animations
class _RoleCardWidget extends StatefulWidget {
  final String role;
  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _RoleCardWidget({
    required this.role,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  State<_RoleCardWidget> createState() => _RoleCardWidgetState();
}

class _RoleCardWidgetState extends State<_RoleCardWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _hoverController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _elevationAnimation;
  bool _isPressed = false;

  @override
  void initState() {
    super.initState();
    _hoverController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 1.02,
    ).animate(CurvedAnimation(parent: _hoverController, curve: Curves.easeOut));

    _elevationAnimation = Tween<double>(
      begin: 0,
      end: 12,
    ).animate(CurvedAnimation(parent: _hoverController, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _hoverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _hoverController.forward(),
      onExit: (_) => _hoverController.reverse(),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _isPressed = true),
        onTapUp: (_) => setState(() => _isPressed = false),
        onTapCancel: () => setState(() => _isPressed = false),
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: _hoverController,
          builder: (context, child) {
            return Transform.scale(
              scale: _isPressed ? 0.98 : _scaleAnimation.value,
              child: Transform.translate(
                offset: Offset(
                  0,
                  _isPressed ? 2 : -_elevationAnimation.value / 3,
                ),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: _hoverController.value > 0.5
                          ? AppTheme.primary200
                          : Colors.white.withValues(alpha: 0.8),
                      width: 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: 0.05 + (_elevationAnimation.value * 0.01),
                        ),
                        blurRadius: 8 + _elevationAnimation.value,
                        offset: Offset(0, 4 + _elevationAnimation.value / 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // Icon container
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: _hoverController.value > 0.5
                              ? widget.color
                              : widget.color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: _hoverController.value > 0.5
                              ? [
                                  BoxShadow(
                                    color: widget.color.withValues(alpha: 0.3),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ]
                              : null,
                        ),
                        child: Icon(
                          widget.icon,
                          size: 32,
                          color: _hoverController.value > 0.5
                              ? Colors.white
                              : widget.color,
                        ),
                      ),

                      const SizedBox(width: 16),

                      // Text content
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: AppTheme.titleLarge.copyWith(
                                color: AppTheme.neutral800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.description,
                              style: AppTheme.bodySmall.copyWith(
                                color: AppTheme.neutral500,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),

                      // Arrow icon
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        transform: Matrix4.translationValues(
                          _hoverController.value * 4,
                          0,
                          0,
                        ),
                        child: Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 20,
                          color: _hoverController.value > 0.5
                              ? AppTheme.primary600
                              : AppTheme.neutral400,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Background pattern painter
class BackgroundPatternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppTheme.primary500.withValues(alpha: 0.03)
      ..style = PaintingStyle.fill;

    // Draw subtle pattern
    const double spacing = 60;
    for (double x = 0; x < size.width; x += spacing) {
      for (double y = 0; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x + 30, y + 30), 2, paint);
      }
    }

    // Draw gradient circles
    final gradientPaint = Paint()
      ..shader =
          RadialGradient(
            colors: [
              AppTheme.primary500.withValues(alpha: 0.08),
              AppTheme.primary500.withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * 0.8, size.height * 0.2),
              radius: 200,
            ),
          );

    canvas.drawCircle(
      Offset(size.width * 0.8, size.height * 0.2),
      200,
      gradientPaint,
    );

    final gradientPaint2 = Paint()
      ..shader =
          RadialGradient(
            colors: [
              AppTheme.teal500.withValues(alpha: 0.08),
              AppTheme.teal500.withValues(alpha: 0),
            ],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * 0.2, size.height * 0.8),
              radius: 200,
            ),
          );

    canvas.drawCircle(
      Offset(size.width * 0.2, size.height * 0.8),
      200,
      gradientPaint2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
