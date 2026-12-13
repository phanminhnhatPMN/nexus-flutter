import 'dart:math' as math;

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
import 'package:app_nexus_service/core/widgets/status_pill.dart';

/// Admin Read-Only Catalog screen for viewing Hardware Stock, Demand, Service Plans, & Plan Changes.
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

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;
  String? _lastQueryTab;

  List<EquipmentModel> _equipment = const [];
  List<EquipmentDemandModel> _demand = const [];
  List<ServicePlanModel> _plans = const [];
  List<PlanChangeRequestModel> _planChanges = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final queryTab = GoRouterState.of(context).uri.queryParameters['tab'];
    if (queryTab != _lastQueryTab) {
      _lastQueryTab = queryTab;
      if (queryTab == 'plan-changes' || queryTab == 'catalog') {
        _tab = queryTab!;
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
      ]);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _equipment = results[0] as List<EquipmentModel>;
        _demand = results[1] as List<EquipmentDemandModel>;
        _plans = results[2] as List<ServicePlanModel>;
        _planChanges = results[3] as List<PlanChangeRequestModel>;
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

  @override
  Widget build(BuildContext context) {
    final demandById = {for (final d in _demand) d.productId: d};

    return RefreshIndicator(
      color: NexusColors.adminAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Catalog',
            subtitle: 'Plans, hardware stock & plan changes',
            role: NexusRole.admin,
          ),
          NexusSegmentedPill<String>(
            values: const ['catalog', 'plan-changes'],
            selected: _tab,
            accentColor: NexusColors.adminAccent,
            labelBuilder: (v) => v == 'catalog'
                ? 'Plans & Stock'
                : 'Plan Changes (${_planChanges.length})',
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
                        d?.committedQuantity ?? item.allocatedCount;
                    final incomingPo = d?.incomingPurchaseOrderQty ?? 0;
                    final maxCapacity = math.max(
                      30,
                      math.max(item.quantityInStock, committed + 5),
                    );
                    final subtitleParts = <String>[
                      '${item.quantityInStock} on hand · $committed committed',
                      if (incomingPo > 0) '$incomingPo incoming',
                      'Replacement ${formatUsd(item.replacementPrice)}',
                    ];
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
                              ServiceTypeBadge(type: item.serviceType),
                              if (!item.active)
                                const StatusPill(
                                  label: 'Inactive',
                                  textColor: NexusColors.neutralGrayText,
                                  backgroundColor: NexusColors.neutralGrayBg,
                                ),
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
                          const SizedBox(height: 4),
                          Text(
                            subtitleParts.join(' · '),
                            style: NexusTextStyles.caption(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
              child: Text('SERVICE PLANS (${_plans.length})',
                  style: NexusTextStyles.eyebrow()),
            ),
            if (_plans.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.square_grid_2x2,
                iconColor: NexusColors.adminAccent,
                iconBackground: NexusColors.broadbandBg,
                title: 'No service plans',
                subtitle: 'No service plans available.',
              )
            else
              BentoCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < _plans.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final plan = _plans[i];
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
                                    formatUsd(plan.price),
                                    style: NexusTextStyles.monoCode(),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      if (i != _plans.length - 1)
                        const Divider(
                          height: 1,
                          indent: 52,
                          endIndent: 16,
                        ),
                    ],
                  ],
                ),
              ),
          ] else ...[
            BentoCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              backgroundColor: NexusColors.infoBg,
              borderColor: NexusColors.adminAccent.withValues(alpha: 0.22),
              child: Row(
                children: [
                  const Icon(
                    CupertinoIcons.info_circle_fill,
                    size: 16,
                    color: NexusColors.adminAccent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Manage approvals in Web Portal',
                      style: NexusTextStyles.caption(
                        color: NexusColors.infoText,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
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
            else
              for (final req in _planChanges) ...[
                BentoCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BentoHeaderRow(
                        badges: [
                          ServiceTypeBadge(type: req.type),
                          StatusPill.forStatus(req.status),
                        ],
                        trailing:
                            Text('#${req.id}', style: NexusTextStyles.monoCode()),
                      ),
                      const SizedBox(height: 10),
                      Text(req.customerName,
                          style: NexusTextStyles.sectionTitle()),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: NexusColors.infoBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${req.currentPlanName} → ${req.targetPlanName}',
                          style: NexusTextStyles.bodyMedium(
                            color: NexusColors.adminAccent,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      CopyableCodeBadge(
                        rawCode: req.accountId,
                        displayCode: formatAccountId(req.accountId),
                      ),
                      if (req.note.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(req.note, style: NexusTextStyles.caption()),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        'Requested ${formatLocalTimestamp(req.requestedAt)}'
                        '${req.reviewedByName != null ? ' · Reviewed by ${req.reviewedByName}' : ''}',
                        style: NexusTextStyles.caption(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
          ],
        ],
      ),
    );
  }

  void _showEquipmentDetailSheet(
    EquipmentModel item,
    EquipmentDemandModel? demand,
  ) {
    final committed = demand?.committedQuantity ?? item.allocatedCount;
    final incoming = demand?.incomingPurchaseOrderQty ?? 0;
    final shortage = demand?.shortage ?? 0;
    showNexusBottomSheet<void>(
      context,
      title: item.name,
      subtitle: '${item.serviceType.label} Hardware',
      child: BentoCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ServiceTypeBadge(type: item.serviceType),
                StatusPill(
                  label: item.active ? 'Active' : 'Inactive',
                  textColor: item.active
                      ? NexusColors.successText
                      : NexusColors.neutralGrayText,
                  backgroundColor: item.active
                      ? NexusColors.successBg
                      : NexusColors.neutralGrayBg,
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
            _CatalogDetailRow('Monthly Rate', formatUsd(plan.price)),
            _CatalogDetailRow(
              'Security Deposit',
              formatUsd(plan.type.standardDeposit),
            ),
            if (plan.speedKbps != null && plan.speedKbps! > 0)
              _CatalogDetailRow('Speed', '${plan.speedKbps} Kbps'),
            if (plan.hoursAllowance != null && plan.hoursAllowance! > 0)
              _CatalogDetailRow('Allowance', '${plan.hoursAllowance} hrs'),
            if (plan.localCallRate > 0)
              _CatalogDetailRow(
                'Local Call Rate',
                '${formatUsd(plan.localCallRate)}/min',
              ),
            if (plan.stdCallRate > 0)
              _CatalogDetailRow(
                'STD Call Rate',
                '${formatUsd(plan.stdCallRate)}/min',
              ),
            if (plan.mobileMsgRate > 0)
              _CatalogDetailRow(
                'Mobile Rate',
                '${formatUsd(plan.mobileMsgRate)}/min',
              ),
          ],
        ),
      ),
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
