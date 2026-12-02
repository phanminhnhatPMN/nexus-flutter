import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Technical Connection Lifecycle screen (`Suspend`, `Reactivate`, `Terminate`).
class TechnicalLifecycleScreen extends StatefulWidget {
  const TechnicalLifecycleScreen({super.key});

  @override
  State<TechnicalLifecycleScreen> createState() =>
      _TechnicalLifecycleScreenState();
}

class _TechnicalLifecycleScreenState extends State<TechnicalLifecycleScreen> {
  String _filter = 'ALL';

  @override
  Widget build(BuildContext context) {
    final items = NexusMockData.connections.where((c) {
      if (_filter == 'ALL') return true;
      return c.status == _filter;
    }).toList();

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Lifecycle',
          subtitle: 'Suspend, Reactivate & Terminate Connections',
          eyebrow: 'CONNECTION CONTROL',
          role: NexusRole.technical,
        ),
        NexusSegmentedPill<String>(
          values: const ['ALL', 'Active', 'TemporarilyInactive', 'PermanentlyInactive'],
          selected: _filter,
          accentColor: NexusColors.technicalAccent,
          labelBuilder: (v) => switch (v) {
            'ALL' => 'All',
            'Active' => 'Active',
            'TemporarilyInactive' => 'Temp Off',
            _ => 'Closed',
          },
          onChanged: (v) => setState(() => _filter = v),
        ),
        const SizedBox(height: 14),
        for (final conn in items) ...[
          BentoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BentoHeaderRow(
                  badges: [
                    ServiceTypeBadge(type: conn.type),
                    StatusPill.forStatus(conn.status),
                  ],
                  trailing: Text('${conn.connectionCount}L', style: NexusTextStyles.monoCode()),
                ),
                const SizedBox(height: 10),
                Text(conn.customerName, style: NexusTextStyles.sectionTitle()),
                const SizedBox(height: 4),
                CopyableCodeBadge(
                  rawCode: conn.accountId,
                  displayCode: formatAccountId(conn.accountId),
                ),
                const SizedBox(height: 6),
                Text(
                  '${conn.planName} · ${conn.equipmentName} · Deposit ${formatUsd(conn.depositHeld)}',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 12),
                if (conn.status == 'Active')
                  Row(
                    children: [
                      Expanded(
                        child: NexusSecondaryButton(
                          label: 'Suspend',
                          compact: true,
                          foregroundColor: NexusColors.warningText,
                          icon: CupertinoIcons.pause_circle,
                          onPressed: () => showNexusToast(
                            context,
                            'Suspended ${conn.accountId} (Static UI)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: NexusSecondaryButton(
                          label: 'Terminate',
                          compact: true,
                          foregroundColor: NexusColors.dangerText,
                          icon: CupertinoIcons.xmark_octagon,
                          onPressed: () => _confirmTerminate(context, conn),
                        ),
                      ),
                    ],
                  )
                else if (conn.status == 'TemporarilyInactive')
                  Row(
                    children: [
                      Expanded(
                        child: NexusPrimaryButton(
                          label: 'Reactivate',
                          compact: true,
                          color: NexusColors.technicalAccent,
                          icon: CupertinoIcons.play_circle_fill,
                          onPressed: () => showNexusToast(
                            context,
                            'Reactivated ${conn.accountId} (Static UI)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: NexusSecondaryButton(
                          label: 'Terminate',
                          compact: true,
                          foregroundColor: NexusColors.dangerText,
                          onPressed: () => _confirmTerminate(context, conn),
                        ),
                      ),
                    ],
                  )
                else
                  Text(
                    'Permanently inactive · Billing handles deposit refund (${conn.refundStatus}).',
                    style: NexusTextStyles.caption(color: NexusColors.neutralPurpleText),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  void _confirmTerminate(BuildContext context, ConnectionModel conn) {
    showNexusBottomSheet<void>(
      context,
      title: 'Terminate Connection',
      subtitle:
          '${formatAccountId(conn.accountId)} · Unlocks ${formatUsd(conn.depositHeld)} deposit refund in Billing',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: const TextField(
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'Termination note (e.g., subscriber requested close)...',
              ),
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'Confirm Permanent Termination',
            color: NexusColors.dangerText,
            onPressed: () {
              Navigator.of(context).pop();
              showNexusToast(
                context,
                'Terminated ${conn.accountId}; deposit ready for Billing refund (Static UI)',
              );
            },
          ),
        ],
      ),
    );
  }
}
