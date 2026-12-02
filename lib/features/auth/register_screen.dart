import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_brand_mark.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Customer Self-Registration screen (`POST /api/register` schema preview).
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  String _selectedCity = '101';
  String _customerType = 'Individual';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NexusColors.canvas,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(CupertinoIcons.back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/public/home'),
        ),
        title: const NexusBrandLockup(markSize: 28),
        centerTitle: true,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Create Account', style: NexusTextStyles.largeTitle()),
            const SizedBox(height: 4),
            Text(
              'Activates immediately with a CUS-xxxxxx profile and Customer Portal access.',
              style: NexusTextStyles.caption(),
            ),
            const SizedBox(height: 16),
            BentoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Full Name', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  const TextField(
                    decoration: InputDecoration(hintText: 'Tran Minh B'),
                  ),
                  const SizedBox(height: 12),
                  Text('Phone Number', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  const TextField(
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(hintText: '+84912345678'),
                  ),
                  const SizedBox(height: 12),
                  Text('Territory City (3-Digit Code)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedCity,
                    isExpanded: true,
                    items: [
                      for (final city in NexusMockData.cities)
                        DropdownMenuItem(
                          value: city.code,
                          child: Text(
                            '${city.code} · ${city.name}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedCity = val);
                    },
                  ),
                  const SizedBox(height: 12),
                  Text('Installation Address', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  const TextField(
                    decoration: InputDecoration(hintText: '28 Nguyen Chi Thanh, Ba Dinh'),
                  ),
                  const SizedBox(height: 12),
                  Text('Customer Type', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  NexusSegmentedPill<String>(
                    values: const ['Individual', 'Corporate'],
                    selected: _customerType,
                    accentColor: NexusColors.publicAccent,
                    labelBuilder: (v) => v,
                    onChanged: (v) => setState(() => _customerType = v),
                  ),
                  const SizedBox(height: 12),
                  Text('Username (cannot match cus-000000)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  const TextField(
                    decoration: InputDecoration(hintText: 'minhb.nexus'),
                  ),
                  const SizedBox(height: 12),
                  Text('Password (12–128 characters)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  const TextField(
                    obscureText: true,
                    decoration: InputDecoration(hintText: 'Min 12 characters'),
                  ),
                  const SizedBox(height: 16),
                  NexusPrimaryButton(
                    label: 'Register & Enter Customer Portal',
                    color: NexusColors.customerAccent,
                    onPressed: () {
                      showNexusToast(
                        context,
                        'Created CUS-000005 & signed in (Static UI)',
                      );
                      context.go('/customer/overview');
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
