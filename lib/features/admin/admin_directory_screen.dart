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
  String _tab = 'customers';
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;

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
    return RefreshIndicator(
      color: NexusColors.adminAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Directory',
            subtitle: 'Directory is read-only on Mobile',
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
            if (_customers.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.person_2,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: 'No customers found',
                subtitle: 'Registered subscribers will appear here.',
              )
            else
              BentoCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < _customers.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final c = _customers[i];
                          final isCorp = c.customerType == 'Corporate';
                          return Padding(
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
                          );
                        },
                      ),
                      if (i != _customers.length - 1)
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
            if (_staff.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.person_badge_plus,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: 'No staff accounts',
                subtitle: 'Employee portal accounts will appear here.',
              )
            else
              BentoCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < _staff.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final staff = _staff[i];
                          final (roleBg, roleFg) = _staffRoleColors(staff.role);
                          return Padding(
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
                          );
                        },
                      ),
                      if (i != _staff.length - 1)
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
