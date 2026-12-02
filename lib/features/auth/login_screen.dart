import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_brand_mark.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Unified Sign In screen supporting all 5 demo roles (Customer, Retail, Technical, Billing, Admin).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController(text: 'customer.demo');
  final _passwordController = TextEditingController(text: 'Nexus-Demo-2026!');
  bool _obscure = true;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _signIn() {
    final user = _usernameController.text.trim().toLowerCase();
    final matched = NexusRole.values.firstWhere(
      (r) => r.demoUsername == user,
      orElse: () => NexusRole.customer,
    );
    showNexusToast(context, 'Signed in as ${matched.demoUsername}');
    context.go(matched.defaultRoute);
  }

  @override
  Widget build(BuildContext context) {
    final demoRoles = NexusRole.values.where((r) => r != NexusRole.public).toList();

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
            Text('Sign In', style: NexusTextStyles.largeTitle()),
            const SizedBox(height: 4),
            Text(
              'Use your Nexus Staff or Customer Portal credentials.',
              style: NexusTextStyles.caption(),
            ),
            const SizedBox(height: 16),
            BentoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Username', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _usernameController,
                    style: NexusTextStyles.monoCode(fontSize: 14),
                    decoration: const InputDecoration(hintText: 'customer.demo'),
                  ),
                  const SizedBox(height: 12),
                  Text('Password', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _passwordController,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      hintText: '••••••••••••',
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure ? CupertinoIcons.eye : CupertinoIcons.eye_slash,
                          size: 18,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  NexusPrimaryButton(
                    label: 'Sign In to Nexus',
                    color: NexusColors.publicAccent,
                    onPressed: _signIn,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text('QUICK DEMO', style: NexusTextStyles.eyebrow()),
            ),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final role in demoRoles)
                    ActionChip(
                      avatar: CircleAvatar(
                        backgroundColor: role.accent,
                        radius: 6,
                      ),
                      label: Text(
                        role.label,
                        style: NexusTextStyles.caption(color: NexusColors.textPrimary),
                      ),
                      backgroundColor: NexusColors.surfaceMuted,
                      side: const BorderSide(color: NexusColors.hairline),
                      onPressed: () {
                        _usernameController.text = role.demoUsername;
                        _passwordController.text = 'Nexus-Demo-2026!';
                        context.go(role.defaultRoute);
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: TextButton(
                onPressed: () => context.push('/auth/register'),
                child: const Text('New Customer? Create Self-Service Account'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
