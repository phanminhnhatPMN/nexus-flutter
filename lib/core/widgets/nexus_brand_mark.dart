import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';

/// Option B ("Nexus Titanium") Apple-style squircle brand mark with optional
/// animation progress drivers for the animated launch splash screen.
class NexusBrandMark extends StatelessWidget {
  const NexusBrandMark({
    super.key,
    this.size = 32,
    this.linkProgress = 1.0,
    this.ringProgress = 1.0,
    this.pulseProgress = 1.0,
    this.sonarPhase = 0.0,
    this.shimmerProgress = -1.0,
  });

  final double size;
  final double linkProgress;
  final double ringProgress;
  final double pulseProgress;
  final double sonarPhase;
  final double shimmerProgress;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.24);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF242731),
            Color(0xFF14161D),
            Color(0xFF090A0E),
          ],
          stops: [0.0, 0.48, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF090A0E).withValues(alpha: 0.28),
            blurRadius: size * 0.36,
            offset: Offset(0, size * 0.14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Brushed top-left specular titanium sheen & metallic rim
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.22),
                  width: math.max(0.8, size * 0.025),
                ),
                gradient: RadialGradient(
                  center: const Alignment(-0.7, -0.7),
                  radius: 1.1,
                  colors: [
                    Colors.white.withValues(alpha: 0.13),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
            CustomPaint(
              painter: _NexusTitaniumPainter(
                linkProgress: linkProgress.clamp(0.0, 1.0),
                ringProgress: ringProgress.clamp(0.0, 1.0),
                pulseProgress: pulseProgress.clamp(0.0, 1.0),
                sonarPhase: sonarPhase.clamp(0.0, 1.0),
                shimmerProgress: shimmerProgress,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NexusTitaniumPainter extends CustomPainter {
  const _NexusTitaniumPainter({
    required this.linkProgress,
    required this.ringProgress,
    required this.pulseProgress,
    required this.sonarPhase,
    required this.shimmerProgress,
  });

  final double linkProgress;
  final double ringProgress;
  final double pulseProgress;
  final double sonarPhase;
  final double shimmerProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 280.0;
    canvas.save();
    canvas.scale(s, s);

    // 1. Subtle architectural framing ring drawing smoothly
    if (ringProgress > 0) {
      final ringPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.08 * ringProgress)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0;
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(140, 140), radius: 84),
        -math.pi / 2,
        2 * math.pi * ringProgress,
        false,
        ringPaint,
      );
    }

    // 2. Twin interlocking geometric "N" links
    final leftOffset = Offset(-18 * (1.0 - linkProgress), 26 * (1.0 - linkProgress));
    final rightOffset = Offset(18 * (1.0 - linkProgress), -26 * (1.0 - linkProgress));

    final leftPath = Path()
      ..moveTo(76, 184)
      ..lineTo(116, 86)
      ..cubicTo(120, 77, 130, 76, 136, 83)
      ..lineTo(160, 114)
      ..lineTo(142, 156)
      ..lineTo(122, 130)
      ..lineTo(100, 184)
      ..cubicTo(95, 196, 71, 196, 76, 184)
      ..close();

    final rightPath = Path()
      ..moveTo(204, 96)
      ..lineTo(164, 194)
      ..cubicTo(160, 203, 150, 204, 144, 197)
      ..lineTo(120, 166)
      ..lineTo(138, 124)
      ..lineTo(158, 150)
      ..lineTo(180, 96)
      ..cubicTo(185, 84, 209, 84, 204, 96)
      ..close();

    if (linkProgress > 0.01) {
      // Left steel-platinum bar
      canvas.save();
      canvas.translate(leftOffset.dx, leftOffset.dy);
      final leftPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xFF8B93A1), Color(0xFFF4F6FA)],
        ).createShader(const Rect.fromLTWH(70, 70, 100, 130))
        ..color = Colors.white.withValues(alpha: linkProgress);
      canvas.drawPath(leftPath, leftPaint);
      canvas.restore();

      // Drop shadow under overlapping right bar
      canvas.save();
      canvas.translate(rightOffset.dx, rightOffset.dy + 5);
      canvas.drawPath(
        rightPath,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.42 * linkProgress)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
      canvas.restore();

      // Right bright-platinum bar
      canvas.save();
      canvas.translate(rightOffset.dx, rightOffset.dy);
      final rightPaint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFB9C0CC)],
        ).createShader(const Rect.fromLTWH(115, 80, 100, 130))
        ..color = Colors.white.withValues(alpha: linkProgress);
      canvas.drawPath(rightPath, rightPaint);
      canvas.restore();
    }

    // 3. Optional diagonal platinum shimmer sweep during launch animation
    if (shimmerProgress >= 0.0 && shimmerProgress <= 1.0) {
      final combined = Path.combine(PathOperation.union, leftPath, rightPath);
      canvas.save();
      canvas.clipPath(combined);
      final sweepX = -100 + 480 * shimmerProgress;
      final shimmerPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: 0.55),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(Rect.fromLTWH(sweepX, 40, 90, 220));
      canvas.drawRect(const Rect.fromLTWH(40, 40, 200, 200), shimmerPaint);
      canvas.restore();
    }

    // 4. Glowing Apple Emerald live-signal pulse node + sonar ripple
    if (pulseProgress > 0.01) {
      const dotCenter = Offset(206, 76);

      if (sonarPhase > 0.0 && sonarPhase < 1.0) {
        final sonarR = 11.0 + 28.0 * sonarPhase;
        canvas.drawCircle(
          dotCenter,
          sonarR,
          Paint()
            ..color = const Color(0xFF30D158).withValues(alpha: (1.0 - sonarPhase) * 0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.0 * (1.0 - sonarPhase * 0.5),
        );
      }

      // Soft radial emerald halo
      canvas.drawCircle(
        dotCenter,
        24 * pulseProgress,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFF30D158).withValues(alpha: 0.70 * pulseProgress),
              const Color(0xFF30D158).withValues(alpha: 0.0),
            ],
          ).createShader(Rect.fromCircle(center: dotCenter, radius: 24)),
      );
      canvas.drawCircle(
        dotCenter,
        10.5 * pulseProgress,
        Paint()..color = const Color(0xFF30D158),
      );
      canvas.drawCircle(
        dotCenter,
        5.0 * pulseProgress,
        Paint()..color = const Color(0xFFA7F3D0),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NexusTitaniumPainter oldDelegate) =>
      oldDelegate.linkProgress != linkProgress ||
      oldDelegate.ringProgress != ringProgress ||
      oldDelegate.pulseProgress != pulseProgress ||
      oldDelegate.sonarPhase != sonarPhase ||
      oldDelegate.shimmerProgress != shimmerProgress;
}

/// Horizontal lockup pairing the Nexus Titanium mark with the brand wordmark.
class NexusBrandLockup extends StatelessWidget {
  const NexusBrandLockup({super.key, this.markSize = 28});

  final double markSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NexusBrandMark(size: markSize),
        const SizedBox(width: 9),
        Text(
          'Nexus',
          style: NexusTextStyles.title2(),
        ),
      ],
    );
  }
}
