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

/// Admin Executive Read-Only Dashboard with 2x2 Bento KPI grid & low stock alerts.
class AdminOverviewScreen extends StatefulWidget {
  const AdminOverviewScreen({super.key});

  @override
  State<AdminOverviewScreen> createState() => _AdminOverviewScreenState();
}

class _AdminOverviewScreenState extends State<AdminOverviewScreen> {
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;

  List<ConnectionModel> _connections = const [];
  List<OrderModel> _orders = const [];
  List<EquipmentModel> _equipment = const [];
  List<EquipmentDemandModel> _demand = const [];
  List<DepositLedgerModel> _deposits = const [];
  List<PlanChangeRequestModel> _planChanges = const [];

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
            _connections = const [];
            _orders = const [];
            _equipment = const [];
            _demand = const [];
            _deposits = const [];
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
        repo.listConnections(),
        repo.listOrders(),
        repo.listEquipmentStock(),
        repo.listEquipmentDemand(),
        repo.listDeposits(),
        repo.listPlanChanges(),
      ]);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _connections = results[0] as List<ConnectionModel>;
        _orders = results[1] as List<OrderModel>;
        _equipment = results[2] as List<EquipmentModel>;
        _demand = results[3] as List<EquipmentDemandModel>;
        _deposits = results[4] as List<DepositLedgerModel>;
        _planChanges = results[5] as List<PlanChangeRequestModel>;
        _loading = false;
        _hasLoaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      final msg = e is NexusApiException
          ? e.message
          : 'Could not load overview metrics. Please try again.';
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
    final orderByAccount = {
      for (final o in _orders)
        if (o.accountId != null) o.accountId!: o,
    };
    final activeConnCount =
        _connections.where((c) => c.status == 'Active').length;
    final activeLinesTotal = _connections
        .where((c) => c.status == 'Active')
        .fold<int>(0, (sum, c) {
      final count = c.connectionCount > 1
          ? c.connectionCount
          : (orderByAccount[c.accountId]?.connectionCount ?? c.connectionCount);
      return sum + count;
    });
    final activeOrdersCount = _orders
        .where((o) =>
            o.status != 'Connected' &&
            o.status != 'Cancelled' &&
            o.status != 'NotFeasible')
        .length;
    final demandById = {for (final d in _demand) d.productId: d};
    final alertItems = _equipment
        .where((e) =>
            e.active && (e.isLowStock || (demandById[e.id]?.shortage ?? 0) > 0))
        .toList();
    final depositsHeld =
        _deposits.fold<double>(0, (sum, d) => sum + d.balanceHeld);
    final pendingPlanChanges =
        _planChanges.where((p) => p.status == 'Pending').length;

    return RefreshIndicator(
      color: NexusColors.adminAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Executive',
            subtitle: 'Read-Only Overview & Stock Alerts',
            role: NexusRole.admin,
          ),
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load overview metrics',
              message: _error!,
              onRetry: _load,
            )
          else ...[
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: BentoMetricTile(
                      title: 'Active Lines',
                      value: '$activeConnCount acct',
                      subtitle: '$activeLinesTotal provisioned lines online',
                      accentColor: NexusColors.successText,
                      bars: const [0.4, 0.55, 0.65, 0.72, 0.9, 1.0],
                      onTap: () => context.go('/admin/directory'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: BentoMetricTile(
                      title: 'Active Orders',
                      value:
                          '$activeOrdersCount ${activeOrdersCount == 1 ? 'order' : 'orders'}',
                      subtitle: 'In progress across workflow',
                      accentColor: NexusColors.warningText,
                      bars: const [0.55, 0.7, 0.5, 0.85, 0.45, 0.35],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: BentoMetricTile(
                      title: 'Stock Shortage',
                      value: '${alertItems.length} SKUs',
                      subtitle: 'Low stock or demand shortfall',
                      accentColor: alertItems.isEmpty
                          ? NexusColors.successText
                          : NexusColors.dangerText,
                      onTap: () => context.go('/admin/catalog'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: BentoMetricTile(
                      title: 'Deposits Held',
                      value: formatUsd(depositsHeld),
                      subtitle: 'Refundable escrow balance',
                      accentColor: NexusColors.publicAccent,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text('LOW STOCK ALERTS', style: NexusTextStyles.eyebrow()),
            ),
            if (alertItems.isEmpty)
              BentoCard(
                backgroundColor: NexusColors.successBg,
                borderColor: NexusColors.successText.withValues(alpha: 0.24),
                child: Row(
                  children: [
                    const Icon(
                      CupertinoIcons.checkmark_seal_fill,
                      size: 20,
                      color: NexusColors.successText,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'All hardware SKUs meet stock and committed demand levels.',
                        style: NexusTextStyles.bodyMedium(
                          color: NexusColors.successText,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              BentoCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < alertItems.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final item = alertItems[i];
                          final d = demandById[item.id];
                          final hasShortage = (d?.shortage ?? 0) > 0;
                          final badgeLabel =
                              hasShortage ? 'Short ${d!.shortage}' : 'Low Stock';
                          final detailText = d != null
                              ? '${item.quantityInStock} on hand · ${d.committedQuantity} committed'
                                  '${d.incomingPurchaseOrderQty > 0 ? ' · ${d.incomingPurchaseOrderQty} incoming' : ''}'
                              : '${item.quantityInStock} left · ${item.allocatedCount} allocated';

                          return InkWell(
                            onTap: () => context.go('/admin/catalog'),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: NexusColors.dangerBg,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(
                                      CupertinoIcons
                                          .exclamationmark_triangle_fill,
                                      color: NexusColors.dangerText,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.name,
                                          style: NexusTextStyles.cardTitle(),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          detailText,
                                          style: NexusTextStyles.caption(),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusPill(
                                    label: badgeLabel,
                                    textColor: hasShortage
                                        ? NexusColors.dangerText
                                        : NexusColors.warningText,
                                    backgroundColor: hasShortage
                                        ? NexusColors.dangerBg
                                        : NexusColors.warningBg,
                                    showDot: true,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      if (i != alertItems.length - 1)
                        const Divider(
                          height: 1,
                          indent: 68,
                          endIndent: 16,
                        ),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: 12),
            BentoCard(
              onTap: () => context.go('/admin/catalog'),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: NexusColors.broadbandBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      CupertinoIcons.arrow_2_circlepath,
                      color: NexusColors.adminAccent,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Plan Change Queue',
                          style: NexusTextStyles.cardTitle(),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '$pendingPlanChanges pending · Manage approvals in Web Portal',
                          style: NexusTextStyles.caption(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusPill(
                    label: '$pendingPlanChanges',
                    textColor: NexusColors.adminAccent,
                    backgroundColor: NexusColors.broadbandBg,
                  ),
                  const SizedBox(width: 6),
                  const BentoChevronCircle(),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
