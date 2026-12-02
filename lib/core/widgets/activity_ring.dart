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
          CustomPaint(
            size: Size.square(size),
            painter: _ActivityRingPainter(
              progress: clamped,
              color: color,
              trackColor: color.withValues(alpha: 0.16),
              strokeWidth: strokeWidth,
            ),
          ),
          if (centerLabel != null)
            Text(
              centerLabel!,
              style: NexusTextStyles.monoCode(
                fontSize: size * 0.21,
                fontWeight: FontWeight.w700,
                color: NexusColors.textPrimary,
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

    final sweep = 2 * math.pi * progress;
    final activePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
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
