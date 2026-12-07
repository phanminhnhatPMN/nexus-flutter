import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_brand_mark.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Unified Sign In screen supporting all 6 demo roles (Customer, Retail, Technical, Tech-Lead, Billing, Admin).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usernameController = TextEditingController(text: 'customer.demo');
  final _passwordController = TextEditingController(text: 'Nexus-Demo-2026!');
  bool _obscure = true;
  bool _loading = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_loading) return;
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      showNexusToast(context, 'Enter your username and password.', isError: true);
      return;
    }

    setState(() => _loading = true);
    try {
      final session = await NexusScope.read(context).login(username, password);
      if (!mounted) return;
      final label = session.displayName ?? session.username ?? username;
      showNexusToast(context, 'Signed in as $label');
      context.go(session.nexusRole.defaultRoute);
    } on NexusApiException catch (e) {
      if (!mounted) return;
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      showNexusToast(context, 'Unable to sign in. Please try again.', isError: true);
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _signInAsDemo(NexusRole role) async {
    if (_loading) return;
    _usernameController.text = role.demoUsername;
    _passwordController.text = 'Nexus-Demo-2026!';
    await _signIn();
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
                    enabled: !_loading,
                    style: NexusTextStyles.monoCode(fontSize: 14),
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: 'customer.demo',
                      prefixIcon: Icon(CupertinoIcons.person, size: 17),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('Password', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _passwordController,
                    enabled: !_loading,
                    obscureText: _obscure,
                    onSubmitted: (_) => _signIn(),
                    decoration: InputDecoration(
                      hintText: '••••••••••••',
                      prefixIcon: const Icon(CupertinoIcons.lock, size: 17),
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
                    label: _loading ? 'Signing In...' : 'Sign In to Nexus',
                    color: NexusColors.publicAccent,
                    onPressed: _loading ? null : _signIn,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'One-tap sign-in for each portal role',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final role in demoRoles)
                        ActionChip(
                          avatar: CircleAvatar(
                            backgroundColor: role.accent,
                            radius: 4.5,
                          ),
                          label: Text(
                            role.label,
                            style: NexusTextStyles.caption(
                              color: NexusColors.textPrimary,
                            ),
                          ),
                          backgroundColor: role.accent.withValues(alpha: 0.09),
                          side: BorderSide(
                            color: role.accent.withValues(alpha: 0.24),
                          ),
                          shape: const StadiumBorder(),
                          onPressed: _loading ? null : () => _signInAsDemo(role),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: TextButton(
                onPressed: _loading ? null : () => context.push('/auth/register'),
                child: const Text('New Customer? Create Self-Service Account'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
