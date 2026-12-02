import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Public tracker supporting 11-char Order IDs and 16-char Account IDs.
class PublicTrackScreen extends StatefulWidget {
  const PublicTrackScreen({super.key});

  @override
  State<PublicTrackScreen> createState() => _PublicTrackScreenState();
}

class _PublicTrackScreenState extends State<PublicTrackScreen> {
  final TextEditingController _controller =
      TextEditingController(text: 'B0000000001');
  OrderModel _selected = NexusMockData.orders.first;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _lookup(String raw) {
    final normalized = raw.trim().toUpperCase().replaceAll('-', '');
    final found = NexusMockData.orders.where(
      (o) =>
          o.code == normalized ||
          (o.accountId != null && o.accountId!.toUpperCase() == normalized),
    );
    if (found.isEmpty) {
      showNexusToast(
        context,
        'No record found for "$normalized". Try a sample below.',
        isError: true,
      );
      return;
    }
    setState(() {
      _controller.text = normalized;
      _selected = found.first;
    });
  }

  @override
  Widget build(BuildContext context) {
    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Track',
          subtitle: 'Order & Connection Status',
          role: NexusRole.public,
        ),
        BentoCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      style: NexusTextStyles.monoCode(fontSize: 14.5),
                      decoration: const InputDecoration(
                        hintText: 'Order ID or Account ID',
                        prefixIcon: Icon(CupertinoIcons.search, size: 18),
                      ),
                      onSubmitted: _lookup,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 46,
                    height: 46,
                    child: FilledButton(
                      onPressed: () => _lookup(_controller.text),
                      style: FilledButton.styleFrom(
                        backgroundColor: NexusColors.publicAccent,
                        foregroundColor: Colors.white,
                        padding: EdgeInsets.zero,
                        shape: const CircleBorder(),
                      ),
                      child: const Icon(CupertinoIcons.arrow_right, size: 20),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final sample in const [
                    'B0000000001',
                    'D0000000002',
                    'B101000000000001',
                  ])
                    ActionChip(
                      label: Text(
                        sample,
                        style: NexusTextStyles.monoCode(fontSize: 11.5),
                      ),
                      backgroundColor: NexusColors.surfaceMuted,
                      side: const BorderSide(color: NexusColors.hairline),
                      onPressed: () => _lookup(sample),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BentoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BentoHeaderRow(
                badges: [
                  ServiceTypeBadge(type: _selected.type),
                  StatusPill.forStatus(_selected.status),
                ],
              ),
              const SizedBox(height: 10),
              Text(_selected.planName, style: NexusTextStyles.title2()),
              const SizedBox(height: 4),
              Text(
                '${NexusMockData.cityName(_selected.cityCode)} · ${_selected.connectionCount} line(s)',
                style: NexusTextStyles.caption(),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  CopyableCodeBadge(rawCode: _selected.code, label: 'Order'),
                  if (_selected.accountId != null)
                    CopyableCodeBadge(
                      rawCode: _selected.accountId!,
                      displayCode: formatAccountId(_selected.accountId!),
                      label: 'Account',
                    ),
                ],
              ),
              const Divider(height: 22),
              Text('PROVISIONING STAGES', style: NexusTextStyles.eyebrow()),
              const SizedBox(height: 10),
              for (final step in _selected.timeline) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StatusPill.forStatus(step.status),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(step.note, style: NexusTextStyles.body()),
                          Text(step.at, style: NexusTextStyles.caption()),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Text(
                'Private details and balances are hidden on public lookup.',
                style: NexusTextStyles.caption(color: NexusColors.textTertiary),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
