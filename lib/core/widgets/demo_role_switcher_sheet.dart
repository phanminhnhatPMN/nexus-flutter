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

String _formatProfileRoleLabel(String raw) {
  final trimmed = raw.trim();
  final lower = trimmed.toLowerCase();
  if (lower == 'techlead' || lower == 'tech-lead') return 'Tech Lead';
  return trimmed;
}

Widget _buildCustomerSuspendedBanner({String? detail}) {
  return BentoCard(
    padding: const EdgeInsets.all(12),
    backgroundColor: NexusColors.warningBg,
    borderColor: NexusColors.warningText.withValues(alpha: 0.28),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(
            CupertinoIcons.exclamationmark_triangle_fill,
            size: 16,
            color: NexusColors.warningText,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Account Suspended',
                style: NexusTextStyles.bodyMedium(
                  color: NexusColors.warningText,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                detail ??
                    'Your subscriber account is suspended in read-only mode. Profile edits, password changes, online payments, and plan changes are disabled until an administrator reactivates your account.',
                style: NexusTextStyles.caption(color: NexusColors.textPrimary),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

Widget _buildLoginStatusPill(bool active) {
  return StatusPill(
    label: active ? 'Login Active' : 'Login Deactivated',
    textColor: active ? NexusColors.successText : NexusColors.dangerText,
    backgroundColor: active ? NexusColors.successBg : NexusColors.dangerBg,
    showDot: true,
  );
}

/// Opens a compact Account sheet (Sign In when anonymous,
/// or the complete Profile hub with Edit Profile, Change Password / Staff details & Sign Out when signed in).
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
      subtitle: 'Sign in with your Nexus account',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NexusPrimaryButton(
            label: 'Sign In',
            color: NexusColors.publicAccent,
            icon: CupertinoIcons.arrow_right_circle_fill,
            onPressed: () {
              Navigator.of(context, rootNavigator: true).pop();
              router.push('/auth/login');
            },
          ),
          const SizedBox(height: 12),
          Text(
            'Customer logins are issued at Nexus Retail outlets.',
            textAlign: TextAlign.center,
            style: NexusTextStyles.caption(color: NexusColors.textSecondary),
          ),
        ],
      ),
    );
  }

  final displayName = session.displayName ?? effectiveRole.displayName;
  final username = session.username ?? effectiveRole.demoUsername;
  final customerCode = session.customerCode;

  return showNexusBottomSheet<void>(
    context,
    title: 'Profile',
    subtitle: (effectiveRole == NexusRole.customer && customerCode != null)
        ? 'Customer · $customerCode'
        : '${effectiveRole.label} · ${effectiveRole.subtitle}',
    child: _ProfileHubSheetBody(
      hostContext: context,
      router: router,
      sessionController: sessionController,
      effectiveRole: effectiveRole,
      displayName: displayName,
      username: username,
      customerCode: customerCode,
    ),
  );
}

class _ProfileHubSheetBody extends StatefulWidget {
  const _ProfileHubSheetBody({
    required this.hostContext,
    required this.router,
    required this.sessionController,
    required this.effectiveRole,
    required this.displayName,
    required this.username,
    this.customerCode,
  });

  final BuildContext hostContext;
  final GoRouter router;
  final NexusSessionController sessionController;
  final NexusRole effectiveRole;
  final String displayName;
  final String username;
  final String? customerCode;

  @override
  State<_ProfileHubSheetBody> createState() => _ProfileHubSheetBodyState();
}

class _ProfileHubSheetBodyState extends State<_ProfileHubSheetBody> {
  CustomerProfileModel? _customerProfile;
  StaffProfileModel? _staffProfile;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadProfileStatus();
    });
  }

  Future<void> _loadProfileStatus() async {
    final controller = widget.sessionController;
    if (!controller.isAuthenticated) return;
    try {
      if (widget.effectiveRole == NexusRole.customer) {
        final profile = await controller.repository.getCustomerProfile();
        controller.setCustomerAccountStatus(profile.status);
        if (!mounted) return;
        setState(() => _customerProfile = profile);
      } else if (widget.effectiveRole != NexusRole.public) {
        final profile = await controller.repository.getStaffProfile();
        if (!mounted) return;
        setState(() => _staffProfile = profile);
      }
    } catch (_) {
      // Keep optimistic session state if profile status lookup fails offline.
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectiveRole = widget.effectiveRole;
    final displayName = _customerProfile?.name ??
        _staffProfile?.displayName ??
        widget.displayName;
    final username = widget.username;
    final customerCode = (widget.customerCode != null &&
            widget.customerCode!.trim().isNotEmpty)
        ? widget.customerCode!.trim()
        : _customerProfile?.code;
    final avatarInitial = displayName.trim().isNotEmpty
        ? displayName.trim()[0].toUpperCase()
        : 'N';

    final isCustomer = effectiveRole == NexusRole.customer;
    final isCustomerSuspended = isCustomer &&
        ((_customerProfile?.status.trim().toUpperCase() == 'SUSPENDED') ||
            widget.sessionController.isCustomerSuspended);
    final statusBadgeValue = isCustomer
        ? (_customerProfile?.status ??
            (isCustomerSuspended ? 'SUSPENDED' : 'ACTIVE'))
        : ((_staffProfile?.active ?? true) ? 'Active' : 'Deactivated');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isCustomerSuspended) ...[
          _buildCustomerSuspendedBanner(),
          const SizedBox(height: 12),
        ],
        BentoCard(
          padding: const EdgeInsets.all(14),
          onTap: () {
            Navigator.of(context, rootNavigator: true).pop();
            if (isCustomer) {
              _showEditProfileSheet(
                widget.hostContext,
                effectiveRole,
                username: username,
                customerCode: customerCode,
              );
            } else {
              _showStaffProfileSheet(
                widget.hostContext,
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
                        StatusPill.forStatus(statusBadgeValue),
                        if (isCustomer && _customerProfile != null)
                          _buildLoginStatusPill(_customerProfile!.active),
                        if (isCustomer && customerCode != null)
                          CopyableCodeBadge(rawCode: customerCode),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isCustomerSuspended
                          ? 'Tap to view (read-only)'
                          : 'Tap to edit',
                      style: NexusTextStyles.caption(
                        color: NexusColors.textTertiary,
                      ).copyWith(fontSize: 11.5),
                    ),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SheetActionRow(
                icon: CupertinoIcons.lock_rotation,
                iconColor: effectiveRole.accent,
                label: 'Change Password',
                onTap: () {
                  Navigator.of(context, rootNavigator: true).pop();
                  _showChangePasswordSheet(
                    widget.hostContext,
                    effectiveRole,
                    username: username,
                    customerCode: customerCode,
                  );
                },
              ),
              const Divider(height: 1),
              _SheetActionRow(
                icon: CupertinoIcons.square_arrow_left,
                iconColor: NexusColors.dangerText,
                label: 'Sign Out',
                textColor: NexusColors.dangerText,
                showChevron: false,
                onTap: () async {
                  final rootNav = Navigator.of(context, rootNavigator: true);
                  final rootOverlay = rootNav.overlay ??
                      Overlay.maybeOf(context, rootOverlay: true);
                  rootNav.pop();
                  await widget.sessionController.logout();
                  widget.router.go('/auth/login');
                  if (rootOverlay != null && rootOverlay.mounted) {
                    showNexusToast(
                      rootOverlay.context,
                      'Signed out of @$username',
                      rootOverlay: rootOverlay,
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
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
    child: _EditStaffProfileForm(
      role: role,
      fallbackUsername: username,
      onSaved: (message) {
        if (hostContext.mounted) {
          showNexusToast(hostContext, message);
        }
      },
    ),
  );
}

class _EditStaffProfileForm extends StatefulWidget {
  const _EditStaffProfileForm({
    required this.role,
    required this.fallbackUsername,
    required this.onSaved,
  });

  final NexusRole role;
  final String fallbackUsername;
  final ValueChanged<String> onSaved;

  @override
  State<_EditStaffProfileForm> createState() => _EditStaffProfileFormState();
}

class _EditStaffProfileFormState extends State<_EditStaffProfileForm> {
  final TextEditingController _displayNameCtrl = TextEditingController();

  StaffProfileModel? _profile;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  String? _displayNameError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadLiveProfile();
    });
  }

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLiveProfile() async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated ||
        controller.role == NexusRole.customer ||
        controller.role == NexusRole.public) {
      setState(() {
        _loading = false;
        _loadError = 'Sign in with a staff account to edit your profile.';
      });
      return;
    }

    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final profile = await controller.repository.getStaffProfile();
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _displayNameCtrl.text = profile.displayName;
        _displayNameError = null;
      });
    } on NexusApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadError = 'Unable to load latest staff profile.');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  String? _formatAssignedOutlet(StaffProfileModel? profile) {
    if (profile == null) return null;
    final code = profile.retailShopCode?.trim();
    final name = profile.retailShopName?.trim();
    final cityCode = profile.retailShopCityCode?.trim();
    if ((code == null || code.isEmpty) && (name == null || name.isEmpty)) {
      return null;
    }
    final parts = <String>[
      if (code != null && code.isNotEmpty) code,
      if (name != null && name.isNotEmpty) name,
    ];
    final base = parts.join(' · ');
    if (cityCode != null && cityCode.isNotEmpty) {
      return '$base (City $cityCode)';
    }
    return base;
  }

  Future<void> _save() async {
    if (_saving || _loading || _loadError != null || _profile == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final trimmed = _displayNameCtrl.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _displayNameError = 'Display name is required.');
      showNexusToast(context, 'Display name is required.', isError: true);
      return;
    }
    if (trimmed.length > 100) {
      setState(
        () => _displayNameError = 'Display name must be 100 characters or fewer.',
      );
      showNexusToast(
        context,
        'Display name must be 100 characters or fewer.',
        isError: true,
      );
      return;
    }

    final controller = NexusScope.read(context);
    setState(() {
      _saving = true;
      _displayNameError = null;
    });
    try {
      final updated = await controller.updateStaffProfile(displayName: trimmed);
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      widget.onSaved('Updated profile for ${updated.displayName}');
    } on NexusApiException catch (e) {
      if (!mounted) return;
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      showNexusToast(context, 'Unable to update staff profile.', isError: true);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.role.accent;
    final formDisabled =
        _loading || _saving || _loadError != null || _profile == null;
    final effectiveUsername = _profile?.username ?? widget.fallbackUsername;
    final effectiveRole = _formatProfileRoleLabel(
      _profile?.role ?? widget.role.label,
    );
    final isActive = _profile?.active ?? true;
    final assignedOutlet = _formatAssignedOutlet(_profile);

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
                      Text('Display Name', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _displayNameCtrl,
                        enabled: !formDisabled,
                        maxLength: 100,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _save(),
                        onChanged: (_) {
                          if (_displayNameError != null) {
                            setState(() => _displayNameError = null);
                          }
                        },
                        decoration: InputDecoration(
                          hintText: 'Your display name',
                          counterText: '',
                          errorText: _displayNameError,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                BentoCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ReadOnlyRow('Username', '@$effectiveUsername', mono: true),
                      const Divider(height: 18),
                      _ReadOnlyRow('Role', effectiveRole),
                      const Divider(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Status',
                              style: NexusTextStyles.caption(),
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusPill.forStatus(
                            isActive ? 'Active' : 'Deactivated',
                          ),
                        ],
                      ),
                      if (assignedOutlet != null) ...[
                        const Divider(height: 18),
                        _ReadOnlyRow('Assigned Retail Outlet', assignedOutlet),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Username, role, and outlet assignments are managed by Operations Admin.',
                  style: NexusTextStyles.caption(),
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

  CustomerProfileModel? _profile;
  List<CityModel> _cities = const [];
  String? _cityCode;
  String? _customerType;
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  String? _nameError;
  String? _phoneError;
  String? _emailError;
  String? _cityError;
  String? _addressError;
  String? _contactPersonError;
  String? _taxIdError;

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
      controller.setCustomerAccountStatus(profile.status);
      final effectiveCities =
          cities.isNotEmpty ? cities : List.of(NexusMockData.cities);

      setState(() {
        _profile = profile;
        _cities = effectiveCities;
        _nameCtrl.text = profile.name;
        _phoneCtrl.text = profile.phone;
        _emailCtrl.text = profile.email ?? '';
        _addressCtrl.text = profile.address;
        _contactPersonCtrl.text = profile.contactPerson ?? '';
        _taxIdCtrl.text = profile.taxId ?? '';
        _cityCode = effectiveCities.any((c) => c.code == profile.cityCode)
            ? profile.cityCode
            : (effectiveCities.isNotEmpty ? effectiveCities.first.code : null);
        final rawType = profile.customerType?.trim();
        _customerType =
            (rawType == null || rawType.isEmpty) ? null : rawType;
        _nameError = null;
        _phoneError = null;
        _emailError = null;
        _cityError = null;
        _addressError = null;
        _contactPersonError = null;
        _taxIdError = null;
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
    final controller = NexusScope.read(context);
    final isSuspended =
        (_profile?.status.trim().toUpperCase() == 'SUSPENDED') ||
            controller.isCustomerSuspended;
    if (_saving || _loading || _loadError != null || isSuspended) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final name = _nameCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    final address = _addressCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final contactPerson = _contactPersonCtrl.text.trim();
    final taxId = _taxIdCtrl.text.trim();

    String? nameErr;
    String? phoneErr;
    String? emailErr;
    String? cityErr;
    String? addressErr;
    String? contactErr;
    String? taxErr;

    if (name.isEmpty) {
      nameErr = 'Full name or organization name is required.';
    } else if (name.length > 120) {
      nameErr = 'Name must be 120 characters or fewer.';
    }
    if (phone.isEmpty) {
      phoneErr = 'Phone number is required.';
    } else if (!RegExp(r'^\+?[0-9]{7,15}$').hasMatch(phone)) {
      phoneErr = 'Phone must be 7–15 digits (optional leading +).';
    }
    if (email.isNotEmpty &&
        (email.length > 160 ||
            !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email))) {
      emailErr = email.length > 160
          ? 'Email must be 160 characters or fewer.'
          : 'Enter a valid email address.';
    }
    if (_cityCode == null || _cityCode!.trim().isEmpty) {
      cityErr = 'Select a territory city.';
    }
    if (address.isEmpty) {
      addressErr = 'Installation address is required.';
    } else if (address.length > 240) {
      addressErr = 'Address must be 240 characters or fewer.';
    }
    if (contactPerson.length > 120) {
      contactErr = 'Contact person must be 120 characters or fewer.';
    }
    if (taxId.length > 32) {
      taxErr = 'Tax ID must be 32 characters or fewer.';
    }

    if (nameErr != null ||
        phoneErr != null ||
        emailErr != null ||
        cityErr != null ||
        addressErr != null ||
        contactErr != null ||
        taxErr != null) {
      setState(() {
        _nameError = nameErr;
        _phoneError = phoneErr;
        _emailError = emailErr;
        _cityError = cityErr;
        _addressError = addressErr;
        _contactPersonError = contactErr;
        _taxIdError = taxErr;
      });
      final firstErr = nameErr ??
          phoneErr ??
          emailErr ??
          cityErr ??
          addressErr ??
          contactErr ??
          taxErr!;
      showNexusToast(context, firstErr, isError: true);
      return;
    }

    setState(() {
      _saving = true;
      _nameError = null;
      _phoneError = null;
      _emailError = null;
      _cityError = null;
      _addressError = null;
      _contactPersonError = null;
      _taxIdError = null;
    });
    try {
      final updated = await controller.repository.updateCustomerProfile(
        name: name,
        phone: phone,
        address: address,
        cityCode: _cityCode!,
        email: email.isEmpty ? null : email,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        taxId: taxId.isEmpty ? null : taxId,
        customerType: _customerType,
      );
      controller.setCustomerAccountStatus(updated.status);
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
    final controller = NexusScope.of(context);
    final accent = widget.role.accent;
    final isSuspended =
        (_profile?.status.trim().toUpperCase() == 'SUSPENDED') ||
            controller.isCustomerSuspended;
    final formDisabled =
        _loading || _saving || _loadError != null || isSuspended;

    return PopScope(
      canPop: !_saving,
      child: _loading
          ? const BentoLoadingCard()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isSuspended) ...[
                  _buildCustomerSuspendedBanner(),
                  const SizedBox(height: 10),
                ],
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
                if (_profile != null) ...[
                  BentoCard(
                    padding: const EdgeInsets.all(12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusPill.forStatus(_profile!.status),
                        _buildLoginStatusPill(_profile!.active),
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
                      Text(
                        'Full Name or Organization',
                        style: NexusTextStyles.caption(),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _nameCtrl,
                        enabled: !formDisabled,
                        maxLength: 120,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) {
                          if (_nameError != null) {
                            setState(() => _nameError = null);
                          }
                        },
                        decoration: InputDecoration(
                          hintText: 'Your full name or organization',
                          counterText: '',
                          errorText: _nameError,
                          errorMaxLines: 2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text('Phone', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _phoneCtrl,
                        enabled: !formDisabled,
                        maxLength: 16,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        style: NexusTextStyles.monoCode(fontSize: 14),
                        onChanged: (_) {
                          if (_phoneError != null) {
                            setState(() => _phoneError = null);
                          }
                        },
                        decoration: InputDecoration(
                          counterText: '',
                          errorText: _phoneError,
                          errorMaxLines: 2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text('Email', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _emailCtrl,
                        enabled: !formDisabled,
                        maxLength: 160,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) {
                          if (_emailError != null) {
                            setState(() => _emailError = null);
                          }
                        },
                        decoration: InputDecoration(
                          hintText: 'Optional email address',
                          counterText: '',
                          errorText: _emailError,
                          errorMaxLines: 2,
                        ),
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
                        decoration: InputDecoration(
                          errorText: _cityError,
                          errorMaxLines: 2,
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
                                  setState(() {
                                    _cityCode = val;
                                    _cityError = null;
                                  });
                                }
                              },
                      ),
                      const SizedBox(height: 12),
                      Text('Address', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _addressCtrl,
                        enabled: !formDisabled,
                        maxLength: 240,
                        maxLines: 2,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) {
                          if (_addressError != null) {
                            setState(() => _addressError = null);
                          }
                        },
                        decoration: InputDecoration(
                          hintText: 'Installation address',
                          counterText: '',
                          errorText: _addressError,
                          errorMaxLines: 2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _ReadOnlyRow(
                        'Customer Type',
                        _customerType ?? '—',
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Managed by Nexus Retail or Admin.',
                        style: NexusTextStyles.caption(
                          color: NexusColors.textTertiary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Contact Person',
                        style: NexusTextStyles.caption(),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _contactPersonCtrl,
                        enabled: !formDisabled,
                        maxLength: 120,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) {
                          if (_contactPersonError != null) {
                            setState(() => _contactPersonError = null);
                          }
                        },
                        decoration: InputDecoration(
                          hintText: 'Optional primary contact',
                          counterText: '',
                          errorText: _contactPersonError,
                          errorMaxLines: 2,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text('Tax ID', style: NexusTextStyles.caption()),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _taxIdCtrl,
                        enabled: !formDisabled,
                        maxLength: 32,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _save(),
                        onChanged: (_) {
                          if (_taxIdError != null) {
                            setState(() => _taxIdError = null);
                          }
                        },
                        style: NexusTextStyles.monoCode(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: 'Optional tax ID',
                          counterText: '',
                          errorText: _taxIdError,
                          errorMaxLines: 2,
                        ),
                      ),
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

Future<void> _showChangePasswordSheet(
  BuildContext hostContext,
  NexusRole role, {
  required String username,
  String? customerCode,
}) {
  final subtitle = (role == NexusRole.customer && customerCode != null)
      ? '$customerCode · @$username'
      : '${role.label} · @$username';
  return showNexusBottomSheet<void>(
    hostContext,
    title: 'Change Password',
    subtitle: subtitle,
    child: _ChangePasswordForm(
      role: role,
      onSaved: (message) {
        if (hostContext.mounted) {
          showNexusToast(hostContext, message);
        }
      },
    ),
  );
}

class _ChangePasswordForm extends StatefulWidget {
  const _ChangePasswordForm({
    required this.role,
    required this.onSaved,
  });

  final NexusRole role;
  final ValueChanged<String> onSaved;

  @override
  State<_ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<_ChangePasswordForm> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _currentCtrl = TextEditingController();
  final TextEditingController _newCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _saving = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final controller = NexusScope.read(context);
    if (_saving ||
        (widget.role == NexusRole.customer && controller.isCustomerSuspended)) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final currentPassword = _currentCtrl.text;
    final newPassword = _newCtrl.text;

    setState(() => _saving = true);
    try {
      if (widget.role == NexusRole.customer) {
        await controller.changeCustomerPassword(
          currentPassword: currentPassword,
          newPassword: newPassword,
        );
      } else {
        await controller.changeStaffPassword(
          currentPassword: currentPassword,
          newPassword: newPassword,
        );
      }
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      widget.onSaved('Password updated successfully.');
    } on NexusApiException catch (e) {
      if (!mounted) return;
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      showNexusToast(
        context,
        'Unable to update password. Please try again.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = NexusScope.of(context);
    final isSuspended =
        widget.role == NexusRole.customer && controller.isCustomerSuspended;
    final formDisabled = _saving || isSuspended;
    final accent = widget.role.accent;

    return PopScope(
      canPop: !_saving,
      child: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isSuspended) ...[
                _buildCustomerSuspendedBanner(
                  detail:
                      'Your subscriber account is suspended. Password changes are disabled until an administrator reactivates your account.',
                ),
                const SizedBox(height: 12),
              ],
              BentoCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Current Password', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _currentCtrl,
                      enabled: !formDisabled,
                      obscureText: _obscureCurrent,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.password],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        hintText: 'Enter current password',
                        errorMaxLines: 3,
                        prefixIcon: const Icon(CupertinoIcons.lock, size: 17),
                        suffixIcon: IconButton(
                          tooltip: _obscureCurrent
                              ? 'Show current password'
                              : 'Hide current password',
                          icon: Icon(
                            _obscureCurrent
                                ? CupertinoIcons.eye
                                : CupertinoIcons.eye_slash,
                            size: 18,
                          ),
                          onPressed: formDisabled
                              ? null
                              : () => setState(
                                    () => _obscureCurrent = !_obscureCurrent,
                                  ),
                        ),
                      ),
                      validator: (v) {
                        final raw = v ?? '';
                        if (raw.trim().isEmpty) {
                          return 'Enter your current password';
                        }
                        if (raw.length > 128) {
                          return 'Current password must be 128 characters or fewer';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    Text('New Password', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _newCtrl,
                      enabled: !formDisabled,
                      obscureText: _obscureNew,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.newPassword],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        hintText: 'Enter new password',
                        errorMaxLines: 3,
                        prefixIcon:
                            const Icon(CupertinoIcons.lock_shield, size: 17),
                        suffixIcon: IconButton(
                          tooltip: _obscureNew
                              ? 'Show new password'
                              : 'Hide new password',
                          icon: Icon(
                            _obscureNew
                                ? CupertinoIcons.eye
                                : CupertinoIcons.eye_slash,
                            size: 18,
                          ),
                          onPressed: formDisabled
                              ? null
                              : () =>
                                  setState(() => _obscureNew = !_obscureNew),
                        ),
                      ),
                      validator: (v) {
                        final raw = v ?? '';
                        if (raw.trim().isEmpty) {
                          return 'Enter a new password';
                        }
                        if (raw.length < 12 || raw.length > 128) {
                          return 'New password must be 12–128 characters';
                        }
                        if (raw == _currentCtrl.text) {
                          return 'New password must be different from your current password';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '12–128 characters, different from your current password',
                      style: NexusTextStyles.caption(
                        color: NexusColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Confirm New Password',
                      style: NexusTextStyles.caption(),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _confirmCtrl,
                      enabled: !formDisabled,
                      obscureText: _obscureConfirm,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const [AutofillHints.newPassword],
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: 'Re-enter new password',
                        errorMaxLines: 3,
                        prefixIcon:
                            const Icon(CupertinoIcons.lock_shield, size: 17),
                        suffixIcon: IconButton(
                          tooltip: _obscureConfirm
                              ? 'Show confirm password'
                              : 'Hide confirm password',
                          icon: Icon(
                            _obscureConfirm
                                ? CupertinoIcons.eye
                                : CupertinoIcons.eye_slash,
                            size: 18,
                          ),
                          onPressed: formDisabled
                              ? null
                              : () => setState(
                                    () => _obscureConfirm = !_obscureConfirm,
                                  ),
                        ),
                      ),
                      validator: (v) {
                        final raw = v ?? '';
                        if (raw.isEmpty) {
                          return 'Confirm your new password';
                        }
                        if (raw != _newCtrl.text) {
                          return 'Passwords do not match';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              NexusPrimaryButton(
                label: _saving ? 'Updating...' : 'Update Password',
                color: accent,
                icon: CupertinoIcons.checkmark_alt,
                isLoading: _saving,
                onPressed: formDisabled ? null : _submit,
              ),
            ],
          ),
        ),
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
            maxLines: 2,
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
      borderRadius: BorderRadius.zero,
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
