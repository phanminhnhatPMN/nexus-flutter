import 'package:flutter/cupertino.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Admin Quick Ops Directory for toggling Customer (`ACTIVE`/`SUSPENDED`) & Staff (`Active`/`Deactivated`).
class AdminDirectoryScreen extends StatefulWidget {
  const AdminDirectoryScreen({super.key});

  @override
  State<AdminDirectoryScreen> createState() => _AdminDirectoryScreenState();
}

class _AdminDirectoryScreenState extends State<AdminDirectoryScreen> {
  String _tab = 'customers';
  late final Map<int, bool> _customerActive = {
    for (final c in NexusMockData.customers) c.id: c.status == 'ACTIVE',
  };
  late final Map<int, bool> _staffActive = {
    for (final s in NexusMockData.staffAccounts) s.id: s.active,
  };

  @override
  Widget build(BuildContext context) {
    return NexusScrollBody(
      children: [
        const NexusPageHeader(
          title: 'Directory',
          subtitle: 'Toggle Customer & Staff Access States',
          eyebrow: 'ADMIN ACCESS CONTROL',
          role: NexusRole.admin,
        ),
        NexusSegmentedPill<String>(
          values: const ['customers', 'staff'],
          selected: _tab,
          accentColor: NexusColors.adminAccent,
          labelBuilder: (v) => v == 'customers'
              ? 'Customers (${NexusMockData.customers.length})'
              : 'Staff (${NexusMockData.staffAccounts.length})',
          onChanged: (v) => setState(() => _tab = v),
        ),
        const SizedBox(height: 14),
        if (_tab == 'customers')
          for (final c in NexusMockData.customers) ...[
            Builder(
              builder: (context) {
                final isActive = _customerActive[c.id] ?? true;
                return BentoCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(c.code, style: NexusTextStyles.monoCode(fontSize: 12)),
                                StatusPill.forStatus(isActive ? 'ACTIVE' : 'SUSPENDED'),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(c.name, style: NexusTextStyles.cardTitle()),
                            Text(
                              '${c.customerType} · ${NexusMockData.cityName(c.cityCode)}',
                              style: NexusTextStyles.caption(),
                            ),
                          ],
                        ),
                      ),
                      CupertinoSwitch(
                        value: isActive,
                        activeTrackColor: NexusColors.adminAccent,
                        onChanged: (val) {
                          setState(() => _customerActive[c.id] = val);
                          showNexusToast(
                            context,
                            '${c.code} -> ${val ? 'ACTIVE' : 'SUSPENDED'} (Static UI)',
                          );
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
          ]
        else
          for (final staff in NexusMockData.staffAccounts) ...[
            Builder(
              builder: (context) {
                final isActive = _staffActive[staff.id] ?? true;
                final isSelfAdmin = staff.username == 'admin.demo';
                return BentoCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  staff.username,
                                  style: NexusTextStyles.monoCode(fontSize: 12.5),
                                ),
                                StatusPill.forStatus(
                                  isActive ? 'Active' : 'Deactivated',
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(staff.displayName, style: NexusTextStyles.cardTitle()),
                            Text(
                              '${staff.role} · ${staff.shopName}',
                              style: NexusTextStyles.caption(),
                            ),
                          ],
                        ),
                      ),
                      CupertinoSwitch(
                        value: isActive,
                        activeTrackColor: NexusColors.adminAccent,
                        onChanged: isSelfAdmin
                            ? (_) => showNexusToast(
                                  context,
                                  'Cannot deactivate last active Admin (rule guard)',
                                  isError: true,
                                )
                            : (val) {
                                setState(() => _staffActive[staff.id] = val);
                                showNexusToast(
                                  context,
                                  '${staff.username} -> ${val ? 'Active' : 'Deactivated'} (Static UI)',
                                );
                              },
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}
