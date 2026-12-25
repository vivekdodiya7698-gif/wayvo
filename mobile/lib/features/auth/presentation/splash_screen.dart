import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/brand_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/wayvo_logo.dart';
import 'auth_provider.dart';

/// Full-screen black animated WAYVO splash screen.
///
/// Plays a lightweight native Flutter entrance (fade-in, gentle scale-up,
/// soft blue radial glow, and subtle diagonal light/shimmer sweep) while
/// validating any saved authentication session against the Node.js backend
/// in parallel so returning users go straight to Home with zero flickering.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _animationDuration = Duration(milliseconds: 1650);

  late final AnimationController _controller;
  late final Animation<double> _fadeIn;
  late final Animation<double> _scaleUp;
  late final Animation<double> _glowOpacity;
  late final Animation<double> _shimmerProgress;
  late final Animation<double> _taglineFade;

  bool _animationDone = false;
  bool _navigated = false;
  bool _retrying = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: _animationDuration,
    );

    _fadeIn = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.50, curve: Curves.easeOutCubic),
    );

    _scaleUp = Tween<double>(begin: 0.84, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.72, curve: Curves.easeOutCubic),
      ),
    );

    _glowOpacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.72)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 55,
      ),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.12, 1.0),
      ),
    );

    _shimmerProgress = Tween<double>(begin: -1.2, end: 1.4).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.32, 0.88, curve: Curves.easeInOutCubic),
      ),
    );

    _taglineFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.45, 0.90, curve: Curves.easeOut),
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _animationDone = true);
        _tryNavigate();
      }
    });

    _controller.forward();

    // Validate persisted session in parallel with the splash animation.
    Future.microtask(() {
      if (mounted) {
        unawaited(ref.read(authProvider.notifier).restoreSession());
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _tryNavigate() {
    if (!_animationDone || _navigated || !mounted) return;
    final auth = ref.read(authProvider);

    if (auth.status == AuthStatus.checking ||
        auth.status == AuthStatus.networkError) {
      return;
    }

    _navigated = true;
    if (auth.status == AuthStatus.authenticated ||
        auth.status == AuthStatus.guest) {
      context.go('/home');
    } else {
      context.go('/welcome');
    }
  }

  Future<void> _retrySessionCheck() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    await ref.read(authProvider.notifier).restoreSession(force: true);
    if (!mounted) return;
    setState(() => _retrying = false);
    _tryNavigate();
  }

  Future<void> _goToLoginInstead() async {
    await ref.read(authProvider.notifier).logout();
    if (!mounted) return;
    _navigated = true;
    context.go('/auth?mode=login');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev?.status != next.status && next.status != AuthStatus.checking) {
        _tryNavigate();
      }
    });

    final auth = ref.watch(authProvider);
    final showNetworkError =
        _animationDone && auth.status == AuthStatus.networkError;
    final showCheckingIndicator =
        _animationDone && auth.status == AuthStatus.checking;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SizedBox.expand(
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Soft animated blue ambient glow behind the official WAYVO logo.
              AnimatedBuilder(
                animation: _glowOpacity,
                builder: (context, _) {
                  final intensity = _glowOpacity.value;
                  return IgnorePointer(
                    child: Container(
                      width: 340,
                      height: 340,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFF1E88FF)
                                .withValues(alpha: 0.34 * intensity),
                            const Color(0xFF0A47A3)
                                .withValues(alpha: 0.14 * intensity),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                  );
                },
              ),

              // Center animated logo + tagline.
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Spacer(flex: 3),
                      AnimatedBuilder(
                        animation: _controller,
                        builder: (context, child) {
                          return Opacity(
                            opacity: _fadeIn.value,
                            child: Transform.scale(
                              scale: _scaleUp.value,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  child!,
                                  // Subtle light/shimmer sweep layered cleanly over logo area
                                  // without distorting or recoloring the official logo.
                                  if (_shimmerProgress.value > -1.15 &&
                                      _shimmerProgress.value < 1.35)
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: ClipRect(
                                          child: FractionalTranslation(
                                            translation: Offset(
                                              _shimmerProgress.value,
                                              0,
                                            ),
                                            child: Transform.rotate(
                                              angle: -0.35,
                                              child: Container(
                                                width: 68,
                                                decoration: BoxDecoration(
                                                  gradient: LinearGradient(
                                                    colors: [
                                                      Colors.white
                                                          .withValues(alpha: 0),
                                                      const Color(0xFFB8DCFF)
                                                          .withValues(
                                                        alpha: 0.26,
                                                      ),
                                                      Colors.white
                                                          .withValues(alpha: 0),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: WayvoLogo(
                            height: 112,
                            darkSurface: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      FadeTransition(
                        opacity: _taglineFade,
                        child: const Text(
                          BrandConstants.tagline,
                          style: TextStyle(
                            color: Color(0xFFA7C7F5),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 2.6,
                          ),
                        ),
                      ),
                      const Spacer(flex: 2),
                      if (showCheckingIndicator)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 24),
                          child: Column(
                            children: [
                              SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Color(0xFF4A9DFF),
                                  ),
                                ),
                              ),
                              SizedBox(height: 10),
                              Text(
                                'Verifying session...',
                                style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (showNetworkError)
                        _OfflineRetryPanel(
                          message: auth.errorMessage ??
                              'Unable to connect to WAYVO servers. Please check your internet connection.',
                          retrying: _retrying,
                          onRetry: _retrySessionCheck,
                          onLoginInstead: _goToLoginInstead,
                        )
                      else
                        const SizedBox(height: 64),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OfflineRetryPanel extends StatelessWidget {
  const _OfflineRetryPanel({
    required this.message,
    required this.retrying,
    required this.onRetry,
    required this.onLoginInstead,
  });

  final String message;
  final bool retrying;
  final VoidCallback onRetry;
  final VoidCallback onLoginInstead;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1726),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF28436A),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            color: Color(0xFF60A5FA),
            size: 28,
          ),
          const SizedBox(height: 10),
          const Text(
            'Connection unavailable',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: retrying ? null : onRetry,
              icon: retrying
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 18),
              label: Text(retrying ? 'Retrying...' : 'Retry'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: retrying ? null : onLoginInstead,
            child: const Text(
              'Sign in with another account',
              style: TextStyle(
                color: Color(0xFF93C5FD),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
