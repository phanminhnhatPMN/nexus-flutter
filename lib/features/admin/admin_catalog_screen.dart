import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';

/// Admin Catalog screen for Hardware Stock, Service Plans, Plan Changes, & Lifecycle Requests.
class AdminCatalogScreen extends StatefulWidget {
  const AdminCatalogScreen({super.key});

  @override
  State<AdminCatalogScreen> createState() => _AdminCatalogScreenState();
}

class _AdminCatalogScreenState extends State<AdminCatalogScreen> {
  String _tab = 'catalog';
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;

  final _planSearchCtrl = TextEditingController();
  String _planQuery = '';
  ServiceType? _planTypeFilter;
  String _planChangeStatusFilter = 'All';
  String _lifecycleStatusFilter = 'All';

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;
  String? _lastQueryTab;

  List<EquipmentModel> _equipment = const [];
  List<EquipmentDemandModel> _demand = const [];
  List<ServicePlanModel> _plans = const [];
  List<PlanChangeRequestModel> _planChanges = const [];
  List<ConnectionLifecycleRequestModel> _lifecycleRequests = const [];

  @override
  void dispose() {
    _planSearchCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final queryTab = GoRouterState.of(context).uri.queryParameters['tab'];
    if (queryTab != _lastQueryTab) {
      _lastQueryTab = queryTab;
      final normalizedTab = switch (queryTab?.trim().toLowerCase()) {
        'lifecycle' || 'lifecycle-requests' => 'lifecycle',
        'plan-changes' => 'plan-changes',
        'catalog' || 'plans' || 'equipment' => 'catalog',
        _ => null,
      };
      if (normalizedTab != null) {
        _tab = normalizedTab;
      }
    }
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
            _equipment = const [];
            _demand = const [];
            _plans = const [];
            _planChanges = const [];
            _lifecycleRequests = const [];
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
        repo.listEquipmentStock(),
        repo.listEquipmentDemand(),
        repo.listPlans(),
        repo.listPlanChanges(),
        repo.listLifecycleRequests(),
      ]);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _equipment = results[0] as List<EquipmentModel>;
        _demand = results[1] as List<EquipmentDemandModel>;
        _plans = results[2] as List<ServicePlanModel>;
        _planChanges = results[3] as List<PlanChangeRequestModel>;
        _lifecycleRequests =
            results[4] as List<ConnectionLifecycleRequestModel>;
        _loading = false;
        _hasLoaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      final msg = e is NexusApiException
          ? e.message
          : 'Could not load catalog. Please try again.';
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

  ServicePlanModel? _planById(int? planId) {
    if (planId == null) return null;
    for (final plan in _plans) {
      if (plan.id == planId) return plan;
    }
    return null;
  }

  bool _isAppliedPlanChange(PlanChangeRequestModel req) =>
      req.status == 'Approved' &&
      req.currentPlanId != null &&
      req.targetPlanId != null &&
      req.currentPlanId == req.targetPlanId;

  String _planChangeHeadline(PlanChangeRequestModel req) =>
      _isAppliedPlanChange(req)
          ? 'Applied: ${req.targetPlanName}'
          : '${req.currentPlanName} → ${req.targetPlanName}';

  String? _planChangePriceSummary(PlanChangeRequestModel req) {
    final currPrice = req.currentPlanPrice;
    final targetPrice = req.targetPlanPrice;
    if (currPrice == null && targetPrice == null) return null;
    final currSuffix =
        formatPlanCycleSuffix(_planById(req.currentPlanId)?.validityMonths);
    final targetSuffix =
        formatPlanCycleSuffix(_planById(req.targetPlanId)?.validityMonths);
    if (_isAppliedPlanChange(req)) {
      final applied = targetPrice ?? currPrice;
      return applied != null ? '${formatUsd(applied)}$targetSuffix' : null;
    }
    if (currPrice != null && targetPrice != null) {
      return '${formatUsd(currPrice)}$currSuffix → ${formatUsd(targetPrice)}$targetSuffix';
    }
    if (targetPrice != null) {
      return 'Target: ${formatUsd(targetPrice)}$targetSuffix';
    }
    return 'Current: ${formatUsd(currPrice!)}$currSuffix';
  }

  (Color fg, Color bg) _statusChipPalette(String status) => switch (status) {
        'Pending' => (NexusColors.warningText, NexusColors.warningBg),
        'Approved' => (NexusColors.successText, NexusColors.successBg),
        'Rejected' => (NexusColors.dangerText, NexusColors.dangerBg),
        _ => (NexusColors.adminAccent, NexusColors.broadbandBg),
      };

  (Color fg, Color bg) _serviceChipPalette(ServiceType? type) => switch (type) {
        ServiceType.broadband => (
            NexusColors.broadbandText,
            NexusColors.broadbandBg,
          ),
        ServiceType.dialUp => (NexusColors.dialUpText, NexusColors.dialUpBg),
        ServiceType.landline => (
            NexusColors.landlineText,
            NexusColors.landlineBg,
          ),
        null => (NexusColors.adminAccent, NexusColors.broadbandBg),
      };

  Widget _buildFilterChipBar<T>({
    required List<T> values,
    required T selected,
    required String Function(T) labelBuilder,
    required (Color fg, Color bg) Function(T) paletteBuilder,
    required ValueChanged<T> onSelected,
  }) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Builder(
              builder: (context) {
                final val = values[i];
                final isSelected = val == selected;
                final (fg, bg) = paletteBuilder(val);
                return Material(
                  color: isSelected ? bg : NexusColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      if (!isSelected) {
                        HapticFeedback.selectionClick();
                        onSelected(val);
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
                          color: isSelected
                              ? fg.withValues(alpha: 0.28)
                              : NexusColors.borderSubtle,
                          width: 0.9,
                        ),
                      ),
                      child: Text(
                        labelBuilder(val),
                        style: NexusTextStyles.caption(
                          color: isSelected ? fg : NexusColors.textSecondary,
                        ).copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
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

  @override
  Widget build(BuildContext context) {
    final demandById = {for (final d in _demand) d.productId: d};
    final planNeedle = _planQuery.trim().toLowerCase();
    final filteredPlans = _plans.where((plan) {
      if (_planTypeFilter != null && plan.type != _planTypeFilter) {
        return false;
      }
      if (planNeedle.isEmpty) return true;
      return plan.name.toLowerCase().contains(planNeedle) ||
          plan.description.toLowerCase().contains(planNeedle) ||
          plan.type.label.toLowerCase().contains(planNeedle) ||
          plan.validityLabel.toLowerCase().contains(planNeedle);
    }).toList();
    final filteredPlanChanges = _planChangeStatusFilter == 'All'
        ? _planChanges
        : _planChanges
            .where((r) => r.status == _planChangeStatusFilter)
            .toList();
    final filteredLifecycle = _lifecycleStatusFilter == 'All'
        ? _lifecycleRequests
        : _lifecycleRequests
            .where((r) => r.status == _lifecycleStatusFilter)
            .toList();

    return RefreshIndicator(
      color: NexusColors.adminAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Catalog',
            subtitle: 'Plans, stock, plan changes & lifecycle',
            role: NexusRole.admin,
          ),
          NexusSegmentedPill<String>(
            values: const ['catalog', 'plan-changes', 'lifecycle'],
            selected: _tab,
            accentColor: NexusColors.adminAccent,
            labelBuilder: (v) => switch (v) {
              'catalog' => 'Plans & Stock',
              'plan-changes' => 'Plan Changes (${_planChanges.length})',
              'lifecycle' => 'Lifecycle (${_lifecycleRequests.length})',
              _ => v,
            },
            onChanged: (v) {
              setState(() {
                _tab = v;
                _lastQueryTab = v;
              });
              context.go('/admin/catalog?tab=$v');
            },
          ),
          const SizedBox(height: 14),
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load catalog',
              message: _error!,
              onRetry: _load,
            )
          else if (_tab == 'catalog') ...[
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text('HARDWARE STOCK LEVELS',
                  style: NexusTextStyles.eyebrow()),
            ),
            if (_equipment.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.cube_box,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: 'No hardware records',
                subtitle: 'No hardware stock records found.',
              )
            else
              for (final item in _equipment) ...[
                Builder(
                  builder: (context) {
                    final d = demandById[item.id];
                    final hasShortage = item.active && (d?.shortage ?? 0) > 0;
                    final showLowStock = item.active && item.isLowStock;
                    final committed =
                        d?.committedQuantity ?? item.pendingAllocations;
                    final activeDeployed = item.allocatedCount;
                    final incomingPo = d?.incomingPurchaseOrderQty ?? 0;
                    final maxCapacity = math.max(
                      30,
                      math.max(item.quantityInStock, committed + 5),
                    );
                    final stockColor = !item.active
                        ? NexusColors.neutralGrayText
                        : (showLowStock || hasShortage)
                            ? NexusColors.dangerText
                            : NexusColors.successText;

                    return BentoCard(
                      padding: const EdgeInsets.all(14),
                      onTap: () => _showEquipmentDetailSheet(item, d),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BentoHeaderRow(
                            badges: [
                              if (!item.active)
                                const StatusPill(
                                  label: 'Inactive',
                                  textColor: NexusColors.neutralGrayText,
                                  backgroundColor: NexusColors.neutralGrayBg,
                                )
                              else if (!showLowStock && !hasShortage)
                                StatusPill.forStatus('Active'),
                              if (showLowStock && !hasShortage)
                                StatusPill.forStatus('Low Stock'),
                              if (hasShortage)
                                StatusPill(
                                  label:
                                      'Short ${d!.shortage} · Need ${d.committedQuantity}',
                                  textColor: NexusColors.dangerText,
                                  backgroundColor: NexusColors.dangerBg,
                                  showDot: true,
                                ),
                            ],
                            trailing: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${item.quantityInStock}',
                                  style: NexusTextStyles.monoCode(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: stockColor,
                                  ),
                                ),
                                Text(
                                  'in stock',
                                  style: NexusTextStyles.caption(
                                    color: NexusColors.textTertiary,
                                  ).copyWith(fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(item.name, style: NexusTextStyles.cardTitle()),
                          const SizedBox(height: 6),
                          _CatalogDetailRow('Committed', '$committed units'),
                          _CatalogDetailRow(
                            'Active Deployed',
                            '$activeDeployed units',
                          ),
                          if (incomingPo > 0)
                            _CatalogDetailRow('Incoming PO', '$incomingPo units'),
                          _CatalogDetailRow(
                            'Replacement',
                            formatUsd(item.replacementPrice),
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: item.quantityInStock == 0
                                  ? 0.0
                                  : (item.quantityInStock / maxCapacity)
                                      .clamp(0.06, 1.0),
                              minHeight: 7,
                              backgroundColor: NexusColors.surfaceMuted,
                              color: !item.active
                                  ? NexusColors.neutralGrayText
                                  : (showLowStock || hasShortage)
                                      ? NexusColors.dangerText
                                      : NexusColors.adminAccent,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                filteredPlans.length == _plans.length
                    ? 'SERVICE PLANS (${_plans.length})'
                    : 'SERVICE PLANS (${filteredPlans.length} of ${_plans.length})',
                style: NexusTextStyles.eyebrow(),
              ),
            ),
            if (_plans.isNotEmpty) ...[
              _buildFilterChipBar<ServiceType?>(
                values: const [
                  null,
                  ServiceType.broadband,
                  ServiceType.dialUp,
                  ServiceType.landline,
                ],
                selected: _planTypeFilter,
                labelBuilder: (t) => t?.label ?? 'All',
                paletteBuilder: _serviceChipPalette,
                onSelected: (t) => setState(() => _planTypeFilter = t),
              ),
              const SizedBox(height: 10),
              BentoCard(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                child: TextField(
                  controller: _planSearchCtrl,
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => setState(() => _planQuery = v),
                  decoration: InputDecoration(
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 11),
                    hintText: 'Search plans by name, cycle, or description...',
                    prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                    suffixIcon: _planQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(
                              CupertinoIcons.clear_circled_solid,
                              size: 18,
                            ),
                            onPressed: () {
                              _planSearchCtrl.clear();
                              setState(() => _planQuery = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            if (_plans.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.square_grid_2x2,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: 'No service plans',
                subtitle: 'No service plans available.',
              )
            else if (filteredPlans.isEmpty)
              BentoEmptyCard(
                icon: CupertinoIcons.square_grid_2x2,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: 'No matching plans',
                subtitle: 'Try another service type or clear your search.',
                action: NexusSecondaryButton(
                  label: 'Reset Filters',
                  compact: true,
                  onPressed: () {
                    _planSearchCtrl.clear();
                    setState(() {
                      _planQuery = '';
                      _planTypeFilter = null;
                    });
                  },
                ),
              )
            else
              BentoCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < filteredPlans.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final plan = filteredPlans[i];
                          return InkWell(
                            onTap: () => _showPlanDetailSheet(plan),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: switch (plan.type) {
                                        ServiceType.broadband =>
                                          NexusColors.broadbandBg,
                                        ServiceType.dialUp =>
                                          NexusColors.dialUpBg,
                                        ServiceType.landline =>
                                          NexusColors.landlineBg,
                                      },
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      switch (plan.type) {
                                        ServiceType.broadband =>
                                          CupertinoIcons.wifi,
                                        ServiceType.dialUp =>
                                          CupertinoIcons.globe,
                                        ServiceType.landline =>
                                          CupertinoIcons.phone_fill,
                                      },
                                      size: 14,
                                      color: switch (plan.type) {
                                        ServiceType.broadband =>
                                          NexusColors.broadbandText,
                                        ServiceType.dialUp =>
                                          NexusColors.dialUpText,
                                        ServiceType.landline =>
                                          NexusColors.landlineText,
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              plan.name,
                                              style: NexusTextStyles.cardTitle(),
                                            ),
                                            if (!plan.active)
                                              const StatusPill(
                                                label: 'Inactive',
                                                textColor:
                                                    NexusColors.neutralGrayText,
                                                backgroundColor:
                                                    NexusColors.neutralGrayBg,
                                              ),
                                          ],
                                        ),
                                        Text(
                                          plan.validityLabel,
                                          style: NexusTextStyles.caption(),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${formatUsd(plan.price)}${formatPlanCycleSuffix(plan.validityMonths)}',
                                    style: NexusTextStyles.monoCode(),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      if (i != filteredPlans.length - 1)
                        const Divider(
                          height: 1,
                          indent: 52,
                          endIndent: 16,
                        ),
                    ],
                  ],
                ),
              ),
          ] else if (_tab == 'plan-changes') ...[
            _buildFilterChipBar<String>(
              values: const ['All', 'Pending', 'Approved', 'Rejected'],
              selected: _planChangeStatusFilter,
              labelBuilder: (s) => s,
              paletteBuilder: _statusChipPalette,
              onSelected: (s) => setState(() => _planChangeStatusFilter = s),
            ),
            const SizedBox(height: 12),
            if (_planChanges.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.arrow_2_circlepath,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: 'No plan changes yet',
                subtitle: 'No plan change requests submitted yet.',
              )
            else if (filteredPlanChanges.isEmpty)
              BentoEmptyCard(
                icon: CupertinoIcons.arrow_2_circlepath,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: 'No ${_planChangeStatusFilter.toLowerCase()} plan changes',
                subtitle:
                    'No plan change requests match the selected status filter.',
                action: NexusSecondaryButton(
                  label: 'Show All',
                  compact: true,
                  onPressed: () =>
                      setState(() => _planChangeStatusFilter = 'All'),
                ),
              )
            else
              for (final req in filteredPlanChanges) ...[
                Builder(
                  builder: (context) {
                    final priceLine = _planChangePriceSummary(req);
                    final isApplied = _isAppliedPlanChange(req);
                    final metaParts = <String>[
                      'Requested ${formatLocalTimestamp(req.requestedAt)}',
                      if (req.reviewedByName != null &&
                          req.reviewedByName!.trim().isNotEmpty)
                        'Reviewed by ${req.reviewedByName!.trim()}',
                      if (req.reviewedAt != null &&
                          req.reviewedAt!.trim().isNotEmpty)
                        'Reviewed ${formatLocalTimestamp(req.reviewedAt)}',
                    ];
                    return BentoCard(
                      onTap: () => _showPlanChangeReviewSheet(req),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BentoHeaderRow(
                            badges: [
                              ServiceTypeBadge(type: req.type),
                              StatusPill.forStatus(req.status),
                            ],
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '#${req.id}',
                                  style: NexusTextStyles.monoCode(),
                                ),
                                const SizedBox(width: 6),
                                const BentoChevronCircle(size: 24),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            req.customerName,
                            style: NexusTextStyles.sectionTitle(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 6),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: isApplied
                                  ? NexusColors.successBg
                                  : NexusColors.infoBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _planChangeHeadline(req),
                                  style: NexusTextStyles.bodyMedium(
                                    color: isApplied
                                        ? NexusColors.successText
                                        : NexusColors.adminAccent,
                                  ),
                                ),
                                if (priceLine != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    priceLine,
                                    style: NexusTextStyles.monoCode(
                                      fontSize: 12,
                                      color: isApplied
                                          ? NexusColors.successText
                                          : NexusColors.infoText,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          CopyableCodeBadge(
                            rawCode: req.accountId,
                            displayCode: formatAccountId(req.accountId),
                          ),
                          if (req.note.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              req.note,
                              style: NexusTextStyles.caption(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            metaParts.join(' · '),
                            style: NexusTextStyles.caption(),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
          ] else ...[
            _buildFilterChipBar<String>(
              values: const ['All', 'Pending', 'Approved', 'Rejected'],
              selected: _lifecycleStatusFilter,
              labelBuilder: (s) => s,
              paletteBuilder: _statusChipPalette,
              onSelected: (s) => setState(() => _lifecycleStatusFilter = s),
            ),
            const SizedBox(height: 12),
            if (_lifecycleRequests.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.arrow_branch,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: 'No lifecycle requests',
                subtitle:
                    'Suspend, reactivation, and termination requests will appear here.',
              )
            else if (filteredLifecycle.isEmpty)
              BentoEmptyCard(
                icon: CupertinoIcons.arrow_branch,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: 'No ${_lifecycleStatusFilter.toLowerCase()} requests',
                subtitle:
                    'No lifecycle requests match the selected status filter.',
                action: NexusSecondaryButton(
                  label: 'Show All',
                  compact: true,
                  onPressed: () =>
                      setState(() => _lifecycleStatusFilter = 'All'),
                ),
              )
            else
              for (final req in filteredLifecycle) ...[
                Builder(
                  builder: (context) {
                    final accountLabel = req.accountId != null &&
                            req.accountId!.trim().isNotEmpty
                        ? formatAccountId(req.accountId!)
                        : 'CONN-${req.connectionId}';
                    return BentoCard(
                      padding: const EdgeInsets.all(14),
                      onTap: () => _showLifecycleRequestSheet(req),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BentoHeaderRow(
                            badges: [
                              _LifecycleActionPill(action: req.action),
                              StatusPill.forStatus(req.status),
                            ],
                            trailing: const BentoChevronCircle(),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            req.customerName,
                            style: NexusTextStyles.cardTitle(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$accountLabel · ${req.planName}',
                            style: NexusTextStyles.caption(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 10),
              ],
          ],
        ],
      ),
    );
  }

  void _showPlanChangeReviewSheet(PlanChangeRequestModel req) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Plan Change #${req.id}',
      subtitle: '${req.customerName} · ${formatAccountId(req.accountId)}',
      child: _PlanChangeReviewSheet(
        request: req,
        currentPlanValidityMonths: _planById(req.currentPlanId)?.validityMonths,
        targetPlanValidityMonths: _planById(req.targetPlanId)?.validityMonths,
        onReviewed: (approved) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(
            context,
            approved
                ? 'Approved plan change #${req.id}'
                : 'Rejected plan change #${req.id}',
          );
          await _onMutated();
        },
      ),
    );
  }

  void _showLifecycleRequestSheet(ConnectionLifecycleRequestModel req) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: '${req.action} Request #${req.id}',
      subtitle: '${req.customerName} · ${req.planName}',
      child: _LifecycleRequestDetailSheet(
        request: req,
        onReviewed: (approved) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(
            context,
            approved
                ? 'Approved ${req.action.toLowerCase()} request #${req.id}'
                : 'Rejected ${req.action.toLowerCase()} request #${req.id}',
          );
          await _onMutated();
        },
      ),
    );
  }

  void _showEquipmentDetailSheet(
    EquipmentModel item,
    EquipmentDemandModel? demand,
  ) {
    final committed = demand?.committedQuantity ?? item.pendingAllocations;
    final incoming = demand?.incomingPurchaseOrderQty ?? 0;
    final shortage = demand?.shortage ?? 0;
    showNexusBottomSheet<void>(
      context,
      title: item.name,
      subtitle: 'Hardware Inventory',
      child: BentoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                StatusPill(
                  label: item.active ? 'Active' : 'Inactive',
                  textColor: item.active
                      ? NexusColors.successText
                      : NexusColors.neutralGrayText,
                  backgroundColor: item.active
                      ? NexusColors.successBg
                      : NexusColors.neutralGrayBg,
                  showDot: item.active,
                ),
                if (item.active && item.isLowStock && shortage == 0)
                  StatusPill.forStatus('Low Stock'),
                if (item.active && shortage > 0)
                  StatusPill(
                    label: 'Short $shortage',
                    textColor: NexusColors.dangerText,
                    backgroundColor: NexusColors.dangerBg,
                    showDot: true,
                  ),
              ],
            ),
            if (item.description.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(item.description.trim(), style: NexusTextStyles.body()),
            ],
            const Divider(height: 22),
            _CatalogDetailRow('On Hand', '${item.quantityInStock} units'),
            _CatalogDetailRow('Committed', '$committed units'),
            _CatalogDetailRow('Active Deployed', '${item.allocatedCount} units'),
            if (incoming > 0)
              _CatalogDetailRow('Incoming Orders', '$incoming units'),
            if (shortage > 0)
              _CatalogDetailRow('Shortage', '$shortage units'),
            _CatalogDetailRow(
              'Replacement Price',
              formatUsd(item.replacementPrice),
            ),
          ],
        ),
      ),
    );
  }

  void _showPlanDetailSheet(ServicePlanModel plan) {
    final isLandline = plan.type == ServiceType.landline;
    showNexusBottomSheet<void>(
      context,
      title: plan.name,
      subtitle: '${plan.type.label} · ${plan.validityLabel}',
      child: BentoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ServiceTypeBadge(type: plan.type),
                StatusPill(
                  label: plan.active ? 'Active' : 'Inactive',
                  textColor: plan.active
                      ? NexusColors.successText
                      : NexusColors.neutralGrayText,
                  backgroundColor: plan.active
                      ? NexusColors.successBg
                      : NexusColors.neutralGrayBg,
                ),
              ],
            ),
            if (plan.description.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(plan.description.trim(), style: NexusTextStyles.body()),
            ],
            const Divider(height: 22),
            _CatalogDetailRow(
              'Cycle Price',
              '${formatUsd(plan.price)}${formatPlanCycleSuffix(plan.validityMonths)}',
            ),
            _CatalogDetailRow(
              'Security Deposit',
              formatUsd(plan.type.standardDeposit),
            ),
            if (!isLandline && plan.speedKbps != null && plan.speedKbps! > 0)
              _CatalogDetailRow('Speed', '${plan.speedKbps} Kbps'),
            if (!isLandline &&
                plan.hoursAllowance != null &&
                plan.hoursAllowance! > 0)
              _CatalogDetailRow('Allowance', '${plan.hoursAllowance} hrs'),
            if (isLandline) ...[
              _CatalogDetailRow(
                'Local Call Rate',
                '${formatUsd(plan.localCallRate)}/min',
              ),
              _CatalogDetailRow(
                'STD Call Rate',
                '${formatUsd(plan.stdCallRate)}/min',
              ),
              _CatalogDetailRow(
                'Mobile Rate',
                '${formatUsd(plan.mobileMsgRate)}/min',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanChangeReviewSheet extends StatefulWidget {
  const _PlanChangeReviewSheet({
    required this.request,
    required this.onReviewed,
    this.currentPlanValidityMonths,
    this.targetPlanValidityMonths,
  });

  final PlanChangeRequestModel request;
  final int? currentPlanValidityMonths;
  final int? targetPlanValidityMonths;
  final Future<void> Function(bool approved) onReviewed;

  @override
  State<_PlanChangeReviewSheet> createState() => _PlanChangeReviewSheetState();
}

class _PlanChangeReviewSheetState extends State<_PlanChangeReviewSheet> {
  final _noteCtrl = TextEditingController();
  String? _submittingAction; // 'approve' | 'reject'

  bool get _submitting => _submittingAction != null;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitDecision({required bool approve}) async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final repo = NexusScope.read(context).repository;
    final trimmedNote = _noteCtrl.text.trim();
    setState(() => _submittingAction = approve ? 'approve' : 'reject');
    try {
      if (approve) {
        await repo.approvePlanChange(
          widget.request.id,
          reviewNote: trimmedNote.isEmpty ? null : trimmedNote,
        );
      } else {
        await repo.rejectPlanChange(
          widget.request.id,
          reviewNote: trimmedNote.isEmpty ? null : trimmedNote,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onReviewed(approve);
    } on NexusApiException catch (e) {
      if (!mounted) return;
      setState(() => _submittingAction = null);
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submittingAction = null);
      showNexusToast(
        context,
        approve
            ? 'Unable to approve plan change. Please try again.'
            : 'Unable to reject plan change. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.request;
    final isPending = req.status == 'Pending';
    final isApplied = req.status == 'Approved' &&
        req.currentPlanId != null &&
        req.targetPlanId != null &&
        req.currentPlanId == req.targetPlanId;
    final currentSuffix = formatPlanCycleSuffix(widget.currentPlanValidityMonths);
    final targetSuffix = formatPlanCycleSuffix(widget.targetPlanValidityMonths);

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ServiceTypeBadge(type: req.type),
                    StatusPill.forStatus(req.status),
                  ],
                ),
                const SizedBox(height: 10),
                CopyableCodeBadge(
                  rawCode: req.accountId,
                  displayCode: formatAccountId(req.accountId),
                  label: 'Account',
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color:
                        isApplied ? NexusColors.successBg : NexusColors.infoBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    isApplied
                        ? 'Applied: ${req.targetPlanName}'
                        : '${req.currentPlanName} → ${req.targetPlanName}',
                    style: NexusTextStyles.bodyMedium(
                      color: isApplied
                          ? NexusColors.successText
                          : NexusColors.adminAccent,
                    ),
                  ),
                ),
                const Divider(height: 22),
                _CatalogDetailRow('Request ID', '#${req.id}'),
                _CatalogDetailRow('Customer', req.customerName),
                _CatalogDetailRow('Current Plan', req.currentPlanName),
                if (req.currentPlanPrice != null)
                  _CatalogDetailRow(
                    'Current Price',
                    '${formatUsd(req.currentPlanPrice!)}$currentSuffix',
                  ),
                _CatalogDetailRow('Target Plan', req.targetPlanName),
                if (req.targetPlanPrice != null)
                  _CatalogDetailRow(
                    'Target Price',
                    '${formatUsd(req.targetPlanPrice!)}$targetSuffix',
                  ),
                _CatalogDetailRow('Requested By', req.requestedBy),
                _CatalogDetailRow(
                  'Requested At',
                  formatLocalTimestamp(req.requestedAt),
                ),
                if (req.note.trim().isNotEmpty)
                  _CatalogDetailRow('Note', req.note.trim()),
                if (req.reviewedByName != null &&
                    req.reviewedByName!.trim().isNotEmpty)
                  _CatalogDetailRow('Reviewed By', req.reviewedByName!.trim()),
                if (req.reviewedAt != null && req.reviewedAt!.trim().isNotEmpty)
                  _CatalogDetailRow(
                    'Reviewed At',
                    formatLocalTimestamp(req.reviewedAt),
                  ),
              ],
            ),
          ),
          if (isPending) ...[
            const SizedBox(height: 12),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Review Note (Optional)',
                      style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    maxLength: 500,
                    maxLines: 2,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText: 'Add an optional approval or rejection note',
                      counterText: '',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: NexusSecondaryButton(
                    label: _submittingAction == 'reject'
                        ? 'Rejecting...'
                        : 'Reject',
                    compact: true,
                    icon: CupertinoIcons.xmark,
                    foregroundColor: NexusColors.dangerText,
                    onPressed: _submitting
                        ? null
                        : () => _submitDecision(approve: false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: NexusPrimaryButton(
                    label: _submittingAction == 'approve'
                        ? 'Approving...'
                        : 'Approve',
                    compact: true,
                    color: NexusColors.adminAccent,
                    icon: CupertinoIcons.checkmark_seal_fill,
                    isLoading: _submittingAction == 'approve',
                    onPressed: _submitting
                        ? null
                        : () => _submitDecision(approve: true),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LifecycleRequestDetailSheet extends StatefulWidget {
  const _LifecycleRequestDetailSheet({
    required this.request,
    required this.onReviewed,
  });

  final ConnectionLifecycleRequestModel request;
  final Future<void> Function(bool approved) onReviewed;

  @override
  State<_LifecycleRequestDetailSheet> createState() =>
      _LifecycleRequestDetailSheetState();
}

class _LifecycleRequestDetailSheetState
    extends State<_LifecycleRequestDetailSheet> {
  final _noteCtrl = TextEditingController();
  String? _submittingAction; // 'approve' | 'reject'
  bool _confirmingTerminate = false;

  bool get _submitting => _submittingAction != null;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitDecision({required bool approve}) async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final repo = NexusScope.read(context).repository;
    final trimmedNote = _noteCtrl.text.trim();
    setState(() => _submittingAction = approve ? 'approve' : 'reject');
    try {
      if (approve) {
        await repo.approveLifecycleRequest(
          widget.request.id,
          note: trimmedNote.isEmpty ? null : trimmedNote,
        );
      } else {
        await repo.rejectLifecycleRequest(
          widget.request.id,
          note: trimmedNote.isEmpty ? null : trimmedNote,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onReviewed(approve);
    } on NexusApiException catch (e) {
      if (!mounted) return;
      setState(() => _submittingAction = null);
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submittingAction = null);
      showNexusToast(
        context,
        approve
            ? 'Unable to approve lifecycle request. Please try again.'
            : 'Unable to reject lifecycle request. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.request;
    final isPending = req.status == 'Pending';
    final isTerminate = req.action == 'Terminate';
    final accountId = req.accountId?.trim();
    final requestedByLabel = [
      if (req.requestedByName != null && req.requestedByName!.trim().isNotEmpty)
        req.requestedByName!.trim()
      else
        'Staff',
      if (req.requestedByRole != null && req.requestedByRole!.trim().isNotEmpty)
        '(${req.requestedByRole!.trim()})',
    ].join(' ');

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ServiceTypeBadge(type: ServiceType.fromApi(req.serviceType)),
                    _LifecycleActionPill(action: req.action),
                    StatusPill.forStatus(req.status),
                  ],
                ),
                if (accountId != null && accountId.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  CopyableCodeBadge(
                    rawCode: accountId,
                    displayCode: formatAccountId(accountId),
                    label: 'Account',
                  ),
                ],
                const Divider(height: 22),
                _CatalogDetailRow('Request ID', '#${req.id}'),
                _CatalogDetailRow('Customer', req.customerName),
                if (req.customerPhone.trim().isNotEmpty)
                  _CatalogDetailRow('Phone', req.customerPhone),
                _CatalogDetailRow('Service Plan', req.planName),
                _CatalogDetailRow(
                  'Line Status',
                  orderWorkflowStageLabel(req.currentConnectionStatus),
                ),
                _CatalogDetailRow('Requested By', requestedByLabel),
                _CatalogDetailRow(
                  'Requested At',
                  formatLocalTimestamp(req.requestedAt),
                ),
                if (req.reason != null && req.reason!.trim().isNotEmpty)
                  _CatalogDetailRow('Reason', req.reason!.trim()),
                if (req.reviewedByName != null &&
                    req.reviewedByName!.trim().isNotEmpty)
                  _CatalogDetailRow('Reviewed By', req.reviewedByName!.trim()),
                if (req.reviewedAt != null && req.reviewedAt!.trim().isNotEmpty)
                  _CatalogDetailRow(
                    'Reviewed At',
                    formatLocalTimestamp(req.reviewedAt),
                  ),
                if (req.reviewNote != null && req.reviewNote!.trim().isNotEmpty)
                  _CatalogDetailRow('Review Note', req.reviewNote!.trim()),
              ],
            ),
          ),
          if (isPending) ...[
            if (isTerminate) ...[
              const SizedBox(height: 12),
              BentoCard(
                padding: const EdgeInsets.all(12),
                backgroundColor: NexusColors.dangerBg,
                borderColor: NexusColors.dangerText.withValues(alpha: 0.25),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        CupertinoIcons.exclamationmark_triangle_fill,
                        size: 16,
                        color: NexusColors.dangerText,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Approving permanently closes this connection and notifies Billing to handle any refundable deposit.',
                        style: NexusTextStyles.caption(
                          color: NexusColors.dangerText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Review Note (Optional)',
                      style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    maxLength: 500,
                    maxLines: 2,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText: 'Add an optional approval or rejection note',
                      counterText: '',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (isTerminate && _confirmingTerminate)
              BentoCard(
                padding: const EdgeInsets.all(14),
                backgroundColor: NexusColors.dangerBg,
                borderColor: NexusColors.dangerText.withValues(alpha: 0.30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Confirm Permanent Termination?',
                      style: NexusTextStyles.bodyMedium(
                        color: NexusColors.dangerText,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'This action cannot be undone. The connection will be permanently closed and queued for deposit refund processing.',
                      style: NexusTextStyles.caption(
                        color: NexusColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    NexusPrimaryButton(
                      label: _submittingAction == 'approve'
                          ? 'Terminating...'
                          : 'Confirm Terminate',
                      compact: true,
                      color: NexusColors.dangerText,
                      icon: CupertinoIcons.exclamationmark_octagon_fill,
                      isLoading: _submittingAction == 'approve',
                      onPressed: _submitting
                          ? null
                          : () => _submitDecision(approve: true),
                    ),
                    const SizedBox(height: 8),
                    NexusSecondaryButton(
                      label: 'Cancel',
                      compact: true,
                      onPressed: _submitting
                          ? null
                          : () => setState(() => _confirmingTerminate = false),
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: NexusSecondaryButton(
                      label: _submittingAction == 'reject'
                          ? 'Rejecting...'
                          : 'Reject',
                      compact: true,
                      icon: CupertinoIcons.xmark,
                      foregroundColor: NexusColors.dangerText,
                      onPressed: _submitting
                          ? null
                          : () => _submitDecision(approve: false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NexusPrimaryButton(
                      label: _submittingAction == 'approve'
                          ? 'Approving...'
                          : 'Approve',
                      compact: true,
                      color: isTerminate
                          ? NexusColors.dangerText
                          : NexusColors.adminAccent,
                      icon: CupertinoIcons.checkmark_seal_fill,
                      isLoading: _submittingAction == 'approve',
                      onPressed: _submitting
                          ? null
                          : () {
                              if (isTerminate) {
                                setState(() => _confirmingTerminate = true);
                              } else {
                                _submitDecision(approve: true);
                              }
                            },
                    ),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _LifecycleActionPill extends StatelessWidget {
  const _LifecycleActionPill({required this.action});

  final String action;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (action.trim()) {
      'Suspend' => (NexusColors.warningText, NexusColors.warningBg),
      'Reactivate' => (NexusColors.successText, NexusColors.successBg),
      'Terminate' => (NexusColors.dangerText, NexusColors.dangerBg),
      _ => (NexusColors.infoText, NexusColors.infoBg),
    };
    return StatusPill(
      label: action,
      textColor: fg,
      backgroundColor: bg,
    );
  }
}

class _CatalogDetailRow extends StatelessWidget {
  const _CatalogDetailRow(this.label, this.value);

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
            width: 126,
            child: Text(label, style: NexusTextStyles.caption()),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: NexusTextStyles.monoCode(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
