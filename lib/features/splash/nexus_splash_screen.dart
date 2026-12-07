import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/nexus_brand_mark.dart';

/// Animated launch splash screen showcasing the Option B ("Nexus Titanium") logo
/// before smoothly fading into the Public Home screen.
class NexusSplashScreen extends StatefulWidget {
  const NexusSplashScreen({super.key});

  @override
  State<NexusSplashScreen> createState() => _NexusSplashScreenState();
}

class _NexusSplashScreenState extends State<NexusSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _startTimer;
  bool _navigated = false;

  late final CurvedAnimation _badgeScale = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.0, 0.36, curve: Curves.easeOutBack),
  );
  late final CurvedAnimation _badgeOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.0, 0.24, curve: Curves.easeOut),
  );
  late final CurvedAnimation _linkProgress = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.18, 0.56, curve: Curves.easeOutCubic),
  );
  late final CurvedAnimation _ringProgress = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.24, 0.62, curve: Curves.easeInOutCubic),
  );
  late final CurvedAnimation _pulseProgress = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.46, 0.72, curve: Curves.easeOutBack),
  );
  late final CurvedAnimation _sonarPhase = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.50, 0.88, curve: Curves.easeOutCubic),
  );
  late final CurvedAnimation _shimmerProgress = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.48, 0.82, curve: Curves.easeInOut),
  );
  late final CurvedAnimation _wordmarkOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.54, 0.82, curve: Curves.easeOut),
  );
  late final CurvedAnimation _wordmarkSlideCurve = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.54, 0.84, curve: Curves.easeOutCubic),
  );
  late final Animation<Offset> _wordmarkSlide = Tween<Offset>(
    begin: const Offset(0, 0.24),
    end: Offset.zero,
  ).animate(_wordmarkSlideCurve);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2150),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _navigateHome();
        }
      });

    // Wait until the Flutter surface paints live frames past Android's launch transition
    // before kicking off the choreographed logo animation.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _navigated) return;
        _startTimer = Timer(const Duration(milliseconds: 160), () {
          if (mounted && !_navigated) {
            _controller.forward();
          }
        });
      });
    });
  }

  @override
  void dispose() {
    _startTimer?.cancel();
    _badgeScale.dispose();
    _badgeOpacity.dispose();
    _linkProgress.dispose();
    _ringProgress.dispose();
    _pulseProgress.dispose();
    _sonarPhase.dispose();
    _shimmerProgress.dispose();
    _wordmarkOpacity.dispose();
    _wordmarkSlideCurve.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _navigateHome() {
    if (_navigated || !mounted) return;
    _startTimer?.cancel();
    _navigated = true;
    final session = NexusScope.read(context).session;
    context.go(
      session.isAuthenticated
          ? session.nexusRole.defaultRoute
          : '/public/home',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NexusColors.canvas,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _navigateHome,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final shimmerVal =
                      (_controller.value >= 0.48 && _controller.value <= 0.82)
                          ? _shimmerProgress.value
                          : -1.0;

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Opacity(
                        opacity: _badgeOpacity.value.clamp(0.0, 1.0),
                        child: Transform.scale(
                          scale: 0.72 + 0.28 * _badgeScale.value,
                          child: NexusBrandMark(
                            size: 112,
                            linkProgress: _linkProgress.value,
                            ringProgress: _ringProgress.value,
                            pulseProgress: _pulseProgress.value,
                            sonarPhase: _sonarPhase.value,
                            shimmerProgress: shimmerVal,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      FadeTransition(
                        opacity: _wordmarkOpacity,
                        child: SlideTransition(
                          position: _wordmarkSlide,
                          child: Column(
                            children: [
                              Text(
                                'Nexus',
                                style: NexusTextStyles.largeTitle()
                                    .copyWith(fontSize: 34),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'BROADBAND · LANDLINE · DIAL-UP',
                                textAlign: TextAlign.center,
                                style: NexusTextStyles.eyebrow(
                                  color: NexusColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
