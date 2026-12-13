import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';

/// Admin Read-Only Directory for inspecting Customer & Staff account states.
class AdminDirectoryScreen extends StatefulWidget {
  const AdminDirectoryScreen({super.key});

  @override
  State<AdminDirectoryScreen> createState() => _AdminDirectoryScreenState();
}

class _AdminDirectoryScreenState extends State<AdminDirectoryScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _tab = 'customers';
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;

  @override
  void dispose() {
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
      final results = await Future.wait([
        repo.listCustomers(),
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
                c.customerType.toLowerCase().contains(needle) ||
                _cityLabel(c.cityCode).toLowerCase().contains(needle) ||
                c.address.toLowerCase().contains(needle);
          }).toList();
    final filteredStaff = needle.isEmpty
        ? _staff
        : _staff.where((s) {
            return s.displayName.toLowerCase().contains(needle) ||
                s.username.toLowerCase().contains(needle) ||
                s.role.toLowerCase().contains(needle) ||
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
            onChanged: (v) => setState(() => _tab = v),
          ),
          const SizedBox(height: 10),
          BentoCard(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: _tab == 'customers'
                    ? 'Search name, ID, phone, or city...'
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
                        },
                      )
                    : null,
              ),
            ),
          ),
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
                title: needle.isEmpty
                    ? 'No staff accounts'
                    : 'No matching staff',
                subtitle: needle.isEmpty
                    ? 'Employee portal accounts will appear here.'
                    : 'No staff match "${_query.trim()}".',
                action: needle.isNotEmpty
                    ? NexusSecondaryButton(
                        label: 'Clear Search',
                        compact: true,
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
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
                                          '${staff.username} · ${staff.role} · ${staff.shopName}',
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
    showNexusBottomSheet<void>(
      context,
      title: c.name,
      subtitle: '${c.code} · ${c.customerType}',
      child: BentoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusPill.forStatus(
              c.status.toUpperCase() == 'ACTIVE' ? 'ACTIVE' : 'SUSPENDED',
            ),
            const Divider(height: 20),
            _DirectoryDetailLine('Phone', c.phone),
            if (c.email.isNotEmpty) _DirectoryDetailLine('Email', c.email),
            _DirectoryDetailLine(
              'City',
              '${_cityLabel(c.cityCode)} (${c.cityCode})',
            ),
            _DirectoryDetailLine('Address', c.address),
            if (c.contactPerson != null && c.contactPerson!.isNotEmpty)
              _DirectoryDetailLine('Contact', c.contactPerson!),
            if (c.taxId != null && c.taxId!.isNotEmpty)
              _DirectoryDetailLine('Tax ID', c.taxId!),
          ],
        ),
      ),
    );
  }

  void _showStaffDetailSheet(StaffAccountModel staff) {
    showNexusBottomSheet<void>(
      context,
      title: staff.displayName,
      subtitle: '${staff.role} · ${staff.username}',
      child: BentoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusPill.forStatus(staff.active ? 'Active' : 'Deactivated'),
            const Divider(height: 20),
            _DirectoryDetailLine('Username', staff.username),
            _DirectoryDetailLine('Role', staff.role),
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
