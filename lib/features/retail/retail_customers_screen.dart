import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/portal_credentials_sheet.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';

/// Retail Customer Directory with live search, portal login provisioning, and Edit Customer modal.
class RetailCustomersScreen extends StatefulWidget {
  const RetailCustomersScreen({super.key});

  @override
  State<RetailCustomersScreen> createState() => _RetailCustomersScreenState();
}

class _RetailCustomersScreenState extends State<RetailCustomersScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  String _query = '';
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;

  List<CustomerModel> _customers = const [];
  List<CityModel> _cities = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = NexusScope.of(context);
    final username = controller.session.username;
    final version = controller.dataVersion;
    if (!_initialized ||
        username != _lastUsername ||
        version != _lastDataVersion) {
      final userChanged = !_initialized || username != _lastUsername;
      _initialized = true;
      _lastUsername = username;
      _lastDataVersion = version;

      if (!controller.isAuthenticated || controller.role != NexusRole.retail) {
        Future.microtask(() {
          if (!mounted) return;
          _loadSeq++;
          setState(() {
            _customers = const [];
            _loading = false;
            _hasLoaded = false;
            _error = null;
          });
        });
      } else {
        Future.microtask(() {
          if (!mounted) return;
          if (userChanged) {
            _hasLoaded = false;
            _error = null;
          }
          _load();
        });
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.retail) {
      return;
    }
    final seq = ++_loadSeq;
    final repo = controller.repository;
    if (!_hasLoaded) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        repo.listCustomers(query: _query.trim().isEmpty ? null : _query.trim()),
        _cities.isEmpty ? repo.listCities() : Future.value(_cities),
      ]);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _customers = results[0] as List<CustomerModel>;
        _cities = results[1] as List<CityModel>;
        _loading = false;
        _hasLoaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      final msg = e is NexusApiException
          ? e.message
          : 'Could not load customers. Please try again.';
      if (_hasLoaded) {
        setState(() => _loading = false);
        showNexusToast(context, msg, isError: true);
      } else {
        setState(() {
          _loading = false;
          _error = msg;
        });
      }
    }
  }

  Future<void> _onMutated() async {
    final controller = NexusScope.read(context);
    controller.notifyDataChanged();
    _lastDataVersion = controller.dataVersion;
    await _load();
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), _load);
  }

  String _cityLabel(String code) {
    for (final c in _cities) {
      if (c.code == code) return c.name;
    }
    return code;
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: NexusColors.retailAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Customers',
            subtitle: 'Subscriber directory & portal logins',
            role: NexusRole.retail,
          ),
          BentoCard(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: TextField(
              controller: _searchCtrl,
              maxLength: 120,
              onChanged: _onSearchChanged,
              onSubmitted: (_) {
                _debounce?.cancel();
                _load();
              },
              decoration: InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: 'Search customer ID, name, phone...',
                prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(CupertinoIcons.clear_circled_solid,
                            size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                          _debounce?.cancel();
                          _load();
                        },
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load customers',
              message: _error!,
              onRetry: _load,
            )
          else if (_customers.isEmpty)
            BentoEmptyCard(
              icon: CupertinoIcons.person_2,
              iconColor: NexusColors.retailAccentText,
              iconBackground: NexusColors.warningBg,
              title: _query.trim().isEmpty
                  ? 'No customers yet'
                  : 'No matching customers',
              subtitle: _query.trim().isEmpty
                  ? 'New customers are created automatically when placing a service order.'
                  : 'No customers match "${_query.trim()}".',
              action: _query.trim().isNotEmpty
                  ? NexusSecondaryButton(
                      label: 'Clear Search',
                      compact: true,
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                        _debounce?.cancel();
                        _load();
                      },
                    )
                  : NexusPrimaryButton(
                      label: 'Create Service Order',
                      compact: true,
                      color: NexusColors.retailAccent,
                      onPressed: () => context.go('/retail/orders'),
                    ),
            )
          else
            for (final customer in _customers) ...[
              BentoCard(
                onTap: () => _showCustomerDetail(customer),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BentoHeaderRow(
                      badges: [
                        CopyableCodeBadge(rawCode: customer.code),
                        StatusPill.forStatus(customer.status),
                        if (customer.portalUsername != null &&
                            customer.portalUsername!.trim().isNotEmpty)
                          _PortalUsernameTag(
                            username: customer.portalUsername!.trim(),
                          ),
                      ],
                      trailing: const BentoChevronCircle(),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: customer.customerType != 'Individual'
                                ? NexusColors.infoBg
                                : NexusColors.warningBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            customer.customerType != 'Individual'
                                ? CupertinoIcons.building_2_fill
                                : CupertinoIcons.person_fill,
                            size: 18,
                            color: customer.customerType != 'Individual'
                                ? NexusColors.infoText
                                : NexusColors.retailAccentText,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                customer.name,
                                style: NexusTextStyles.cardTitle(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                customer.phone,
                                style: NexusTextStyles.monoCode(
                                  fontSize: 12.5,
                                  color: NexusColors.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${customer.customerType} · ${_cityLabel(customer.cityCode)} · ${customer.address}',
                                style: NexusTextStyles.caption(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  Future<void> _handleIssuedCredentials(
    NexusSessionController controller,
    IssuedPortalCredentials credentials,
  ) async {
    if (!mounted) {
      controller.notifyDataChanged();
      return;
    }
    final refreshFuture = _onMutated();
    showNexusToast(
      context,
      credentials.isReset
          ? 'Issued new temporary password for @${credentials.username}'
          : 'Created login @${credentials.username} for ${credentials.customerCode}',
    );
    await showPortalCredentialsSheet(
      context,
      credentials: credentials,
      accentColor: NexusColors.retailAccent,
    );
    await refreshFuture;
  }

  void _showCustomerDetail(CustomerModel c) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: c.name,
      subtitle: '${c.code} · ${c.customerType}',
      child: _RetailCustomerDetailSheet(
        customer: c,
        cityLabel: _cityLabel(c.cityCode),
        onEdit: () {
          if (!mounted) return;
          _showEditCustomerSheet(c);
        },
        onCredentialsIssued: (credentials) =>
            _handleIssuedCredentials(controller, credentials),
      ),
    );
  }

  void _showEditCustomerSheet(CustomerModel c) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Edit ${c.code}',
      subtitle: c.name,
      child: _CustomerFormSheet(
        existing: c,
        cities: _cities,
        onSaved: (updated) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(context, 'Updated customer ${updated.code}');
          await _onMutated();
        },
      ),
    );
  }
}

class _CustomerFormSheet extends StatefulWidget {
  const _CustomerFormSheet({
    required this.existing,
    required this.cities,
    required this.onSaved,
  });

  final CustomerModel existing;
  final List<CityModel> cities;
  final Future<void> Function(CustomerModel customer) onSaved;

  @override
  State<_CustomerFormSheet> createState() => _CustomerFormSheetState();
}

class _CustomerFormSheetState extends State<_CustomerFormSheet> {
  static final _phoneRegex = RegExp(r'^\+?[0-9]{7,15}$');
  static final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static const List<String> _canonicalCustomerTypes = [
    'Individual',
    'Corporate',
    'Enterprise',
    'Government',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _taxCtrl;
  late final TextEditingController _contactCtrl;

  late final List<CityModel> _cityOptions;
  late String _city;
  late final List<String> _typeOptions;
  late String _type;
  late String _status;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameCtrl = TextEditingController(text: existing.name);
    _phoneCtrl = TextEditingController(text: existing.phone);
    _addressCtrl = TextEditingController(text: existing.address);
    _emailCtrl = TextEditingController(text: existing.email);
    _taxCtrl = TextEditingController(text: existing.taxId ?? '');
    _contactCtrl = TextEditingController(text: existing.contactPerson ?? '');

    final cities = List<CityModel>.of(widget.cities);
    if (existing.cityCode.isNotEmpty &&
        !cities.any((c) => c.code == existing.cityCode)) {
      cities.add(CityModel(code: existing.cityCode, name: existing.cityCode));
    }
    _cityOptions = cities;
    _city = existing.cityCode.isNotEmpty
        ? existing.cityCode
        : (_cityOptions.isNotEmpty ? _cityOptions.first.code : '');

    final rawType = existing.customerType.trim();
    final matchedType = _canonicalCustomerTypes.firstWhere(
      (t) => t.toLowerCase() == rawType.toLowerCase(),
      orElse: () => rawType.isEmpty ? 'Individual' : rawType,
    );
    _typeOptions = [
      ..._canonicalCustomerTypes,
      if (!_canonicalCustomerTypes.contains(matchedType)) matchedType,
    ];
    _type = matchedType;
    _status = existing.status.toUpperCase() == 'SUSPENDED'
        ? 'SUSPENDED'
        : 'ACTIVE';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _emailCtrl.dispose();
    _taxCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_city.isEmpty) {
      showNexusToast(
        context,
        'Select a territory city before saving.',
        isError: true,
      );
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final controller = NexusScope.read(context);
    final repo = controller.repository;

    setState(() => _saving = true);
    try {
      final saved = await repo.updateCustomer(
        widget.existing.id,
        name: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        cityCode: _city,
        email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
        taxId: _taxCtrl.text.trim().isNotEmpty ? _taxCtrl.text.trim() : null,
        contactPerson: _contactCtrl.text.trim().isNotEmpty
            ? _contactCtrl.text.trim()
            : null,
        customerType: _type,
        status: _status,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onSaved(saved);
    } on NexusApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      final msg = e.message.trim().isNotEmpty
          ? e.message
          : (e.statusCode == 409
              ? 'Phone number is already registered to another Individual customer.'
              : 'Unable to save customer. Please check inputs.');
      showNexusToast(context, msg, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showNexusToast(
        context,
        'Unable to save customer. Please check inputs.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Customer Type', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: _type,
                    isExpanded: true,
                    icon: const Icon(
                      CupertinoIcons.chevron_up_chevron_down,
                      size: 15,
                      color: NexusColors.textSecondary,
                    ),
                    dropdownColor: NexusColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    items: [
                      for (final t in _typeOptions)
                        DropdownMenuItem(
                          value: t,
                          child: Text(t, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (v) {
                            if (v != null) setState(() => _type = v);
                          },
                  ),
                  const SizedBox(height: 10),
                  NexusSegmentedPill<String>(
                    values: const ['ACTIVE', 'SUSPENDED'],
                    selected: _status,
                    accentColor: _status == 'ACTIVE'
                        ? NexusColors.successText
                        : NexusColors.dangerText,
                    labelBuilder: (s) =>
                        s == 'ACTIVE' ? 'Active' : 'Suspended',
                    onChanged: (s) {
                      if (_saving) return;
                      setState(() => _status = s);
                    },
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Suspended customers cannot place new service orders.',
                    style: NexusTextStyles.caption(
                      color: _status == 'SUSPENDED'
                          ? NexusColors.warningText
                          : NexusColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('Subscriber Name', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _nameCtrl,
                    enabled: !_saving,
                    maxLength: 120,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: 'Full name or company',
                      counterText: '',
                    ),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return 'Subscriber name is required';
                      if (trimmed.length > 120) {
                        return 'Max 120 characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  Text('Phone', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _phoneCtrl,
                    enabled: !_saving,
                    maxLength: 32,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: '+8490...',
                      counterText: '',
                    ),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (!_phoneRegex.hasMatch(trimmed)) {
                        return 'Enter 7–15 digits (optional leading +)';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Must be unique for Individual customers.',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 10),
                  Text('Territory City', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  if (_cityOptions.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: NexusColors.warningBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'No territory cities available.',
                        style: NexusTextStyles.caption(
                          color: NexusColors.warningText,
                        ),
                      ),
                    )
                  else
                    DropdownButtonFormField<String>(
                      initialValue: _city,
                      isExpanded: true,
                      icon: const Icon(
                        CupertinoIcons.chevron_up_chevron_down,
                        size: 15,
                        color: NexusColors.textSecondary,
                      ),
                      dropdownColor: NexusColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      items: [
                        for (final c in _cityOptions)
                          DropdownMenuItem(
                            value: c.code,
                            child: Text(
                              '${c.code} · ${c.name}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (v) {
                              if (v != null) setState(() => _city = v);
                            },
                    ),
                  const SizedBox(height: 10),
                  Text('Address', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _addressCtrl,
                    enabled: !_saving,
                    maxLength: 240,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: 'Street, Ward, District',
                      counterText: '',
                    ),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) {
                        return 'Installation address is required';
                      }
                      if (trimmed.length > 240) {
                        return 'Max 240 characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  Text('Email (Optional)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _emailCtrl,
                    enabled: !_saving,
                    maxLength: 160,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: 'subscriber@example.com',
                      counterText: '',
                    ),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.length > 160) {
                        return 'Max 160 characters';
                      }
                      if (trimmed.isNotEmpty &&
                          !_emailRegex.hasMatch(trimmed)) {
                        return 'Enter a valid email address';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  Text('Contact Person (Optional)',
                      style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _contactCtrl,
                    enabled: !_saving,
                    maxLength: 120,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: 'Primary representative',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('Tax ID (Optional)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _taxCtrl,
                    enabled: !_saving,
                    maxLength: 32,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText: 'Enterprise tax registration',
                      counterText: '',
                    ),
                    onFieldSubmitted: (_) => _submit(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _saving ? 'Saving...' : 'Save Changes',
              color: NexusColors.retailAccent,
              isLoading: _saving,
              onPressed: _saving ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _RetailCustomerDetailSheet extends StatefulWidget {
  const _RetailCustomerDetailSheet({
    required this.customer,
    required this.cityLabel,
    required this.onEdit,
    required this.onCredentialsIssued,
  });

  final CustomerModel customer;
  final String cityLabel;
  final VoidCallback onEdit;
  final Future<void> Function(IssuedPortalCredentials credentials)
      onCredentialsIssued;

  @override
  State<_RetailCustomerDetailSheet> createState() =>
      _RetailCustomerDetailSheetState();
}

class _RetailCustomerDetailSheetState
    extends State<_RetailCustomerDetailSheet> {
  bool _busy = false;
  bool _confirmingReset = false;

  Future<void> _createLogin() async {
    if (_busy) return;
    final repo = NexusScope.read(context).repository;
    setState(() => _busy = true);
    try {
      final issued = await repo.provisionCustomerPortalLogin(widget.customer.id);
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onCredentialsIssued(
        IssuedPortalCredentials(
          customerCode: issued.customerCode,
          customerName: widget.customer.name,
          username: issued.username,
          temporaryPassword: issued.temporaryPassword,
          isReset: false,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to create customer login. Please try again.',
        isError: true,
      );
    }
  }

  Future<void> _resetPassword() async {
    if (_busy) return;
    final repo = NexusScope.read(context).repository;
    setState(() => _busy = true);
    try {
      final reset = await repo.resetCustomerPortalPassword(widget.customer.id);
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onCredentialsIssued(
        IssuedPortalCredentials(
          customerCode: reset.customerCode,
          customerName: widget.customer.name,
          username: reset.username,
          temporaryPassword: reset.temporaryPassword,
          isReset: true,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _confirmingReset = false;
      });
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to reset temporary password. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.customer;
    final isActive = c.status.toUpperCase() == 'ACTIVE';
    final username = c.portalUsername?.trim();
    final hasLogin = username != null && username.isNotEmpty;
    final showCreateLogin = isActive && !hasLogin;

    return PopScope(
      canPop: !_busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    CopyableCodeBadge(rawCode: c.code),
                    StatusPill.forStatus(c.status),
                  ],
                ),
                const Divider(height: 20),
                _Line('Phone', c.phone),
                if (c.email.isNotEmpty) _Line('Email', c.email),
                _Line('City', '${widget.cityLabel} (${c.cityCode})'),
                _Line('Address', c.address),
                if (c.contactPerson != null && c.contactPerson!.isNotEmpty)
                  _Line('Contact', c.contactPerson!),
                if (c.taxId != null && c.taxId!.isNotEmpty)
                  _Line('Tax ID', c.taxId!),
              ],
            ),
          ),
          const SizedBox(height: 12),
          BentoCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      CupertinoIcons.person_crop_circle_badge_checkmark,
                      size: 18,
                      color: NexusColors.retailAccentText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Customer Login',
                        style: NexusTextStyles.cardTitle(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (hasLogin) ...[
                  CopyableCodeBadge(
                    rawCode: username,
                    displayCode: '@$username',
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: c.portalPasswordChangedByUser
                              ? NexusColors.successText
                              : NexusColors.warningText,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          c.portalPasswordChangedByUser
                              ? 'Custom password'
                              : 'Temporary password',
                          style: NexusTextStyles.caption(
                            color: c.portalPasswordChangedByUser
                                ? NexusColors.successText
                                : NexusColors.warningText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isActive && !c.portalPasswordChangedByUser) ...[
                    const SizedBox(height: 12),
                    if (_confirmingReset)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: NexusColors.warningBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color:
                                NexusColors.warningText.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Reset Temporary Password?',
                              style: NexusTextStyles.bodyMedium(
                                color: NexusColors.warningText,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'The previous temporary password stops working immediately and active sessions will be signed out.',
                              style: NexusTextStyles.caption(
                                color: NexusColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            NexusPrimaryButton(
                              label: _busy
                                  ? 'Resetting Password...'
                                  : 'Confirm Password Reset',
                              color: NexusColors.retailAccent,
                              compact: true,
                              isLoading: _busy,
                              onPressed: _busy ? null : _resetPassword,
                            ),
                            const SizedBox(height: 8),
                            NexusSecondaryButton(
                              label: 'Cancel',
                              compact: true,
                              onPressed: _busy
                                  ? null
                                  : () =>
                                      setState(() => _confirmingReset = false),
                            ),
                          ],
                        ),
                      )
                    else
                      NexusSecondaryButton(
                        label: 'Reset Password',
                        icon: CupertinoIcons.refresh,
                        foregroundColor: NexusColors.retailAccentText,
                        compact: true,
                        onPressed: _busy
                            ? null
                            : () => setState(() => _confirmingReset = true),
                      ),
                  ] else if (isActive && c.portalPasswordChangedByUser) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Customer set their own password. Only Admin can reset it.',
                      style: NexusTextStyles.caption(),
                    ),
                  ],
                ] else ...[
                  Text('No login yet', style: NexusTextStyles.caption()),
                  if (showCreateLogin) ...[
                    const SizedBox(height: 10),
                    NexusPrimaryButton(
                      label: _busy ? 'Creating Login...' : 'Create Login',
                      color: NexusColors.retailAccent,
                      icon: CupertinoIcons.person_badge_plus,
                      compact: true,
                      isLoading: _busy,
                      onPressed: _busy ? null : _createLogin,
                    ),
                  ] else ...[
                    const SizedBox(height: 4),
                    Text(
                      'Reactivate this customer to create a login.',
                      style: NexusTextStyles.caption(),
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (showCreateLogin)
            NexusSecondaryButton(
              label: 'Edit Customer',
              foregroundColor: NexusColors.retailAccentText,
              icon: CupertinoIcons.pencil,
              onPressed: _busy
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onEdit();
                    },
            )
          else
            NexusPrimaryButton(
              label: 'Edit Customer',
              color: NexusColors.retailAccent,
              icon: CupertinoIcons.pencil,
              onPressed: _busy
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onEdit();
                    },
            ),
        ],
      ),
    );
  }
}

class _PortalUsernameTag extends StatelessWidget {
  const _PortalUsernameTag({required this.username});

  final String username;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: NexusColors.infoBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: NexusColors.infoText.withValues(alpha: 0.16),
          width: 0.75,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            CupertinoIcons.person_crop_circle,
            size: 12,
            color: NexusColors.infoText,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              '@$username',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: NexusTextStyles.monoCode(
                fontSize: 11.5,
                color: NexusColors.infoText,
              ),
            ),
          ),
        ],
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
          SizedBox(
              width: 82, child: Text(label, style: NexusTextStyles.caption())),
          Expanded(child: Text(value, style: NexusTextStyles.bodyMedium())),
        ],
      ),
    );
  }
}
