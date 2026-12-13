import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';

/// Signature Apple Light Bento card (`24px` corners, hairline border, dual ambient+contact lift).
class BentoCard extends StatefulWidget {
  const BentoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.backgroundColor = NexusColors.surface,
    this.borderColor = NexusColors.hairline,
    this.radius = 24,
    this.gradient,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color backgroundColor;
  final Color borderColor;
  final double radius;
  final Gradient? gradient;

  @override
  State<BentoCard> createState() => _BentoCardState();
}

class _BentoCardState extends State<BentoCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final effectiveBorder = widget.borderColor == NexusColors.hairline
        ? NexusColors.borderSubtle
        : widget.borderColor;

    final card = Container(
      decoration: BoxDecoration(
        color: widget.gradient == null ? widget.backgroundColor : null,
        gradient: widget.gradient,
        borderRadius: BorderRadius.circular(widget.radius),
        border: Border.all(color: effectiveBorder, width: 0.75),
        boxShadow: const [
          BoxShadow(
            color: NexusColors.shadowContact,
            blurRadius: 3,
            offset: Offset(0, 1),
          ),
          BoxShadow(
            color: NexusColors.shadowAmbient,
            blurRadius: 20,
            spreadRadius: -2,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(widget.radius),
        clipBehavior: Clip.antiAlias,
        child: widget.onTap == null
            ? Padding(
                padding: widget.padding,
                child: widget.child,
              )
            : InkWell(
                onTap: widget.onTap,
                onHighlightChanged: (highlighted) {
                  if (mounted && _pressed != highlighted) {
                    setState(() => _pressed = highlighted);
                  }
                },
                borderRadius: BorderRadius.circular(widget.radius),
                child: Padding(
                  padding: widget.padding,
                  child: widget.child,
                ),
              ),
      ),
    );

    if (widget.onTap == null) return card;
    return AnimatedScale(
      scale: _pressed ? 0.985 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: card,
    );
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
        border: Border.all(color: const Color(0x0D000000), width: 0.6),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 1),
        child: Icon(
          CupertinoIcons.chevron_forward,
          size: size * 0.54,
          color: iconColor,
        ),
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
    final readableColor = NexusColors.readableAccent(accentColor);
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
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: NexusTextStyles.metricHero(
                fontSize: 22,
                color: readableColor,
              ),
              maxLines: 1,
              softWrap: false,
            ),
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < values.length; i++) ...[
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: NexusColors.surfaceMuted,
                  borderRadius: BorderRadius.circular(999),
                ),
                alignment: Alignment.bottomCenter,
                child: values[i] <= 0
                    ? const SizedBox.shrink()
                    : Container(
                        height: (values[i].clamp(0.15, 1.0) * height),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: i >= values.length - 2
                              ? LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [color, color.withValues(alpha: 0.72)],
                                )
                              : null,
                          color: i >= values.length - 2
                              ? null
                              : color.withValues(
                                  alpha: 0.28 + (values[i] * 0.35),
                                ),
                        ),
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

/// Centered Apple-grade loading card.
class BentoLoadingCard extends StatelessWidget {
  const BentoLoadingCard({super.key});

  @override
  Widget build(BuildContext context) {
    return const BentoCard(
      padding: EdgeInsets.symmetric(vertical: 28),
      child: Center(child: CupertinoActivityIndicator()),
    );
  }
}

/// Semantic error card with inline Retry trigger.
class BentoErrorCard extends StatelessWidget {
  const BentoErrorCard({
    super.key,
    required this.title,
    required this.message,
    required this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return BentoCard(
      backgroundColor: NexusColors.dangerBg,
      borderColor: NexusColors.dangerText.withValues(alpha: 0.28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              CupertinoIcons.exclamationmark_circle_fill,
              size: 20,
              color: NexusColors.dangerText,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: NexusTextStyles.cardTitle(
                    color: NexusColors.dangerText,
                  ),
                ),
                const SizedBox(height: 2),
                Text(message, style: NexusTextStyles.caption()),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: NexusColors.dangerText,
              minimumSize: const Size(48, 36),
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

/// Compact Apple-style centered empty-state Bento card with circular tinted icon badge.
class BentoEmptyCard extends StatelessWidget {
  const BentoEmptyCard({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    this.subtitle,
    this.action,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return BentoCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBackground,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: iconColor),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: NexusTextStyles.cardTitle(),
            ),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: NexusTextStyles.caption(),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 14),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Unified header trailing action pill button (`+ New`, `+ New Order`, `+ Request`).
class NexusHeaderActionPill extends StatelessWidget {
  const NexusHeaderActionPill({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final fill = NexusColors.buttonFill(color);
    return FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: Colors.white,
        disabledBackgroundColor: NexusColors.surfaceMuted,
        disabledForegroundColor: NexusColors.textTertiary,
        elevation: 0,
        minimumSize: const Size(0, 40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 13),
        textStyle: NexusTextStyles.caption(color: Colors.white).copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
      icon: Icon(icon, size: 15),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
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
