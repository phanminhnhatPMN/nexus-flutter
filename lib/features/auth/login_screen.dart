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
  NexusRole? _loadingDemoRole;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn({NexusRole? demoRole}) async {
    if (_loading) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.isEmpty || password.isEmpty) {
      showNexusToast(context, 'Enter your username and password.', isError: true);
      return;
    }

    setState(() {
      _loading = true;
      _loadingDemoRole = demoRole;
    });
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
        setState(() {
          _loading = false;
          _loadingDemoRole = null;
        });
      }
    }
  }

  Future<void> _signInAsDemo(NexusRole role) async {
    if (_loading) return;
    _usernameController.text = role.demoUsername;
    _passwordController.text = 'Nexus-Demo-2026!';
    await _signIn(demoRole: role);
  }

  String _demoRoleSubtitle(NexusRole role) => switch (role) {
        NexusRole.customer => 'Orders & bills',
        NexusRole.retail => 'Store orders',
        NexusRole.technical => 'Survey & install',
        NexusRole.techLead => 'Review & activate',
        NexusRole.billing => 'Invoices & cash',
        NexusRole.admin => 'Catalog & users',
        NexusRole.public => 'Public access',
      };

  @override
  Widget build(BuildContext context) {
    final demoRoles = NexusRole.values.where((r) => r != NexusRole.public).toList();

    return PopScope(
      canPop: !_loading,
      child: Scaffold(
        backgroundColor: NexusColors.canvas,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(CupertinoIcons.back),
            onPressed: _loading
                ? null
                : () => context.canPop()
                    ? context.pop()
                    : context.go('/public/home'),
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
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Username', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _usernameController,
                      enabled: !_loading,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.username],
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
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.password],
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _signIn(),
                      decoration: InputDecoration(
                        hintText: '••••••••••••',
                        prefixIcon: const Icon(CupertinoIcons.lock, size: 17),
                        suffixIcon: IconButton(
                          tooltip: _obscure ? 'Show password' : 'Hide password',
                          icon: Icon(
                            _obscure
                                ? CupertinoIcons.eye
                                : CupertinoIcons.eye_slash,
                            size: 18,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    NexusPrimaryButton(
                      label: _loading && _loadingDemoRole == null
                          ? 'Signing In...'
                          : 'Sign In to Nexus',
                      isLoading: _loading && _loadingDemoRole == null,
                      color: NexusColors.publicAccent,
                      onPressed: _loading ? null : _signIn,
                    ),
                  ],
                ),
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
                  for (var row = 0; row < demoRoles.length; row += 2) ...[
                    if (row > 0) const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var col = 0; col < 2; col++) ...[
                          if (col > 0) const SizedBox(width: 10),
                          if (row + col < demoRoles.length)
                            Expanded(
                              child: _DemoRoleGridTile(
                                role: demoRoles[row + col],
                                subtitle:
                                    _demoRoleSubtitle(demoRoles[row + col]),
                                isLoading:
                                    _loadingDemoRole == demoRoles[row + col],
                                enabled: !_loading,
                                onTap: () =>
                                    _signInAsDemo(demoRoles[row + col]),
                              ),
                            )
                          else
                            const Expanded(child: SizedBox.shrink()),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: TextButton(
                onPressed: _loading ? null : () => context.push('/auth/register'),
                child: const Text('New customer? Create an account'),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _DemoRoleGridTile extends StatelessWidget {
  const _DemoRoleGridTile({
    required this.role,
    required this.subtitle,
    required this.isLoading,
    required this.enabled,
    required this.onTap,
  });

  final NexusRole role;
  final String subtitle;
  final bool isLoading;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final readable = NexusColors.readableAccent(role.accent);
    return Material(
      color: role.accent.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isLoading
                  ? readable
                  : role.accent.withValues(alpha: 0.24),
              width: isLoading ? 1.2 : 0.85,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: readable,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      role.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: NexusTextStyles.bodyMedium(
                        color: NexusColors.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (isLoading) ...[
                    const SizedBox(width: 6),
                    const CupertinoActivityIndicator(radius: 7.5),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: NexusTextStyles.caption(
                  color: NexusColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
