import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';

/// Apple Fitness-inspired circular progress ring with rounded stroke caps.
class NexusActivityRing extends StatelessWidget {
  const NexusActivityRing({
    super.key,
    required this.progress,
    required this.color,
    this.size = 76,
    this.strokeWidth = 9,
    this.centerLabel,
    this.centerIcon,
  });

  final double progress;
  final Color color;
  final double size;
  final double strokeWidth;
  final String? centerLabel;
  final IconData? centerIcon;

  @override
  Widget build(BuildContext context) {
    final clamped = progress.clamp(0.0, 1.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: clamped),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            builder: (context, animValue, _) {
              return CustomPaint(
                size: Size.square(size),
                painter: _ActivityRingPainter(
                  progress: animValue,
                  color: color,
                  trackColor: color.withValues(alpha: 0.14),
                  strokeWidth: strokeWidth,
                ),
              );
            },
          ),
          if (centerLabel != null)
            Padding(
              padding: EdgeInsets.all(strokeWidth + 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  centerLabel!,
                  style: NexusTextStyles.monoCode(
                    fontSize: size * 0.21,
                    fontWeight: FontWeight.w700,
                    color: NexusColors.textPrimary,
                  ),
                ),
              ),
            )
          else if (centerIcon != null)
            Icon(centerIcon, size: size * 0.34, color: color),
        ],
      ),
    );
  }
}

class _ActivityRingPainter extends CustomPainter {
  const _ActivityRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    if (progress <= 0) return;

    final rect = Rect.fromCircle(center: center, radius: radius);
    final sweep = 2 * math.pi * progress;
    final activePaint = Paint()
      ..shader = SweepGradient(
        colors: [color.withValues(alpha: 0.72), color, color],
        stops: const [0.0, 0.45, 1.0],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      activePaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ActivityRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.color != color ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.strokeWidth != strokeWidth;
}
