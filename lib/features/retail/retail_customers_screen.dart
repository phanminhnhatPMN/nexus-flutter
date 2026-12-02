import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Retail Customer Directory with search and New Customer onboarding modal.
class RetailCustomersScreen extends StatefulWidget {
  const RetailCustomersScreen({super.key});

  @override
  State<RetailCustomersScreen> createState() => _RetailCustomersScreenState();
}

class _RetailCustomersScreenState extends State<RetailCustomersScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = NexusMockData.customers.where((c) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return c.name.toLowerCase().contains(q) ||
          c.code.toLowerCase().contains(q) ||
          c.phone.toLowerCase().contains(q);
    }).toList();

    return NexusScrollBody(
      children: [
        NexusPageHeader(
          title: 'Customers',
          subtitle: 'Subscriber Onboarding & Directory',
          eyebrow: 'RETAIL OUTLET #101',
          role: NexusRole.retail,
          trailingAction: FilledButton.icon(
            onPressed: () => _showNewCustomerSheet(context),
            style: FilledButton.styleFrom(
              backgroundColor: NexusColors.retailAccent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            icon: const Icon(CupertinoIcons.plus, size: 16),
            label: const Text('New'),
          ),
        ),
        BentoCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: const InputDecoration(
              fillColor: Colors.transparent,
              hintText: 'Search CUS-code, name, or phone...',
              prefixIcon: Icon(CupertinoIcons.search, size: 18),
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final customer in filtered) ...[
          BentoCard(
            onTap: () => _showCustomerDetail(context, customer),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BentoHeaderRow(
                  badges: [
                    CopyableCodeBadge(rawCode: customer.code),
                    StatusPill.forStatus(customer.status),
                  ],
                  trailing: const BentoChevronCircle(),
                ),
                const SizedBox(height: 10),
                Text(customer.name, style: NexusTextStyles.sectionTitle()),
                const SizedBox(height: 4),
                Text(
                  '${customer.customerType} · ${NexusMockData.cityName(customer.cityCode)} (${customer.cityCode})',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 4),
                Text(
                  '${customer.phone} · ${customer.address}',
                  style: NexusTextStyles.body(color: NexusColors.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  void _showCustomerDetail(BuildContext context, CustomerModel c) {
    showNexusBottomSheet<void>(
      context,
      title: c.name,
      subtitle: '${c.code} · ${c.customerType}',
      child: BentoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusPill.forStatus(c.status),
            const Divider(height: 20),
            _Line('Phone', c.phone),
            _Line('Email', c.email),
            _Line('City', '${NexusMockData.cityName(c.cityCode)} (${c.cityCode})'),
            _Line('Address', c.address),
            if (c.taxId != null) _Line('Tax ID', c.taxId!),
          ],
        ),
      ),
    );
  }

  void _showNewCustomerSheet(BuildContext context) {
    var city = '101';
    var type = 'Individual';
    showNexusBottomSheet<void>(
      context,
      title: 'Register New Customer',
      subtitle: 'Generates sequential CUS-xxxxxx subscriber code',
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              BentoCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Subscriber Name', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    const TextField(decoration: InputDecoration(hintText: 'Full name or company')),
                    const SizedBox(height: 10),
                    Text('Phone', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    const TextField(decoration: InputDecoration(hintText: '+8490...')),
                    const SizedBox(height: 10),
                    Text('Territory City', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: city,
                      isExpanded: true,
                      items: [
                        for (final c in NexusMockData.cities)
                          DropdownMenuItem(
                            value: c.code,
                            child: Text(
                              '${c.code} · ${c.name}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setModalState(() => city = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    Text('Address', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    const TextField(decoration: InputDecoration(hintText: 'Street, Ward, District')),
                    const SizedBox(height: 10),
                    NexusSegmentedPill<String>(
                      values: const ['Individual', 'Corporate'],
                      selected: type,
                      accentColor: NexusColors.retailAccentText,
                      labelBuilder: (v) => v,
                      onChanged: (v) => setModalState(() => type = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              NexusPrimaryButton(
                label: 'Save Customer Profile',
                color: NexusColors.retailAccent,
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showNexusToast(context, 'Created customer CUS-000005 (Static UI)');
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 82, child: Text(label, style: NexusTextStyles.caption())),
          Expanded(child: Text(value, style: NexusTextStyles.bodyMedium())),
        ],
      ),
    );
  }
}
