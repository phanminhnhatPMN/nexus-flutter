import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Technical Feasibility Queue (`Pending` -> `Feasible` or `NotFeasible`).
class TechnicalFeasibilityScreen extends StatefulWidget {
  const TechnicalFeasibilityScreen({super.key});

  @override
  State<TechnicalFeasibilityScreen> createState() =>
      _TechnicalFeasibilityScreenState();
}

class _TechnicalFeasibilityScreenState
    extends State<TechnicalFeasibilityScreen> {
  final Map<String, bool> _distanceOk = {'B0000000004': true};
  final Map<String, bool> _serverOk = {'B0000000004': true};
  final Map<String, bool> _landlineOk = {'B0000000004': true};

  @override
  Widget build(BuildContext context) {
    final pendingOrders = [
      ...NexusMockData.orders.where((o) => o.status == 'Pending'),
      // Extra sample Dial-Up pending order to showcase landlineFeasible switch.
      const OrderModel(
        code: 'D0000000007',
        requestId: 109,
        status: 'Pending',
        customerName: 'Nguyen Lan Anh',
        customerCode: 'CUS-000003',
        customerPhone: '+84905112233',
        cityCode: '103',
        address: '45 Bach Dang, Hai Chau, Da Nang',
        planName: 'Dial-Up 60 Hours',
        type: ServiceType.dialUp,
        connectionCount: 1,
        snapshotPrice: 130.00,
        hasNexusLandline: false,
        createdAt: '2026-12-02 11:00 UTC',
        depositStatus: 'Uncollected',
        depositCollected: 0,
        depositRequired: 325.00,
        bulkDiscountPercent: 0,
        timeline: [],
      ),
    ];

    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Feasibility',
          subtitle: 'Site, Port & Landline Checks',
          role: NexusRole.technical,
        ),
        for (final order in pendingOrders) ...[
          _buildAssessmentCard(context, order),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildAssessmentCard(BuildContext context, OrderModel order) {
    final dist = _distanceOk[order.code] ?? true;
    final srv = _serverOk[order.code] ?? true;
    final ll = _landlineOk[order.code] ?? true;
    final needsLandlineCheck =
        order.type == ServiceType.dialUp && !order.hasNexusLandline;

    return BentoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: order.type),
              StatusPill.forStatus(order.status),
            ],
            trailing: Text(
              '${order.connectionCount} line(s)',
              style: NexusTextStyles.monoCode(),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '${order.code} · ${order.customerName}',
            style: NexusTextStyles.sectionTitle(),
          ),
          const SizedBox(height: 3),
          Text(
            '${order.planName} · ${NexusMockData.cityName(order.cityCode)} (${order.cityCode})',
            style: NexusTextStyles.caption(),
          ),
          Text(order.address, style: NexusTextStyles.caption()),
          const Divider(height: 22),
          _SwitchRow(
            label: 'Distance Within Threshold',
            value: dist,
            onChanged: (v) => setState(() => _distanceOk[order.code] = v),
          ),
          const SizedBox(height: 8),
          _SwitchRow(
            label: 'Server / Port Capacity Available',
            value: srv,
            onChanged: (v) => setState(() => _serverOk[order.code] = v),
          ),
          if (needsLandlineCheck) ...[
            const SizedBox(height: 8),
            _SwitchRow(
              label: 'New Nexus Landline Pair Feasible',
              value: ll,
              onChanged: (v) => setState(() => _landlineOk[order.code] = v),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: NexusPrimaryButton(
                  label: 'Mark Feasible',
                  compact: true,
                  color: NexusColors.technicalAccent,
                  icon: CupertinoIcons.checkmark_alt_circle_fill,
                  onPressed: (dist && srv && (!needsLandlineCheck || ll))
                      ? () => showNexusToast(
                            context,
                            'Order ${order.code} marked Feasible (Static UI)',
                          )
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NexusSecondaryButton(
                  label: 'Not Feasible',
                  compact: true,
                  foregroundColor: NexusColors.dangerText,
                  onPressed: () => _showRejectSheet(context, order),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showRejectSheet(BuildContext context, OrderModel order) {
    showNexusBottomSheet<void>(
      context,
      title: 'Mark Not Feasible',
      subtitle: 'Order ${order.code} · ${order.customerName}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: const TextField(
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Reason (e.g., conduit distance > 3.5km or server port full)...',
              ),
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'Confirm Not Feasible',
            color: NexusColors.dangerText,
            onPressed: () {
              Navigator.of(context).pop();
              showNexusToast(
                context,
                'Marked ${order.code} Not Feasible (Static UI)',
                isError: true,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: NexusTextStyles.bodyMedium())),
        CupertinoSwitch(
          value: value,
          activeTrackColor: NexusColors.technicalAccent,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
