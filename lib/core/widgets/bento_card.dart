import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';

/// Signature Apple Light Bento card (`22px` corners, hairline border, soft ambient lift).
class BentoCard extends StatelessWidget {
  const BentoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.backgroundColor = NexusColors.surface,
    this.borderColor = NexusColors.hairline,
    this.radius = 22,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color backgroundColor;
  final Color borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final container = Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: const [
          BoxShadow(
            color: NexusColors.shadowAmbient,
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radius),
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
    return container;
  }
}

/// Circular chevron button (`>`) used on Apple Fitness / Health Bento tiles.
class BentoChevronCircle extends StatelessWidget {
  const BentoChevronCircle({
    super.key,
    this.size = 24,
    this.backgroundColor = NexusColors.surfaceMuted,
    this.iconColor = NexusColors.textSecondary,
  });

  final double size;
  final Color backgroundColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
      ),
      child: Icon(
        CupertinoIcons.chevron_forward,
        size: size * 0.54,
        color: iconColor,
      ),
    );
  }
}

/// Compact 2-column Bento metric tile with colored tabular hero figure and optional bar chart.
class BentoMetricTile extends StatelessWidget {
  const BentoMetricTile({
    super.key,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.accentColor,
    this.bars,
    this.onTap,
    this.badge,
  });

  final String title;
  final String value;
  final String subtitle;
  final Color accentColor;
  final List<double>? bars;
  final VoidCallback? onTap;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return BentoCard(
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: NexusTextStyles.cardTitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              if (onTap != null) const BentoChevronCircle(),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: NexusTextStyles.metricHero(fontSize: 22, color: accentColor),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: NexusTextStyles.caption(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (bars != null && bars!.isNotEmpty) ...[
            const SizedBox(height: 12),
            BentoMiniBarChart(values: bars!, color: accentColor),
          ],
          if (badge != null) ...[
            const SizedBox(height: 10),
            badge!,
          ],
        ],
      ),
    );
  }
}

/// Crisp Apple-style vertical bar sparkline inside Bento tiles.
class BentoMiniBarChart extends StatelessWidget {
  const BentoMiniBarChart({
    super.key,
    required this.values,
    required this.color,
    this.height = 34,
  });

  final List<double> values;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++) ...[
            Expanded(
              child: Container(
                height: (values[i].clamp(0.15, 1.0) * height),
                decoration: BoxDecoration(
                  color: i >= values.length - 2
                      ? color
                      : color.withValues(alpha: 0.28 + (values[i] * 0.35)),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            if (i != values.length - 1) const SizedBox(width: 4),
          ],
        ],
      ),
    );
  }
}

/// Responsive card header row wrapping status badges cleanly beside a trailing widget.
class BentoHeaderRow extends StatelessWidget {
  const BentoHeaderRow({
    super.key,
    required this.badges,
    this.trailing,
  });

  final List<Widget> badges;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: badges,
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 8),
          trailing!,
        ],
      ],
    );
  }
}
