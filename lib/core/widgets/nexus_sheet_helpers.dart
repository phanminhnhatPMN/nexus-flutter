import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';

/// Opens a crisp Apple-style rounded bottom sheet with sticky header and drag handle.
Future<T?> showNexusBottomSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Widget child,
  Widget? footer,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.36),
    builder: (sheetCtx) {
      final bottomInset = MediaQuery.viewInsetsOf(sheetCtx).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetCtx).height * 0.88,
          ),
          decoration: const BoxDecoration(
            color: NexusColors.canvas,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(color: Colors.white, width: 1),
            ),
            boxShadow: [
              BoxShadow(
                color: Color(0x1A000000),
                blurRadius: 24,
                offset: Offset(0, -6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: SafeArea(
              top: false,
              bottom: bottomInset == 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Center(
                          child: Container(
                            width: 36,
                            height: 5,
                            decoration: BoxDecoration(
                              color: const Color(0x4D3C3C43),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(title, style: NexusTextStyles.title2()),
                                  if (subtitle != null) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      subtitle,
                                      style: NexusTextStyles.caption(),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Tooltip(
                              message: 'Close',
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: IconButton(
                                  onPressed: () =>
                                      Navigator.of(sheetCtx).maybePop(),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints.tightFor(
                                    width: 44,
                                    height: 44,
                                  ),
                                  icon: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: const BoxDecoration(
                                      color: Color(0x14767680),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      CupertinoIcons.xmark,
                                      size: 15,
                                      color: NexusColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0x12000000)),
                  Flexible(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                      child: child,
                    ),
                  ),
                  if (footer != null) ...[
                    const Divider(height: 1, color: Color(0x12000000)),
                    Container(
                      width: double.infinity,
                      color: NexusColors.surface,
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: footer,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

OverlayEntry? _activeToastEntry;

/// Floating pill toast rendered above modal bottom sheets and the Liquid Glass nav bar.
void showNexusToast(
  BuildContext context,
  String message, {
  bool isError = false,
  OverlayState? rootOverlay,
}) {
  if (isError) {
    HapticFeedback.mediumImpact();
  }
  final overlay = rootOverlay ?? Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        elevation: 4,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 98),
        backgroundColor:
            isError ? NexusColors.dangerText : NexusColors.textPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        content: Row(
          children: [
            Icon(
              isError
                  ? CupertinoIcons.exclamationmark_circle_fill
                  : CupertinoIcons.checkmark_circle_fill,
              size: 18,
              color: Colors.white,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: NexusTextStyles.bodyMedium(color: Colors.white),
              ),
            ),
          ],
        ),
        duration: Duration(milliseconds: isError ? 3400 : 2600),
      ),
    );
    return;
  }

  final prev = _activeToastEntry;
  _activeToastEntry = null;
  if (prev != null) {
    if (prev.mounted) {
      prev.remove();
    }
    prev.dispose();
  }

  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => _NexusOverlayToast(
      message: message,
      isError: isError,
      onDismissed: () {
        if (identical(_activeToastEntry, entry)) {
          _activeToastEntry = null;
        }
        if (entry.mounted) {
          entry.remove();
        }
        entry.dispose();
      },
      onDisposed: () {
        if (identical(_activeToastEntry, entry)) {
          _activeToastEntry = null;
        }
      },
    ),
  );
  _activeToastEntry = entry;
  overlay.insert(entry);
}

class _NexusOverlayToast extends StatefulWidget {
  const _NexusOverlayToast({
    required this.message,
    required this.isError,
    required this.onDismissed,
    required this.onDisposed,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismissed;
  final VoidCallback onDisposed;

  @override
  State<_NexusOverlayToast> createState() => _NexusOverlayToastState();
}

class _NexusOverlayToastState extends State<_NexusOverlayToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: widget.isError ? 3400 : 2600),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          widget.onDismissed();
        }
      });

    _opacity = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.0, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 8,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1.0),
        weight: 80,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 12,
      ),
    ]).animate(_controller);

    _slide = TweenSequence<Offset>([
      TweenSequenceItem(
        tween: Tween<Offset>(begin: const Offset(0, -0.35), end: Offset.zero)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 8,
      ),
      TweenSequenceItem(
        tween: ConstantTween<Offset>(Offset.zero),
        weight: 80,
      ),
      TweenSequenceItem(
        tween: Tween<Offset>(begin: Offset.zero, end: const Offset(0, -0.2))
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 12,
      ),
    ]).animate(_controller);

    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.95, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 8,
      ),
      TweenSequenceItem(
        tween: ConstantTween<double>(1.0),
        weight: 80,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 0.98)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 12,
      ),
    ]).animate(_controller);

    _controller.forward();
  }

  @override
  void dispose() {
    widget.onDisposed();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    return Positioned(
      top: topInset + 12,
      left: 16,
      right: 16,
      child: IgnorePointer(
        child: Material(
          color: Colors.transparent,
          child: SlideTransition(
            position: _slide,
            child: FadeTransition(
              opacity: _opacity,
              child: ScaleTransition(
                scale: _scale,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: widget.isError
                                  ? const Color(0xE0C81D25)
                                  : const Color(0xDC1C1C1E),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.18),
                                width: 0.9,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  widget.isError
                                      ? CupertinoIcons.exclamationmark_circle_fill
                                      : CupertinoIcons.checkmark_circle_fill,
                                  size: 18,
                                  color: widget.isError
                                      ? Colors.white
                                      : NexusColors.customerAccentBright,
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    widget.message,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: NexusTextStyles.bodyMedium(
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tactile iOS UISegmentedControl with sliding elevated white thumb.
class NexusSegmentedPill<T> extends StatelessWidget {
  const NexusSegmentedPill({
    super.key,
    required this.values,
    required this.selected,
    required this.labelBuilder,
    required this.onChanged,
    this.accentColor = NexusColors.textPrimary,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelBuilder;
  final ValueChanged<T> onChanged;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) return const SizedBox.shrink();
    final idx = values.indexOf(selected);
    final safeIdx = idx >= 0 ? idx : 0;
    final alignX =
        values.length <= 1 ? 0.0 : -1.0 + (2.0 * safeIdx / (values.length - 1));
    final selectedFg = NexusColors.readableAccent(accentColor);

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: NexusColors.segmentedTrack,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x0A000000), width: 0.5),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: Alignment(alignX, 0),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / values.length,
                heightFactor: 1.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: NexusColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0x0F000000),
                      width: 0.5,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 8,
                        offset: Offset(0, 3),
                      ),
                      BoxShadow(
                        color: Color(0x0A000000),
                        blurRadius: 1,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final item in values)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (item != selected) {
                        HapticFeedback.selectionClick();
                      }
                      onChanged(item);
                    },
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: values.length >= 4 ? 4 : 8,
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 180),
                        style: NexusTextStyles.caption(
                          color: item == selected
                              ? selectedFg
                              : NexusColors.textSecondary,
                        ).copyWith(
                          fontWeight: item == selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            labelBuilder(item),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            softWrap: false,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Full-capsule primary CTA button.
class NexusPrimaryButton extends StatelessWidget {
  const NexusPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.color = NexusColors.publicAccent,
    this.icon,
    this.compact = false,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color color;
  final IconData? icon;
  final bool compact;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final fill = NexusColors.buttonFill(color);
    final enabled = onPressed != null && !isLoading;
    return SizedBox(
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: (enabled || isLoading)
              ? [
                  BoxShadow(
                    color: fill.withValues(alpha: isLoading ? 0.16 : 0.24),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: ElevatedButton(
          onPressed: enabled
              ? () {
                  HapticFeedback.lightImpact();
                  onPressed!();
                }
              : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: fill,
            foregroundColor: Colors.white,
            disabledBackgroundColor: isLoading
                ? fill.withValues(alpha: 0.84)
                : NexusColors.surfaceMuted,
            disabledForegroundColor:
                isLoading ? Colors.white : NexusColors.textTertiary,
            elevation: 0,
            minimumSize: Size(0, compact ? 44 : 50),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: EdgeInsets.symmetric(
              horizontal: 18,
              vertical: compact ? 10 : 13,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
            textStyle: NexusTextStyles.bodyMedium(color: Colors.white).copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading) ...[
                const CupertinoActivityIndicator(
                  radius: 8.5,
                  color: Colors.white,
                ),
                const SizedBox(width: 8),
              ] else if (icon != null) ...[
                Icon(icon, size: 17),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-capsule secondary bordered button.
class NexusSecondaryButton extends StatelessWidget {
  const NexusSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.foregroundColor = NexusColors.textPrimary,
    this.icon,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Color foregroundColor;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final resolvedFg = (foregroundColor == NexusColors.retailAccent ||
            foregroundColor == NexusColors.technicalAccent)
        ? NexusColors.readableAccent(foregroundColor)
        : foregroundColor;
    final isDanger = resolvedFg == NexusColors.dangerText;
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: !enabled
              ? NexusColors.surfaceMuted
              : (isDanger
                  ? NexusColors.dangerBg.withValues(alpha: 0.55)
                  : NexusColors.surface),
          foregroundColor: !enabled ? NexusColors.textTertiary : resolvedFg,
          disabledForegroundColor: NexusColors.textTertiary,
          side: !enabled
              ? const BorderSide(color: Color(0x0F000000), width: 1)
              : BorderSide(
                  color: isDanger
                      ? NexusColors.dangerText.withValues(alpha: 0.25)
                      : const Color(0x1C000000),
                  width: 1,
                ),
          minimumSize: Size(0, compact ? 44 : 50),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: compact ? 10 : 13,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: NexusTextStyles.bodyMedium(
            color: !enabled ? NexusColors.textTertiary : resolvedFg,
          ).copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
