import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';

/// Opens a compact Account sheet (Sign In / Register when anonymous,
/// or the complete Profile hub with Edit Profile / Staff details & Sign Out when signed in).
Future<void> showDemoRoleSwitcher(
  BuildContext context, {
  required NexusRole currentRole,
}) {
  final router = GoRouter.of(context);
  final sessionController = NexusScope.read(context);
  final session = sessionController.session;
  final effectiveRole =
      session.isAuthenticated ? session.nexusRole : NexusRole.public;

  if (!session.isAuthenticated || effectiveRole == NexusRole.public) {
    return showNexusBottomSheet<void>(
      context,
      title: 'Account',
      subtitle: 'Sign in or create a customer account',
      child: Row(
        children: [
          Expanded(
            child: NexusPrimaryButton(
              label: 'Sign In',
              color: NexusColors.publicAccent,
              icon: CupertinoIcons.arrow_right_circle_fill,
              onPressed: () {
                Navigator.of(context, rootNavigator: true).pop();
                router.push('/auth/login');
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: NexusSecondaryButton(
              label: 'Register',
              icon: CupertinoIcons.person_add,
              onPressed: () {
                Navigator.of(context, rootNavigator: true).pop();
                router.push('/auth/register');
              },
            ),
          ),
        ],
      ),
    );
  }

  final displayName = session.displayName ?? effectiveRole.displayName;
  final username = session.username ?? effectiveRole.demoUsername;
  final customerCode = session.customerCode;
  final avatarInitial =
      displayName.trim().isNotEmpty ? displayName.trim()[0].toUpperCase() : 'N';

  return showNexusBottomSheet<void>(
    context,
    title: 'Profile',
    subtitle: (effectiveRole == NexusRole.customer && customerCode != null)
        ? 'Customer · $customerCode'
        : '${effectiveRole.label} · ${effectiveRole.subtitle}',
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BentoCard(
          padding: const EdgeInsets.all(14),
          onTap: () {
            Navigator.of(context, rootNavigator: true).pop();
            if (effectiveRole == NexusRole.customer) {
              _showEditProfileSheet(
                context,
                effectiveRole,
                username: username,
                customerCode: customerCode,
              );
            } else {
              _showStaffProfileSheet(
                context,
                effectiveRole,
                displayName: displayName,
                username: username,
              );
            }
          },
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: effectiveRole.accent.withValues(alpha: 0.14),
                  border: Border.all(color: effectiveRole.accent, width: 1.8),
                ),
                child: Center(
                  child: Text(
                    avatarInitial,
                    style: NexusTextStyles.cardTitle(
                      color: effectiveRole == NexusRole.retail
                          ? NexusColors.retailAccentText
                          : effectiveRole.accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      style: NexusTextStyles.cardTitle(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '@$username',
                      style: NexusTextStyles.monoCode(
                        fontSize: 12,
                        color: NexusColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusPill.forStatus('Active'),
                        if (effectiveRole == NexusRole.customer &&
                            customerCode != null)
                          CopyableCodeBadge(rawCode: customerCode),
                      ],
                    ),
                    if (effectiveRole == NexusRole.customer) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Tap to edit',
                        style: NexusTextStyles.caption(
                          color: NexusColors.textTertiary,
                        ).copyWith(fontSize: 11.5),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const BentoChevronCircle(),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BentoCard(
          padding: EdgeInsets.zero,
          child: _SheetActionRow(
            icon: CupertinoIcons.square_arrow_left,
            iconColor: NexusColors.dangerText,
            label: 'Sign Out',
            textColor: NexusColors.dangerText,
            showChevron: false,
            onTap: () async {
              final rootNav = Navigator.of(context, rootNavigator: true);
              final rootOverlay =
                  rootNav.overlay ?? Overlay.maybeOf(context, rootOverlay: true);
              rootNav.pop();
              await sessionController.logout();
              router.go('/public/home');
              if (rootOverlay != null && rootOverlay.mounted) {
                showNexusToast(
                  rootOverlay.context,
                  'Signed out of @$username',
                  rootOverlay: rootOverlay,
                );
              }
            },
          ),
        ),
      ],
    ),
  );
}

Future<void> _showStaffProfileSheet(
  BuildContext hostContext,
  NexusRole role, {
  required String displayName,
  required String username,
}) {
  return showNexusBottomSheet<void>(
    hostContext,
    title: 'Staff Profile',
    subtitle: '${role.label} · @$username',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BentoCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ReadOnlyRow('Display Name', displayName),
              const Divider(height: 18),
              _ReadOnlyRow('Username', '@$username', mono: true),
              const Divider(height: 18),
              _ReadOnlyRow('Role', role.label),
              const Divider(height: 18),
              _ReadOnlyRow('Workspace', role.subtitle),
              const Divider(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text('Status', style: NexusTextStyles.caption()),
                  ),
                  const SizedBox(width: 8),
                  StatusPill.forStatus('Active'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Staff credentials and outlet assignments are managed by Operations Admin.',
          style: NexusTextStyles.caption(),
        ),
      ],
    ),
  );
}

Future<void> _showEditProfileSheet(
  BuildContext hostContext,
  NexusRole role, {
  required String username,
  String? customerCode,
}) {
  return showNexusBottomSheet<void>(
    hostContext,
    title: 'Edit Profile',
    subtitle: '${customerCode ?? 'Customer'} · @$username',
    child: _EditCustomerProfileForm(
      role: role,
      onSaved: (message) {
        if (hostContext.mounted) {
          showNexusToast(hostContext, message);
        }
      },
    ),
  );
}

class _EditCustomerProfileForm extends StatefulWidget {
  const _EditCustomerProfileForm({
    required this.role,
    required this.onSaved,
  });

  final NexusRole role;
  final ValueChanged<String> onSaved;

  @override
  State<_EditCustomerProfileForm> createState() =>
      _EditCustomerProfileFormState();
}

class _EditCustomerProfileFormState extends State<_EditCustomerProfileForm> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _addressCtrl = TextEditingController();
  final TextEditingController _contactPersonCtrl = TextEditingController();
  final TextEditingController _taxIdCtrl = TextEditingController();

  List<CityModel> _cities = const [];
  String? _cityCode;
  String _customerType = 'Individual';
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadLiveProfile();
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _contactPersonCtrl.dispose();
    _taxIdCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLiveProfile() async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.customer) {
      setState(() {
        _loading = false;
        _loadError = 'Sign in as a customer to edit your profile.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        controller.repository.getCustomerProfile(),
        controller.repository.listCities(),
      ]);
      if (!mounted) return;
      final profile = results[0] as CustomerProfileModel;
      final cities = results[1] as List<CityModel>;
      final effectiveCities =
          cities.isNotEmpty ? cities : List.of(NexusMockData.cities);

      setState(() {
        _cities = effectiveCities;
        _nameCtrl.text = profile.name;
        _phoneCtrl.text = profile.phone;
        _emailCtrl.text = profile.email ?? '';
        _addressCtrl.text = profile.address;
        _contactPersonCtrl.text = profile.contactPerson ?? '';
        _taxIdCtrl.text = profile.taxId ?? '';
        _cityCode = effectiveCities.any((c) => c.code == profile.cityCode)
            ? profile.cityCode
            : effectiveCities.first.code;
        final rawType = (profile.customerType ?? 'Individual').trim();
        _customerType = rawType.isEmpty ? 'Individual' : rawType;
      });
    } on NexusApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'Unable to load latest profile details.');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _save() async {
    if (_saving || _loading || _loadError != null || _cityCode == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final address = _addressCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    if (name.isEmpty || phone.isEmpty || address.isEmpty) {
      showNexusToast(
        context,
        'Name, phone, and address are required.',
        isError: true,
      );
      return;
    }
    if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(phone)) {
      showNexusToast(
        context,
        'Phone must be 7–15 digits (optional leading +).',
        isError: true,
      );
      return;
    }
    if (email.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      showNexusToast(context, 'Enter a valid email address.', isError: true);
      return;
    }

    final controller = NexusScope.read(context);
    final showCorporateFields = _customerType != 'Individual';
    final contactPerson = _contactPersonCtrl.text.trim();
    final taxId = _taxIdCtrl.text.trim();
    setState(() => _saving = true);
    try {
      final updated = await controller.repository.updateCustomerProfile(
        name: name,
        phone: phone,
        address: address,
        cityCode: _cityCode!,
        email: email.isEmpty ? null : email,
        contactPerson:
            !showCorporateFields || contactPerson.isEmpty ? null : contactPerson,
        taxId: !showCorporateFields || taxId.isEmpty ? null : taxId,
        customerType: _customerType,
      );
      try {
        await controller.refreshSession();
      } catch (_) {
        // Keep updated profile even if cookie claim refresh fails transiently.
      }
      controller.updateDisplayName(updated.name);
      controller.notifyDataChanged();
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      widget.onSaved('Updated profile for ${updated.code}');
    } on NexusApiException catch (e) {
      if (!mounted) return;
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      showNexusToast(context, 'Unable to update profile.', isError: true);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.role.accent;
    final formDisabled = _loading || _saving || _loadError != null;
    final typeOptions = <String>[
      'Individual',
      'Corporate',
      if (_customerType != 'Individual' && _customerType != 'Corporate')
        _customerType,
    ];
    final showCorporateFields = _customerType != 'Individual';

    return PopScope(
      canPop: !_saving,
      child: _loading
          ? const BentoLoadingCard()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_loadError != null) ...[
                  BentoCard(
                    padding: const EdgeInsets.all(12),
                    backgroundColor: NexusColors.warningBg,
                    borderColor:
                        NexusColors.warningText.withValues(alpha: 0.25),
                    child: Row(
                      children: [
                        const Icon(
                          CupertinoIcons.exclamationmark_triangle_fill,
                          size: 16,
                          color: NexusColors.warningText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _loadError!,
                            style: NexusTextStyles.caption(),
                          ),
                        ),
                        TextButton(
                          onPressed: _loadLiveProfile,
                          style: TextButton.styleFrom(
                            foregroundColor: NexusColors.warningText,
                            minimumSize: const Size(48, 36),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                BentoCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Full Name', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _nameCtrl,
                        enabled: !formDisabled,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(hintText: 'Your name'),
                      ),
                      const SizedBox(height: 12),
                      Text('Phone', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _phoneCtrl,
                        enabled: !formDisabled,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        style: NexusTextStyles.monoCode(fontSize: 14),
                      ),
                      const SizedBox(height: 12),
                      Text('Email', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _emailCtrl,
                        enabled: !formDisabled,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 12),
                      Text('Territory City', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        initialValue: _cities.any((c) => c.code == _cityCode)
                            ? _cityCode
                            : null,
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(14),
                        dropdownColor: NexusColors.surface,
                        icon: const Icon(
                          CupertinoIcons.chevron_up_chevron_down,
                          size: 15,
                          color: NexusColors.textSecondary,
                        ),
                        hint: const Text('Loading cities...'),
                        items: [
                          for (final city in _cities)
                            DropdownMenuItem(
                              value: city.code,
                              child: Text(
                                '${city.code} · ${city.name}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: formDisabled
                            ? null
                            : (val) {
                                if (val != null) {
                                  setState(() => _cityCode = val);
                                }
                              },
                      ),
                      const SizedBox(height: 12),
                      Text('Address', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _addressCtrl,
                        enabled: !formDisabled,
                        maxLines: 2,
                        textInputAction: showCorporateFields
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onSubmitted: showCorporateFields ? null : (_) => _save(),
                      ),
                      const SizedBox(height: 12),
                      Text('Customer Type', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      NexusSegmentedPill<String>(
                        values: typeOptions,
                        selected: _customerType,
                        accentColor: accent,
                        labelBuilder: (v) => v,
                        onChanged: (v) {
                          if (!formDisabled) {
                            setState(() => _customerType = v);
                          }
                        },
                      ),
                      if (showCorporateFields) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Contact Person',
                          style: NexusTextStyles.caption(),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _contactPersonCtrl,
                          enabled: !formDisabled,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            hintText: 'Primary contact',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text('Tax ID', style: NexusTextStyles.caption()),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _taxIdCtrl,
                          enabled: !formDisabled,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _save(),
                          style: NexusTextStyles.monoCode(fontSize: 14),
                          decoration: const InputDecoration(
                            hintText: 'Optional tax ID',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                NexusPrimaryButton(
                  label: _saving ? 'Saving...' : 'Save Changes',
                  color: accent,
                  icon: CupertinoIcons.checkmark_alt,
                  isLoading: _saving,
                  onPressed: formDisabled ? null : _save,
                ),
              ],
            ),
    );
  }
}

class _ReadOnlyRow extends StatelessWidget {
  const _ReadOnlyRow(this.label, this.value, {this.mono = false});

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label, style: NexusTextStyles.caption())),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: mono
                ? NexusTextStyles.monoCode(fontSize: 13)
                : NexusTextStyles.bodyMedium(),
          ),
        ),
      ],
    );
  }
}

class _SheetActionRow extends StatelessWidget {
  const _SheetActionRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
    this.textColor = NexusColors.textPrimary,
    this.showChevron = true,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onTap;
  final Color textColor;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 17, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: NexusTextStyles.bodyMedium(color: textColor)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            if (showChevron) const BentoChevronCircle(),
          ],
        ),
      ),
    );
  }
}
