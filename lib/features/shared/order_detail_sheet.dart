import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Shows full order details, deposit waiver snapshot, timeline, and optional rating CTA.
Future<void> showOrderDetailSheet(
  BuildContext context,
  OrderModel order, {
  bool allowRating = false,
}) {
  return showNexusBottomSheet<void>(
    context,
    title: 'Order ${order.code}',
    subtitle: '${order.planName} · ${order.connectionCount} line(s)',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BentoCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ServiceTypeBadge(type: order.type),
                  StatusPill.forStatus(order.status),
                  StatusPill.forStatus(order.depositStatus),
                ],
              ),
              const SizedBox(height: 12),
              _DetailLine(label: 'Customer', value: '${order.customerName} (${order.customerCode})'),
              const SizedBox(height: 6),
              _DetailLine(
                label: 'Territory',
                value: '${NexusMockData.cityName(order.cityCode)} (${order.cityCode})',
              ),
              const SizedBox(height: 6),
              _DetailLine(
                label: 'Snapshot Tariff',
                value: '${formatUsd(order.snapshotPrice)} × ${order.connectionCount} lines',
              ),
              const SizedBox(height: 6),
              _DetailLine(
                label: 'Security Deposit',
                value:
                    '${formatUsd(order.depositCollected)} / ${formatUsd(order.depositRequired)} (${order.bulkDiscountPercent}% bulk waiver)',
              ),
              if (order.accountId != null) ...[
                const SizedBox(height: 10),
                CopyableCodeBadge(
                  rawCode: order.accountId!,
                  displayCode: formatAccountId(order.accountId!),
                  label: 'Account',
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text('PROVISIONING TIMELINE', style: NexusTextStyles.eyebrow()),
        ),
        BentoCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              for (var i = 0; i < order.timeline.length; i++) ...[
                _TimelineItem(
                  entry: order.timeline[i],
                  isLast: i == order.timeline.length - 1,
                ),
              ],
            ],
          ),
        ),
        if (allowRating && order.status == 'Connected') ...[
          const SizedBox(height: 14),
          if (order.feedbackRating != null)
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Your Service Rating', style: NexusTextStyles.cardTitle()),
                      const Spacer(),
                      for (var s = 0; s < 5; s++)
                        Icon(
                          s < order.feedbackRating!
                              ? CupertinoIcons.star_fill
                              : CupertinoIcons.star,
                          size: 16,
                          color: NexusColors.retailAccent,
                        ),
                    ],
                  ),
                  if (order.feedbackComment != null) ...[
                    const SizedBox(height: 6),
                    Text(order.feedbackComment!, style: NexusTextStyles.caption()),
                  ],
                ],
              ),
            )
          else
            NexusPrimaryButton(
              label: 'Rate This Connection (1–5 Stars)',
              color: NexusColors.customerAccent,
              icon: CupertinoIcons.star_fill,
              onPressed: () {
                Navigator.of(context).pop();
                showFeedbackRatingSheet(context, order);
              },
            ),
        ],
      ],
    ),
  );
}

/// Interactive 1–5 star rating bottom sheet for Connected orders.
Future<void> showFeedbackRatingSheet(BuildContext context, OrderModel order) {
  var selectedStars = 5;
  final commentController = TextEditingController();
  return showNexusBottomSheet<void>(
    context,
    title: 'Rate Service',
    subtitle: 'Order ${order.code} · ${order.planName}',
    child: StatefulBuilder(
      builder: (ctx, setState) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BentoCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text('Tap a rating (1–5)', style: NexusTextStyles.cardTitle()),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 1; i <= 5; i++)
                        IconButton(
                          onPressed: () => setState(() => selectedStars = i),
                          icon: Icon(
                            i <= selectedStars
                                ? CupertinoIcons.star_fill
                                : CupertinoIcons.star,
                            size: 30,
                            color: i <= selectedStars
                                ? NexusColors.retailAccent
                                : NexusColors.textTertiary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: commentController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Share installation speed or line quality...',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: 'Submit $selectedStars-Star Feedback',
              color: NexusColors.customerAccent,
              onPressed: () {
                Navigator.of(ctx).pop();
                showNexusToast(
                  context,
                  'Submitted $selectedStars/5 rating for ${order.code} (Static UI)',
                );
              },
            ),
          ],
        );
      },
    ),
  );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(label, style: NexusTextStyles.caption()),
        ),
        Expanded(
          child: Text(value, style: NexusTextStyles.bodyMedium()),
        ),
      ],
    );
  }
}

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({required this.entry, required this.isLast});

  final OrderTimelineEntry entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 10,
              height: 10,
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: isLast ? NexusColors.successText : NexusColors.publicAccent,
                shape: BoxShape.circle,
              ),
            ),
            if (!isLast)
              Container(
                width: 1.5,
                height: 44,
                color: NexusColors.hairline,
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    StatusPill.forStatus(entry.status),
                    const Spacer(),
                    Text(
                      entry.actor,
                      style: NexusTextStyles.monoCode(
                        fontSize: 11,
                        color: NexusColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(entry.note, style: NexusTextStyles.body()),
                const SizedBox(height: 2),
                Text(entry.at, style: NexusTextStyles.caption()),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
