import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// Admin Directory for inspecting Customer & Staff accounts and managing customer portal logins.
class AdminDirectoryScreen extends StatefulWidget {
  const AdminDirectoryScreen({super.key});

  @override
  State<AdminDirectoryScreen> createState() => _AdminDirectoryScreenState();
}

class _AdminDirectoryScreenState extends State<AdminDirectoryScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  String _query = '';
  String _tab = 'customers';
  String _staffRoleFilter = 'All';
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;
  int _customerSearchSeq = 0;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;

  List<CustomerModel> _customers = const [];
  List<StaffAccountModel> _staff = const [];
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

      if (!controller.isAuthenticated || controller.role != NexusRole.admin) {
        Future.microtask(() {
          if (!mounted) return;
          _loadSeq++;
          setState(() {
            _customers = const [];
            _staff = const [];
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

  Future<void> _load() async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.admin) {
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
      final trimmedQuery = _query.trim();
      final results = await Future.wait([
        repo.listCustomers(query: trimmedQuery.isEmpty ? null : trimmedQuery),
        repo.listEmployees(),
        _cities.isEmpty ? repo.listCities() : Future.value(_cities),
      ]);
      if (!mounted || seq != _loadSeq) return;
      final staffList = (results[1] as List<StaffAccountModel>)
          .where((s) =>
              s.role.toLowerCase() != 'customer' && s.customerId == null)
          .toList();
      setState(() {
        _customers = results[0] as List<CustomerModel>;
        _staff = staffList;
        _cities = results[2] as List<CityModel>;
        _loading = false;
        _hasLoaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      final msg = e is NexusApiException
          ? e.message
          : 'Could not load directory. Please try again.';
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

  void _scheduleCustomerSearch(String rawQuery) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      _searchCustomersFromServer(rawQuery);
    });
  }

  Future<void> _searchCustomersFromServer(String rawQuery) async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.admin) {
      return;
    }
    final trimmed = rawQuery.trim();
    if (trimmed.length > 120) return;
    final seq = ++_customerSearchSeq;
    try {
      final results = await controller.repository.listCustomers(
        query: trimmed.isEmpty ? null : trimmed,
      );
      if (!mounted || seq != _customerSearchSeq) return;
      setState(() => _customers = results);
    } on NexusApiException catch (e) {
      if (!mounted || seq != _customerSearchSeq) return;
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      // Keep client-side filtered results if transient server lookup fails.
    }
  }

  bool _matchesStaffRole(StaffAccountModel staff, String filter) {
    if (filter == 'All') return true;
    final normalizedRole = staff.role.trim().toLowerCase().replaceAll('-', '');
    final normalizedFilter = filter.trim().toLowerCase().replaceAll('-', '');
    return normalizedRole == normalizedFilter;
  }

  String _formatStaffRole(String role) {
    final trimmed = role.trim();
    final lower = trimmed.toLowerCase();
    if (lower == 'techlead' || lower == 'tech-lead') return 'Tech Lead';
    return trimmed;
  }

  Widget _buildStaffRoleChips() {
    const roles = <String>[
      'All',
      'Admin',
      'Retail',
      'Technical',
      'Tech-Lead',
      'Billing',
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (var i = 0; i < roles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Builder(
              builder: (context) {
                final role = roles[i];
                final selected = _staffRoleFilter == role;
                final (bg, fg) = role == 'All'
                    ? (NexusColors.broadbandBg, NexusColors.adminAccent)
                    : _staffRoleColors(role);
                return Material(
                  color: selected ? bg : NexusColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      if (!selected) {
                        HapticFeedback.selectionClick();
                        setState(() => _staffRoleFilter = role);
                      }
                    },
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 7.5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: selected
                              ? fg.withValues(alpha: 0.28)
                              : NexusColors.borderSubtle,
                          width: 0.9,
                        ),
                      ),
                      child: Text(
                        role,
                        style: NexusTextStyles.caption(
                          color: selected ? fg : NexusColors.textSecondary,
                        ).copyWith(
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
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
          ? 'Reset password for @${credentials.username} (${credentials.customerCode})'
          : 'Created login @${credentials.username} for ${credentials.customerCode}',
    );
    await showPortalCredentialsSheet(
      context,
      credentials: credentials,
      accentColor: NexusColors.adminAccent,
    );
    await refreshFuture;
  }

  String _cityLabel(String code) {
    for (final c in _cities) {
      if (c.code == code) return c.name;
    }
    return code;
  }

  @override
  Widget build(BuildContext context) {
    final needle = _query.trim().toLowerCase();
    final filteredCustomers = needle.isEmpty
        ? _customers
        : _customers.where((c) {
            return c.name.toLowerCase().contains(needle) ||
                c.code.toLowerCase().contains(needle) ||
                c.phone.toLowerCase().contains(needle) ||
                c.email.toLowerCase().contains(needle) ||
                (c.portalUsername?.toLowerCase().contains(needle) ?? false) ||
                c.customerType.toLowerCase().contains(needle) ||
                _cityLabel(c.cityCode).toLowerCase().contains(needle) ||
                c.address.toLowerCase().contains(needle);
          }).toList();
    final filteredStaff = _staff.where((s) {
      if (!_matchesStaffRole(s, _staffRoleFilter)) return false;
      if (needle.isEmpty) return true;
      return s.displayName.toLowerCase().contains(needle) ||
          s.username.toLowerCase().contains(needle) ||
          s.role.toLowerCase().contains(needle) ||
          _formatStaffRole(s.role).toLowerCase().contains(needle) ||
          s.shopName.toLowerCase().contains(needle);
    }).toList();

    return RefreshIndicator(
      color: NexusColors.adminAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Directory',
            subtitle: 'Customers & staff accounts',
            role: NexusRole.admin,
          ),
          NexusSegmentedPill<String>(
            values: const ['customers', 'staff'],
            selected: _tab,
            accentColor: NexusColors.adminAccent,
            labelBuilder: (v) => v == 'customers'
                ? 'Customers (${_customers.length})'
                : 'Staff (${_staff.length})',
            onChanged: (v) {
              setState(() => _tab = v);
              if (v == 'customers') {
                _scheduleCustomerSearch(_query);
              }
            },
          ),
          const SizedBox(height: 10),
          BentoCard(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onChanged: (v) {
                setState(() => _query = v);
                if (_tab == 'customers') {
                  _scheduleCustomerSearch(v);
                }
              },
              decoration: InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: _tab == 'customers'
                    ? 'Search name, ID, email, phone, or city...'
                    : 'Search name, username, role, or store...',
                prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(
                          CupertinoIcons.clear_circled_solid,
                          size: 18,
                        ),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                          if (_tab == 'customers') {
                            _searchDebounce?.cancel();
                            _searchCustomersFromServer('');
                          }
                        },
                      )
                    : null,
              ),
            ),
          ),
          if (_tab == 'staff') ...[
            const SizedBox(height: 10),
            _buildStaffRoleChips(),
          ],
          const SizedBox(height: 14),
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load directory',
              message: _error!,
              onRetry: _load,
            )
          else if (_tab == 'customers') ...[
            if (filteredCustomers.isEmpty)
              BentoEmptyCard(
                icon: CupertinoIcons.person_2,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: needle.isEmpty
                    ? 'No customers found'
                    : 'No matching customers',
                subtitle: needle.isEmpty
                    ? 'Registered subscribers will appear here.'
                    : 'No customers match "${_query.trim()}".',
                action: needle.isNotEmpty
                    ? NexusSecondaryButton(
                        label: 'Clear Search',
                        compact: true,
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                          _searchDebounce?.cancel();
                          _searchCustomersFromServer('');
                        },
                      )
                    : null,
              )
            else
              BentoCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < filteredCustomers.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final c = filteredCustomers[i];
                          final isCorp = c.customerType == 'Corporate';
                          return InkWell(
                            onTap: () => _showCustomerDetailSheet(c),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: isCorp
                                          ? NexusColors.infoBg
                                          : NexusColors.surfaceMuted,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      isCorp
                                          ? CupertinoIcons.building_2_fill
                                          : CupertinoIcons.person_fill,
                                      size: 18,
                                      color: isCorp
                                          ? NexusColors.infoText
                                          : NexusColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          c.name,
                                          style: NexusTextStyles.cardTitle(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${c.code} · ${c.customerType} · ${_cityLabel(c.cityCode)}',
                                          style: NexusTextStyles.caption(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        if (c.portalUsername != null &&
                                            c.portalUsername!
                                                .trim()
                                                .isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          _PortalUsernameTag(
                                            username: c.portalUsername!.trim(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  StatusPill.forStatus(
                                    c.status.toUpperCase() == 'ACTIVE'
                                        ? 'ACTIVE'
                                        : 'SUSPENDED',
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      if (i != filteredCustomers.length - 1)
                        const Divider(
                          height: 1,
                          indent: 64,
                          endIndent: 16,
                        ),
                    ],
                  ],
                ),
              ),
          ] else ...[
            if (filteredStaff.isEmpty)
              BentoEmptyCard(
                icon: CupertinoIcons.person_badge_plus,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: (needle.isEmpty && _staffRoleFilter == 'All')
                    ? 'No staff accounts'
                    : 'No matching staff',
                subtitle: (needle.isEmpty && _staffRoleFilter == 'All')
                    ? 'Employee portal accounts will appear here.'
                    : 'No staff match the active search or role filter.',
                action: (needle.isNotEmpty || _staffRoleFilter != 'All')
                    ? NexusSecondaryButton(
                        label: 'Clear Filters',
                        compact: true,
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() {
                            _query = '';
                            _staffRoleFilter = 'All';
                          });
                        },
                      )
                    : null,
              )
            else
              BentoCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < filteredStaff.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final staff = filteredStaff[i];
                          final (roleBg, roleFg) = _staffRoleColors(staff.role);
                          return InkWell(
                            onTap: () => _showStaffDetailSheet(staff),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: roleBg,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      staff.displayName.trim().isEmpty
                                          ? '?'
                                          : staff.displayName
                                              .trim()[0]
                                              .toUpperCase(),
                                      style: NexusTextStyles.cardTitle(
                                        color: roleFg,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          staff.displayName,
                                          style: NexusTextStyles.cardTitle(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${staff.username} · ${_formatStaffRole(staff.role)} · ${staff.shopName}',
                                          style: NexusTextStyles.caption(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  StatusPill.forStatus(
                                    staff.active ? 'Active' : 'Deactivated',
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      if (i != filteredStaff.length - 1)
                        const Divider(
                          height: 1,
                          indent: 64,
                          endIndent: 16,
                        ),
                    ],
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  void _showCustomerDetailSheet(CustomerModel c) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: c.name,
      subtitle: '${c.code} · ${c.customerType}',
      child: _AdminCustomerDetailSheet(
        customer: c,
        cityLabel: _cityLabel(c.cityCode),
        onCredentialsIssued: (credentials) =>
            _handleIssuedCredentials(controller, credentials),
        onCustomerUpdated: (_) => _onMutated(),
      ),
    );
  }

  void _showStaffDetailSheet(StaffAccountModel staff) {
    final roleLabel = _formatStaffRole(staff.role);
    showNexusBottomSheet<void>(
      context,
      title: staff.displayName,
      subtitle: '$roleLabel · ${staff.username}',
      child: BentoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusPill.forStatus(staff.active ? 'Active' : 'Deactivated'),
            const Divider(height: 20),
            _DirectoryDetailLine('Username', staff.username),
            _DirectoryDetailLine('Role', roleLabel),
            _DirectoryDetailLine('Store / Unit', staff.shopName),
          ],
        ),
      ),
    );
  }

  (Color, Color) _staffRoleColors(String role) {
    switch (role.trim().toLowerCase()) {
      case 'admin':
        return (NexusColors.broadbandBg, NexusColors.adminAccent);
      case 'retail':
        return (NexusColors.warningBg, NexusColors.retailAccentText);
      case 'billing':
        return (NexusColors.neutralPurpleBg, NexusColors.billingAccent);
      case 'technical':
        return (NexusColors.landlineBg, NexusColors.technicalAccent);
      case 'techlead':
      case 'tech-lead':
        return (NexusColors.dialUpBg, NexusColors.techLeadAccent);
      default:
        return (NexusColors.surfaceMuted, NexusColors.textSecondary);
    }
  }
}

class _AdminCustomerDetailSheet extends StatefulWidget {
  const _AdminCustomerDetailSheet({
    required this.customer,
    required this.cityLabel,
    required this.onCredentialsIssued,
    required this.onCustomerUpdated,
  });

  final CustomerModel customer;
  final String cityLabel;
  final Future<void> Function(IssuedPortalCredentials credentials)
      onCredentialsIssued;
  final Future<void> Function(CustomerModel updated) onCustomerUpdated;

  @override
  State<_AdminCustomerDetailSheet> createState() =>
      _AdminCustomerDetailSheetState();
}

class _AdminCustomerDetailSheetState extends State<_AdminCustomerDetailSheet> {
  late CustomerModel _customer;
  bool _busy = false;
  bool _confirmingReset = false;
  bool _confirmingSuspend = false;

  @override
  void initState() {
    super.initState();
    _customer = widget.customer;
  }

  Future<void> _toggleCustomerStatus({required String nextStatus}) async {
    if (_busy) return;
    final repo = NexusScope.read(context).repository;
    final c = _customer;
    setState(() => _busy = true);
    try {
      final updated = await repo.updateCustomer(
        c.id,
        name: c.name,
        phone: c.phone,
        address: c.address,
        cityCode: c.cityCode,
        taxId: c.taxId,
        email: c.email.trim().isEmpty ? null : c.email.trim(),
        contactPerson: c.contactPerson,
        customerType: c.customerType,
        status: nextStatus,
      );
      if (!mounted) {
        await widget.onCustomerUpdated(updated);
        return;
      }
      setState(() {
        _customer = updated;
        _busy = false;
        _confirmingSuspend = false;
        _confirmingReset = false;
      });
      showNexusToast(
        context,
        nextStatus == 'SUSPENDED'
            ? 'Suspended customer ${updated.name} (${updated.code})'
            : 'Reactivated customer ${updated.name} (${updated.code})',
      );
      await widget.onCustomerUpdated(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _confirmingSuspend = false;
      });
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to update customer status. Please try again.',
        isError: true,
      );
    }
  }

  Future<void> _createLogin() async {
    if (_busy) return;
    final repo = NexusScope.read(context).repository;
    setState(() => _busy = true);
    try {
      final issued = await repo.provisionCustomerPortalLogin(_customer.id);
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onCredentialsIssued(
        IssuedPortalCredentials(
          customerCode: issued.customerCode,
          customerName: _customer.name,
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
      final reset = await repo.resetCustomerPortalPassword(_customer.id);
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onCredentialsIssued(
        IssuedPortalCredentials(
          customerCode: reset.customerCode,
          customerName: _customer.name,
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
            : 'Unable to reset customer password. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _customer;
    final isActive = c.status.toUpperCase() == 'ACTIVE';
    final username = c.portalUsername?.trim();
    final hasLogin = username != null && username.isNotEmpty;
    final isCustomPassword = c.portalPasswordChangedByUser;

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
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill.forStatus(isActive ? 'ACTIVE' : 'SUSPENDED'),
                    CopyableCodeBadge(rawCode: c.code),
                  ],
                ),
                const Divider(height: 20),
                _DirectoryDetailLine(
                  'Customer Type',
                  c.customerType.trim().isEmpty ? 'Standard' : c.customerType,
                ),
                _DirectoryDetailLine('Phone', c.phone),
                if (c.email.isNotEmpty) _DirectoryDetailLine('Email', c.email),
                _DirectoryDetailLine(
                  'City',
                  '${widget.cityLabel} (${c.cityCode})',
                ),
                _DirectoryDetailLine('Address', c.address),
                if (c.contactPerson != null && c.contactPerson!.isNotEmpty)
                  _DirectoryDetailLine('Contact', c.contactPerson!),
                if (c.taxId != null && c.taxId!.isNotEmpty)
                  _DirectoryDetailLine('Tax ID', c.taxId!),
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
                    Icon(
                      isActive
                          ? CupertinoIcons.shield_lefthalf_fill
                          : CupertinoIcons.exclamationmark_shield_fill,
                      size: 18,
                      color: isActive
                          ? NexusColors.adminAccent
                          : NexusColors.dangerText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Account Access',
                        style: NexusTextStyles.cardTitle(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (isActive) ...[
                  if (_confirmingSuspend)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: NexusColors.dangerBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color:
                              NexusColors.dangerText.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Suspend Customer Account?',
                            style: NexusTextStyles.bodyMedium(
                              color: NexusColors.dangerText,
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Suspending blocks profile edits, online payments, plan changes, and feedback until reactivated.',
                            style: NexusTextStyles.caption(
                              color: NexusColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          NexusPrimaryButton(
                            label: _busy
                                ? 'Suspending...'
                                : 'Confirm Suspend',
                            color: NexusColors.dangerText,
                            compact: true,
                            isLoading: _busy,
                            onPressed: _busy
                                ? null
                                : () => _toggleCustomerStatus(
                                      nextStatus: 'SUSPENDED',
                                    ),
                          ),
                          const SizedBox(height: 8),
                          NexusSecondaryButton(
                            label: 'Cancel',
                            compact: true,
                            onPressed: _busy
                                ? null
                                : () => setState(
                                      () => _confirmingSuspend = false,
                                    ),
                          ),
                        ],
                      ),
                    )
                  else
                    NexusSecondaryButton(
                      label: 'Suspend Customer',
                      icon: CupertinoIcons.pause_circle,
                      foregroundColor: NexusColors.dangerText,
                      compact: true,
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _confirmingSuspend = true;
                                _confirmingReset = false;
                              }),
                    ),
                ] else ...[
                  Text(
                    'This customer account is currently suspended in read-only mode.',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 10),
                  NexusPrimaryButton(
                    label: _busy
                        ? 'Reactivating...'
                        : 'Reactivate Customer',
                    color: NexusColors.adminAccent,
                    icon: CupertinoIcons.checkmark_shield_fill,
                    compact: true,
                    isLoading: _busy,
                    onPressed: _busy
                        ? null
                        : () => _toggleCustomerStatus(nextStatus: 'ACTIVE'),
                  ),
                ],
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
                      color: NexusColors.adminAccent,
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
                          color: isCustomPassword
                              ? NexusColors.successText
                              : NexusColors.warningText,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          isCustomPassword
                              ? 'Custom password'
                              : 'Temporary password',
                          style: NexusTextStyles.caption(
                            color: isCustomPassword
                                ? NexusColors.successText
                                : NexusColors.warningText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (isActive) ...[
                    const SizedBox(height: 12),
                    if (_confirmingReset)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isCustomPassword
                              ? NexusColors.dangerBg
                              : NexusColors.warningBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: (isCustomPassword
                                    ? NexusColors.dangerText
                                    : NexusColors.warningText)
                                .withValues(alpha: 0.28),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isCustomPassword
                                  ? 'Reset Custom Password?'
                                  : 'Reset Temporary Password?',
                              style: NexusTextStyles.bodyMedium(
                                color: isCustomPassword
                                    ? NexusColors.dangerText
                                    : NexusColors.warningText,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isCustomPassword
                                  ? 'This customer has already set a custom password. Resetting it will immediately replace their password, sign out all active sessions, and generate a new one-time temporary password.'
                                  : 'This generates a new one-time temporary password, stops the previous temporary password from working right away, and signs out any active sessions.',
                              style: NexusTextStyles.caption(
                                color: NexusColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            NexusPrimaryButton(
                              label: _busy
                                  ? 'Resetting Password...'
                                  : 'Confirm Password Reset',
                              color: isCustomPassword
                                  ? NexusColors.dangerText
                                  : NexusColors.adminAccent,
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
                        foregroundColor: isCustomPassword
                            ? NexusColors.dangerText
                            : NexusColors.adminAccent,
                        compact: true,
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                  _confirmingReset = true;
                                  _confirmingSuspend = false;
                                }),
                      ),
                  ],
                ] else ...[
                  Text('No login yet', style: NexusTextStyles.caption()),
                  if (isActive) ...[
                    const SizedBox(height: 10),
                    NexusPrimaryButton(
                      label: _busy ? 'Creating Login...' : 'Create Login',
                      color: NexusColors.adminAccent,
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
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

class _DirectoryDetailLine extends StatelessWidget {
  const _DirectoryDetailLine(this.label, this.value);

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
            width: 96,
            child: Text(label, style: NexusTextStyles.caption()),
          ),
          Expanded(child: Text(value, style: NexusTextStyles.bodyMedium())),
        ],
      ),
    );
  }
}
