import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_brand_mark.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Unified Sign In screen with a full-bleed Nexus wave hero, minimalist underline inputs,
/// Password Reset guidance sheet, and 3x2 Quick Demo role tiles.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  late final AnimationController _entranceController;
  late final Animation<double> _waveGlide;
  late final Animation<double> _heroTextOpacity;
  late final Animation<Offset> _heroTextSlide;
  late final Animation<double> _formOpacity;
  late final Animation<Offset> _formSlide;
  late final Animation<double> _demoOpacity;
  late final Animation<Offset> _demoSlide;

  bool _obscure = true;
  bool _loading = false;
  NexusRole? _loadingDemoRole;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );
    _waveGlide = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.92, curve: Curves.easeOutCubic),
    );
    _heroTextOpacity = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.12, 0.56, curve: Curves.easeOut),
    );
    _heroTextSlide = Tween<Offset>(
      begin: const Offset(0, 0.14),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.12, 0.62, curve: Curves.easeOutCubic),
      ),
    );
    _formOpacity = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.24, 0.72, curve: Curves.easeOut),
    );
    _formSlide = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.24, 0.78, curve: Curves.easeOutCubic),
      ),
    );
    _demoOpacity = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.42, 0.96, curve: Curves.easeOut),
    );
    _demoSlide = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceController,
        curve: const Interval(0.42, 1.0, curve: Curves.easeOutCubic),
      ),
    );

    _entranceController.forward();
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn({NexusRole? demoRole}) async {
    if (_loading) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      const msg = 'Enter your username and password.';
      setState(() => _errorMessage = msg);
      showNexusToast(context, msg, isError: true);
      return;
    }

    setState(() {
      _loading = true;
      _loadingDemoRole = demoRole;
      _errorMessage = null;
    });
    try {
      final session = await NexusScope.read(context).login(username, password);
      if (!mounted) return;
      final label = session.displayName ?? session.username ?? username;
      showNexusToast(context, 'Signed in as $label');
      context.go(session.nexusRole.defaultRoute);
    } on NexusApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      const msg = 'Unable to sign in. Please try again.';
      setState(() => _errorMessage = msg);
      showNexusToast(context, msg, isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingDemoRole = null;
        });
      }
    }
  }

  Future<void> _signInAsDemo(NexusRole role) async {
    if (_loading) return;
    _usernameController.text = role.demoUsername;
    _passwordController.text = 'Nexus-Demo-2026!';
    await _signIn(demoRole: role);
  }

  void _showForgotPasswordSheet() {
    FocusManager.instance.primaryFocus?.unfocus();
    showNexusBottomSheet<void>(
      context,
      title: 'Password Reset',
      subtitle: 'Recover access to your Nexus account',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ResetStepRow(
                  icon: CupertinoIcons.bag_fill,
                  iconColor: NexusColors.retailAccentText,
                  title: 'Temporary Subscriber Password',
                  description:
                      'If you have not changed your initial login password yet, visit any Nexus Retail outlet for a new temporary password.',
                ),
                const Divider(height: 22),
                _ResetStepRow(
                  icon: CupertinoIcons.shield_lefthalf_fill,
                  iconColor: NexusColors.adminAccent,
                  title: 'Custom Subscriber or Staff Password',
                  description:
                      'Once a subscriber sets a personal password — or for any staff account — contact Operations Admin to reset access.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'Got It',
            color: NexusColors.publicAccent,
            onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
          ),
        ],
      ),
    );
  }

  IconData _roleIcon(NexusRole role) => switch (role) {
        NexusRole.customer => CupertinoIcons.person_crop_circle_fill,
        NexusRole.retail => CupertinoIcons.bag_fill,
        NexusRole.technical => CupertinoIcons.wrench_fill,
        NexusRole.techLead => CupertinoIcons.checkmark_shield_fill,
        NexusRole.billing => CupertinoIcons.creditcard_fill,
        NexusRole.admin => CupertinoIcons.slider_horizontal_3,
        NexusRole.public => CupertinoIcons.person_fill,
      };

  InputDecoration _underlineDecoration({
    required String hint,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    const idleBorder = UnderlineInputBorder(
      borderSide: BorderSide(color: Color(0xFFE6E8F0), width: 1.0),
    );
    const activeBorder = UnderlineInputBorder(
      borderSide: BorderSide(color: NexusColors.publicAccent, width: 1.6),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: NexusTextStyles.body(color: const Color(0xFF9A9FA8)),
      filled: false,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(vertical: 14),
      prefixIcon: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Icon(
          prefixIcon,
          size: 19,
          color: const Color(0xFF3E63DD),
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 24),
      suffixIcon: suffixIcon,
      border: idleBorder,
      enabledBorder: idleBorder,
      focusedBorder: activeBorder,
      disabledBorder: idleBorder,
    );
  }

  @override
  Widget build(BuildContext context) {
    final demoRoles =
        NexusRole.values.where((r) => r != NexusRole.public).toList();
    final media = MediaQuery.of(context);
    final topInset = media.padding.top;
    final bottomInset = media.padding.bottom;
    final heroHeight = topInset + 244.0;

    return PopScope(
      canPop: !_loading,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: NexusColors.surface,
          body: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Full-bleed Nexus Wave Hero Header
                SizedBox(
                  height: heroHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      AnimatedBuilder(
                        animation: _waveGlide,
                        builder: (context, _) => CustomPaint(
                          painter: _NexusWaveHeroPainter(
                            progress: _waveGlide.value,
                          ),
                        ),
                      ),
                      Padding(
                        padding: EdgeInsets.fromLTRB(24, topInset + 18, 24, 34),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                NexusBrandMark(size: 30),
                                SizedBox(width: 10),
                                Text(
                                  'Nexus',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.35,
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            FadeTransition(
                              opacity: _heroTextOpacity,
                              child: SlideTransition(
                                position: _heroTextSlide,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Welcome Back',
                                      style: NexusTextStyles.largeTitle(
                                        color: Colors.white,
                                      ).copyWith(
                                        fontSize: 31,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.6,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      'Sign in to your Nexus account.',
                                      style: NexusTextStyles.body(
                                        color:
                                            Colors.white.withValues(alpha: 0.78),
                                      ).copyWith(fontSize: 13.5),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. Minimalist White Form Body
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    8,
                    24,
                    math.max(20.0, bottomInset + 16.0),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FadeTransition(
                        opacity: _formOpacity,
                        child: SlideTransition(
                          position: _formSlide,
                          child: AutofillGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TextField(
                                  controller: _usernameController,
                                  enabled: !_loading,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  autofillHints: const [
                                    AutofillHints.username,
                                  ],
                                  onChanged: (_) {
                                    if (_errorMessage != null) {
                                      setState(() => _errorMessage = null);
                                    }
                                  },
                                  style: NexusTextStyles.bodyMedium().copyWith(
                                    fontSize: 15,
                                  ),
                                  textInputAction: TextInputAction.next,
                                  decoration: _underlineDecoration(
                                    hint: 'Username',
                                    prefixIcon: CupertinoIcons.person_fill,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TextField(
                                  controller: _passwordController,
                                  enabled: !_loading,
                                  obscureText: _obscure,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  autofillHints: const [
                                    AutofillHints.password,
                                  ],
                                  onChanged: (_) {
                                    if (_errorMessage != null) {
                                      setState(() => _errorMessage = null);
                                    }
                                  },
                                  style: NexusTextStyles.bodyMedium().copyWith(
                                    fontSize: 15,
                                  ),
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _signIn(),
                                  decoration: _underlineDecoration(
                                    hint: 'Password',
                                    prefixIcon: CupertinoIcons.lock_fill,
                                    suffixIcon: IconButton(
                                      tooltip: _obscure
                                          ? 'Show password'
                                          : 'Hide password',
                                      icon: Icon(
                                        _obscure
                                            ? CupertinoIcons.eye
                                            : CupertinoIcons.eye_slash,
                                        size: 19,
                                        color: NexusColors.textSecondary,
                                      ),
                                      onPressed: () =>
                                          setState(() => _obscure = !_obscure),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: _loading
                                        ? null
                                        : _showForgotPasswordSheet,
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xFF1D4ED8),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 6,
                                      ),
                                      minimumSize: const Size(44, 34),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: Text(
                                      'Forgot password?',
                                      style: NexusTextStyles.caption(
                                        color: const Color(0xFF1D4ED8),
                                      ).copyWith(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                ),
                                if (_errorMessage != null) ...[
                                  const SizedBox(height: 8),
                                  BentoCard(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    radius: 14,
                                    backgroundColor: NexusColors.dangerBg,
                                    borderColor: NexusColors.dangerText
                                        .withValues(alpha: 0.28),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          CupertinoIcons
                                              .exclamationmark_circle_fill,
                                          size: 17,
                                          color: NexusColors.dangerText,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            _errorMessage!,
                                            style: NexusTextStyles.caption(
                                              color: NexusColors.dangerText,
                                            ).copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Dismiss error',
                                          padding: EdgeInsets.zero,
                                          constraints:
                                              const BoxConstraints.tightFor(
                                            width: 28,
                                            height: 28,
                                          ),
                                          icon: const Icon(
                                            CupertinoIcons.xmark,
                                            size: 14,
                                            color: NexusColors.dangerText,
                                          ),
                                          onPressed: () => setState(
                                            () => _errorMessage = null,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 14),
                                _GradientSignInButton(
                                  label: _loading && _loadingDemoRole == null
                                      ? 'Signing In...'
                                      : 'Sign In',
                                  isLoading:
                                      _loading && _loadingDemoRole == null,
                                  onPressed: _loading ? null : _signIn,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(height: 24),

                      // 3. Minimal 3x2 Quick Demo Role Icon Grid + Footer
                      FadeTransition(
                        opacity: _demoOpacity,
                        child: SlideTransition(
                          position: _demoSlide,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Expanded(
                                    child: Divider(
                                      color: Color(0xFFECEEF3),
                                      thickness: 1,
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Text(
                                      'or quick demo',
                                      style: NexusTextStyles.caption(
                                        color: NexusColors.textTertiary,
                                      ).copyWith(fontSize: 12),
                                    ),
                                  ),
                                  const Expanded(
                                    child: Divider(
                                      color: Color(0xFFECEEF3),
                                      thickness: 1,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              for (var row = 0;
                                  row < demoRoles.length;
                                  row += 3) ...[
                                if (row > 0) const SizedBox(height: 10),
                                Row(
                                  children: [
                                    for (var col = 0; col < 3; col++) ...[
                                      if (col > 0) const SizedBox(width: 10),
                                      if (row + col < demoRoles.length)
                                        Expanded(
                                          child: _QuickDemoSquareTile(
                                            role: demoRoles[row + col],
                                            icon: _roleIcon(
                                              demoRoles[row + col],
                                            ),
                                            isLoading: _loadingDemoRole ==
                                                demoRoles[row + col],
                                            enabled: !_loading,
                                            onTap: () => _signInAsDemo(
                                              demoRoles[row + col],
                                            ),
                                          ),
                                        )
                                      else
                                        const Expanded(
                                          child: SizedBox.shrink(),
                                        ),
                                    ],
                                  ],
                                ),
                              ],
                              const SizedBox(height: 20),
                              Text.rich(
                                TextSpan(
                                  style: NexusTextStyles.caption(
                                    color: NexusColors.textTertiary,
                                  ).copyWith(fontSize: 12, height: 1.4),
                                  children: const [
                                    TextSpan(text: 'New subscriber? '),
                                    TextSpan(
                                      text:
                                          'Accounts are issued at Nexus Retail outlets.',
                                      style: TextStyle(
                                        color: Color(0xFF1D4ED8),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Custom-painted Deep Titanium Navy hero with flowing Nexus Blue/Cyan/Indigo
/// ribbon waves and a soft organic curved bottom edge.
class _NexusWaveHeroPainter extends CustomPainter {
  const _NexusWaveHeroPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final shift = (1.0 - progress) * 26.0;

    // Outer organic curved clip matching the Duet-style bottom sweep
    final clipPath = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h - 22)
      ..cubicTo(
        w * 0.68,
        h - 32,
        w * 0.34,
        h + 6,
        0,
        h - 4,
      )
      ..close();

    canvas.save();
    canvas.clipPath(clipPath);

    // 1. Deep Titanium Navy base gradient
    final basePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF0A102A),
          Color(0xFF101C4D),
          Color(0xFF0C153B),
        ],
        stops: [0.0, 0.55, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), basePaint);

    // 2. Upper electric Royal Blue sweep
    final upperBand = Path()
      ..moveTo(-20, h * 0.44 + shift * 0.45)
      ..cubicTo(
        w * 0.24,
        h * 0.26 - shift * 0.25,
        w * 0.54,
        h * 0.14 + shift * 0.2,
        w + 20,
        -h * 0.04,
      )
      ..lineTo(w + 20, h * 0.32 + shift * 0.3)
      ..cubicTo(
        w * 0.68,
        h * 0.24 + shift * 0.2,
        w * 0.30,
        h * 0.56 - shift * 0.15,
        -20,
        h * 0.58 + shift * 0.45,
      )
      ..close();

    canvas.drawPath(
      upperBand,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            Color(0xFF142E7A),
            Color(0xFF1E4FD9),
            Color(0xFF007AFF),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // 3. Luminous Cyan-Azure hero ribbon
    final cyanRibbon = Path()
      ..moveTo(-20, h * 0.55 + shift * 0.7)
      ..cubicTo(
        w * 0.22,
        h * 0.72 + shift * 0.3,
        w * 0.48,
        h * 0.16 - shift * 0.2,
        w + 20,
        h * 0.19 - shift * 0.35,
      )
      ..lineTo(w + 20, h * 0.44 - shift * 0.2)
      ..cubicTo(
        w * 0.56,
        h * 0.37 - shift * 0.1,
        w * 0.26,
        h * 0.80 + shift * 0.35,
        -20,
        h * 0.63 + shift * 0.75,
      )
      ..close();

    canvas.drawPath(
      cyanRibbon,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            Color(0xFF007AFF),
            Color(0xFF00B4D8),
            Color(0xFF6CE5FF),
          ],
          stops: [0.0, 0.52, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // 4. Overlapping Royal Blue -> Indigo-Violet lower ribbon
    final indigoRibbon = Path()
      ..moveTo(-20, h * 0.60 + shift * 0.85)
      ..cubicTo(
        w * 0.24,
        h * 0.84 + shift * 0.4,
        w * 0.58,
        h * 0.38 - shift * 0.1,
        w + 20,
        h * 0.40 - shift * 0.25,
      )
      ..lineTo(w + 20, h * 0.62 - shift * 0.1)
      ..cubicTo(
        w * 0.64,
        h * 0.56,
        w * 0.28,
        h * 0.90 + shift * 0.45,
        -20,
        h * 0.69 + shift * 0.9,
      )
      ..close();

    canvas.drawPath(
      indigoRibbon,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFF316BFF),
            Color(0xFF5856D6),
            Color(0xFF8B84FF),
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    // 5. Soft bottom-left deep navy veil so "Welcome Back" stays high-contrast WCAG AAA
    final bottomVeil = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          const Color(0xFF0B1336).withValues(alpha: 0.0),
          const Color(0xFF0B1336).withValues(alpha: 0.72),
          const Color(0xFF0A1130).withValues(alpha: 0.96),
        ],
        stops: const [0.46, 0.74, 1.0],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), bottomVeil);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NexusWaveHeroPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _GradientSignInButton extends StatelessWidget {
  const _GradientSignInButton({
    required this.label,
    required this.isLoading,
    required this.onPressed,
  });

  final String label;
  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: enabled
              ? const [Color(0xFF007AFF), Color(0xFF4F46E5)]
              : [
                  const Color(0xFF007AFF).withValues(alpha: 0.55),
                  const Color(0xFF4F46E5).withValues(alpha: 0.55),
                ],
        ),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: const Color(0xFF2E5BFF).withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 7),
                ),
              ]
            : const [],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          child: SizedBox(
            height: 52,
            child: Center(
              child: isLoading
                  ? const CupertinoActivityIndicator(
                      color: Colors.white,
                      radius: 10,
                    )
                  : Text(
                      label,
                      style: NexusTextStyles.bodyMedium(
                        color: Colors.white,
                      ).copyWith(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickDemoSquareTile extends StatelessWidget {
  const _QuickDemoSquareTile({
    required this.role,
    required this.icon,
    required this.isLoading,
    required this.enabled,
    required this.onTap,
  });

  final NexusRole role;
  final IconData icon;
  final bool isLoading;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final readable = NexusColors.readableAccent(role.accent);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: NexusColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isLoading ? readable : const Color(0xFFE8EBF2),
          width: isLoading ? 1.3 : 1.0,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 24,
                  child: Center(
                    child: isLoading
                        ? const CupertinoActivityIndicator(radius: 9)
                        : Icon(icon, size: 22, color: readable),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  role.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: NexusTextStyles.caption(
                    color: NexusColors.textPrimary,
                  ).copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ResetStepRow extends StatelessWidget {
  const _ResetStepRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: NexusTextStyles.bodyMedium().copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: NexusTextStyles.caption(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
