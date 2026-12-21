import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/activity_ring.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';

/// Customer Portal Overview with context-aware Service/Order hero, financial KPIs,
/// grouped active connections with Plan Change submission, and Deposit summary sheet.
class CustomerOverviewScreen extends StatefulWidget {
  const CustomerOverviewScreen({super.key});

  @override
  State<CustomerOverviewScreen> createState() => _CustomerOverviewScreenState();
}

class _CustomerOverviewScreenState extends State<CustomerOverviewScreen> {
  static const Set<String> _terminalOrConnectedStatuses = <String>{
    'Connected',
    'Active',
    'Cancelled',
    'NotFeasible',
    'TemporarilyInactive',
    'PermanentlyInactive',
  };

  List<OrderModel> _orders = const [];
  List<BillingAccountModel> _billing = const [];
  List<DepositLedgerModel> _deposits = const [];
  List<ConnectionModel> _connections = const [];
  List<PlanChangeRequestModel> _planChanges = const [];
  List<ServicePlanModel> _plans = const [];
  bool _loading = false;
  String? _error;

  int? _lastDataVersion;
  String? _lastUsername;
  bool? _lastAuth;
  NexusRole? _lastRole;
  int _loadSeq = 0;
  int _orderJumpSeq = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = NexusScope.of(context);
    final changed = _lastDataVersion != controller.dataVersion ||
        _lastUsername != controller.session.username ||
        _lastAuth != controller.isAuthenticated ||
        _lastRole != controller.role;
    if (changed) {
      final userChanged = _lastUsername != controller.session.username;
      _lastDataVersion = controller.dataVersion;
      _lastUsername = controller.session.username;
      _lastAuth = controller.isAuthenticated;
      _lastRole = controller.role;
      Future.microtask(() {
        if (!mounted) return;
        _syncData(resetCache: userChanged);
      });
    }
  }

  OrderModel? _pickInProgressOrder(List<OrderModel> orders) {
    for (final order in orders) {
      if (!_terminalOrConnectedStatuses.contains(order.status)) {
        return order;
      }
    }
    return null;
  }

  Future<void> _syncData({bool resetCache = false}) async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.customer) {
      _loadSeq++;
      setState(() {
        _orders = const [];
        _billing = const [];
        _deposits = const [];
        _connections = const [];
        _planChanges = const [];
        _plans = const [];
        _loading = false;
        _error = null;
      });
      return;
    }

    final seq = ++_loadSeq;
    setState(() {
      if (resetCache) {
        _orders = const [];
        _billing = const [];
        _deposits = const [];
        _connections = const [];
        _planChanges = const [];
        _plans = const [];
      }
      _loading = true;
      _error = null;
    });

    try {
      final repo = controller.repository;
      final results = await Future.wait<dynamic>([
        repo.listCustomerOrders(),
        repo.listCustomerBilling(),
        repo
            .listCustomerDeposits()
            .catchError((_) => const <DepositLedgerModel>[]),
        repo
            .listCustomerConnections()
            .catchError((_) => const <ConnectionModel>[]),
        repo
            .listCustomerPlanChanges()
            .catchError((_) => const <PlanChangeRequestModel>[]),
        repo
            .listPublicPlans()
            .catchError((_) => const <ServicePlanModel>[]),
      ]);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _orders = results[0] as List<OrderModel>;
        _billing = results[1] as List<BillingAccountModel>;
        _deposits = results[2] as List<DepositLedgerModel>;
        _connections = results[3] as List<ConnectionModel>;
        _planChanges = results[4] as List<PlanChangeRequestModel>;
        _plans = results[5] as List<ServicePlanModel>;
        _error = null;
      });
    } on NexusApiException catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _error = 'Unable to load customer overview.');
    } finally {
      if (mounted && seq == _loadSeq) {
        setState(() => _loading = false);
      }
    }
  }

  PlanChangeRequestModel? _pendingPlanChangeFor(ConnectionModel conn) {
    for (final req in _planChanges) {
      if (req.status != 'Pending') continue;
      final sameId =
          conn.id != null && req.connectionId != null && req.connectionId == conn.id;
      final sameAccount =
          req.accountId.toUpperCase() == conn.accountId.toUpperCase();
      if (sameId || sameAccount) {
        return req;
      }
    }
    return null;
  }

  IconData _serviceIcon(ServiceType type) => switch (type) {
        ServiceType.broadband => CupertinoIcons.wifi,
        ServiceType.dialUp => CupertinoIcons.globe,
        ServiceType.landline => CupertinoIcons.phone_fill,
      };

  Color _serviceAccent(ServiceType type) => switch (type) {
        ServiceType.broadband => NexusColors.publicAccent,
        ServiceType.dialUp => NexusColors.adminAccent,
        ServiceType.landline => NexusColors.customerAccent,
      };

  void _showDepositsSummarySheet(double totalDepositHeld) {
    showNexusBottomSheet<void>(
      context,
      title: 'Security Deposits',
      subtitle: 'Total held · ${formatUsd(totalDepositHeld)}',
      child: _deposits.isEmpty
          ? const BentoEmptyCard(
              icon: CupertinoIcons.layers,
              iconColor: NexusColors.publicAccent,
              iconBackground: NexusColors.infoBg,
              title: 'No Deposit Records',
              subtitle:
                  'Refundable security deposits for your orders will appear here.',
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                BentoCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _deposits.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        _DepositSummaryRow(deposit: _deposits[i]),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Security deposits are held separately from monthly bills and refunded once a service closes with no pending balance.',
                  style: NexusTextStyles.caption(),
                ),
              ],
            ),
    );
  }

  void _openConnectionOrder(ConnectionModel conn) {
    final targetCode = conn.orderCode.trim().isNotEmpty
        ? conn.orderCode.trim()
        : conn.accountId.trim();
    final uri = Uri(
      path: '/customer/orders',
      queryParameters: {
        'order': targetCode,
        'seq': '${++_orderJumpSeq}',
      },
    );
    context.go(uri.toString());
  }

  ServicePlanModel? _planById(int? planId) {
    if (planId == null) return null;
    for (final plan in _plans) {
      if (plan.id == planId) return plan;
    }
    return null;
  }

  void _showPlanChangeDetailSheet(PlanChangeRequestModel req) {
    final isApplied = req.status == 'Approved' &&
        req.currentPlanId != null &&
        req.targetPlanId != null &&
        req.currentPlanId == req.targetPlanId;
    final currentSuffix =
        formatPlanCycleSuffix(_planById(req.currentPlanId)?.validityMonths);
    final targetSuffix =
        formatPlanCycleSuffix(_planById(req.targetPlanId)?.validityMonths);

    showNexusBottomSheet<void>(
      context,
      title: 'Plan Change Request',
      subtitle: formatAccountId(req.accountId),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isApplied
                      ? 'Applied: ${req.targetPlanName}'
                      : '${req.currentPlanName} → ${req.targetPlanName}',
                  style: NexusTextStyles.cardTitle(),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill.forStatus(req.status),
            ],
          ),
          const SizedBox(height: 12),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                _DetailMetaRow('Service Type', req.type.label),
                const Divider(height: 18),
                _DetailMetaRow('Current Plan', req.currentPlanName),
                if (req.currentPlanPrice != null) ...[
                  const Divider(height: 18),
                  _DetailMetaRow(
                    'Current Price',
                    '${formatUsd(req.currentPlanPrice!)}$currentSuffix',
                    mono: true,
                  ),
                ],
                const Divider(height: 18),
                _DetailMetaRow('Target Plan', req.targetPlanName),
                if (req.targetPlanPrice != null) ...[
                  const Divider(height: 18),
                  _DetailMetaRow(
                    'Target Price',
                    '${formatUsd(req.targetPlanPrice!)}$targetSuffix',
                    mono: true,
                  ),
                ],
                const Divider(height: 18),
                _DetailMetaRow(
                  'Requested',
                  formatLocalTimestamp(req.requestedAt),
                ),
                if (req.note.trim().isNotEmpty) ...[
                  const Divider(height: 18),
                  _DetailMetaRow('Note', req.note),
                ],
                if (req.reviewedByName != null &&
                    req.reviewedByName!.trim().isNotEmpty) ...[
                  const Divider(height: 18),
                  _DetailMetaRow('Reviewed By', req.reviewedByName!),
                ],
                if (req.reviewedAt != null &&
                    req.reviewedAt!.trim().isNotEmpty) ...[
                  const Divider(height: 18),
                  _DetailMetaRow(
                    'Reviewed At',
                    formatLocalTimestamp(req.reviewedAt),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInProgressOrderHero(
    OrderModel order,
    NexusSessionController controller,
  ) {
    final ringColor = NexusColors.customerAccentBright;
    return BentoCard(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF5FAFF), Color(0xFFFFFFFF)],
      ),
      borderColor: ringColor.withValues(alpha: 0.18),
      onTap: () => showOrderDetailSheet(
        context,
        order,
        allowRating: false,
        fetchLiveDetail: controller.isAuthenticated,
      ),
      child: Row(
        children: [
          NexusActivityRing(
            progress: resolveOrderWorkflowProgress(order.status),
            color: ringColor,
            size: 78,
            strokeWidth: 9.5,
            centerIcon: CupertinoIcons.arrow_up_right_circle,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Order in Progress', style: NexusTextStyles.caption()),
                    StatusPill.forOrderStatus(order.status),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  order.code,
                  style: NexusTextStyles.monoCode(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${order.planName} · ${formatLineCount(order.connectionCount)}',
                  style: NexusTextStyles.bodyMedium(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        orderWorkflowNextCue(order.status),
                        style: NexusTextStyles.caption(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const BentoChevronCircle(),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildServiceSummaryHero({
    required int activeCount,
    required int totalConnections,
    required int suspendedCount,
    required int terminatedCount,
    required List<String> serviceTypes,
    required double totalDue,
    bool isSuspended = false,
  }) {
    final hasBalanceDue = totalDue > 0;
    final allActive =
        totalConnections > 0 && activeCount == totalConnections;
    final ringColor = hasBalanceDue
        ? NexusColors.dangerText
        : (allActive ? NexusColors.successText : NexusColors.warningText);
    final gradientColors = hasBalanceDue
        ? const [Color(0xFFFFF6F5), Color(0xFFFFFFFF)]
        : (allActive
            ? const [Color(0xFFF3FCF6), Color(0xFFFFFFFF)]
            : const [Color(0xFFFFFAF2), Color(0xFFFFFFFF)]);
    final progress = totalConnections > 0
        ? (activeCount / totalConnections).clamp(0.15, 1.0)
        : 1.0;
    final otherInactive =
        totalConnections - activeCount - suspendedCount - terminatedCount;
    final inactiveParts = <String>[
      if (suspendedCount > 0)
        '$suspendedCount ${suspendedCount == 1 ? 'line' : 'lines'} suspended',
      if (terminatedCount > 0)
        '$terminatedCount ${terminatedCount == 1 ? 'line' : 'lines'} terminated',
      if (otherInactive > 0)
        '$otherInactive ${otherInactive == 1 ? 'line' : 'lines'} inactive',
    ];

    return BentoCard(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: gradientColors,
      ),
      borderColor: ringColor.withValues(alpha: 0.18),
      onTap: hasBalanceDue ? () => context.go('/customer/bills') : null,
      child: Row(
        children: [
          NexusActivityRing(
            progress: progress,
            color: ringColor,
            size: 76,
            strokeWidth: 9.5,
            centerIcon: hasBalanceDue
                ? CupertinoIcons.creditcard_fill
                : (allActive
                    ? CupertinoIcons.checkmark_alt
                    : CupertinoIcons.exclamationmark),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Active Services', style: NexusTextStyles.caption()),
                    StatusPill(
                      label: allActive
                          ? 'All Active'
                          : '$activeCount/$totalConnections Active',
                      backgroundColor: allActive
                          ? NexusColors.successBg
                          : NexusColors.warningBg,
                      textColor: allActive
                          ? NexusColors.successText
                          : NexusColors.warningText,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '$activeCount Active ${activeCount == 1 ? 'Line' : 'Lines'}',
                  style: NexusTextStyles.sectionTitle().copyWith(fontSize: 19),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (serviceTypes.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    serviceTypes.join(' · '),
                    style: NexusTextStyles.caption(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (hasBalanceDue && inactiveParts.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    inactiveParts.join(' · '),
                    style: NexusTextStyles.caption(
                      color: NexusColors.warningText,
                    ).copyWith(fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        hasBalanceDue
                            ? (isSuspended
                                ? '${formatUsd(totalDue)} due · View bills'
                                : '${formatUsd(totalDue)} due · Tap to pay')
                            : (inactiveParts.isNotEmpty
                                ? '${inactiveParts.join(', ')} · All bills settled'
                                : 'All bills settled'),
                        style: NexusTextStyles.caption(
                          color: hasBalanceDue
                              ? NexusColors.dangerText
                              : (inactiveParts.isNotEmpty
                                  ? NexusColors.warningText
                                  : NexusColors.successText),
                        ).copyWith(fontWeight: FontWeight.w600),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (hasBalanceDue) ...[
                      const SizedBox(width: 8),
                      const BentoChevronCircle(),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = NexusScope.of(context);
    final isSuspended = controller.isCustomerSuspended;
    final session = controller.session;
    final subtitle = session.isAuthenticated
        ? '${session.customerCode ?? 'Customer'} · ${session.displayName ?? session.username ?? ''}'
        : 'Customer Portal';

    final inProgressOrder = _pickInProgressOrder(_orders);
    final activeConnections =
        _connections.where((c) => c.status == 'Active').toList();
    final suspendedCount = _connections
        .where((c) => c.status == 'TemporarilyInactive')
        .length;
    final terminatedCount = _connections
        .where((c) => c.status == 'PermanentlyInactive')
        .length;
    final serviceTypeLabels = <String>[
      for (final type in const [
        ServiceType.broadband,
        ServiceType.dialUp,
        ServiceType.landline,
      ])
        if ((activeConnections.isNotEmpty ? activeConnections : _connections)
            .any((c) => c.type == type))
          type.label,
    ];

    final payableAccounts = _billing.where((a) => a.isPayable).toList();
    final totalDue =
        payableAccounts.fold<double>(0.0, (sum, b) => sum + b.currentDue);
    final latestInvoice = payableAccounts
        .map((b) => b.latestInvoiceNumber)
        .whereType<String>()
        .firstOrNull;

    final billedOrderCodes = _billing.map((b) => b.orderCode).toSet();
    final unbilledDepositHeld = _orders
        .where(
          (o) =>
              !billedOrderCodes.contains(o.code) &&
              o.status != 'Cancelled' &&
              o.status != 'NotFeasible',
        )
        .fold<double>(0.0, (sum, o) => sum + o.depositCollected);
    final totalDepositHeld = _deposits.isNotEmpty
        ? _deposits.fold<double>(0.0, (sum, d) => sum + d.balanceHeld)
        : _billing.fold<double>(0.0, (sum, b) => sum + b.depositHeld) +
            unbilledDepositHeld;
    final maxDiscount = _deposits.isNotEmpty
        ? _deposits
            .map((d) => d.bulkDiscountPercent)
            .reduce((a, b) => a > b ? a : b)
        : (_orders.isEmpty
            ? 0
            : _orders
                .map((o) => o.bulkDiscountPercent)
                .reduce((a, b) => a > b ? a : b));

    return RefreshIndicator(
      color: NexusColors.customerAccent,
      onRefresh: _syncData,
      child: NexusScrollBody(
        children: [
          NexusPageHeader(
            title: 'Overview',
            subtitle: subtitle,
            role: NexusRole.customer,
          ),
          if (isSuspended) ...[
            const _AccountSuspendedBanner(),
            const SizedBox(height: 12),
          ],
          if (_loading && _orders.isEmpty && _connections.isEmpty) ...[
            const BentoLoadingCard(),
            const SizedBox(height: 12),
          ],
          if (_error != null) ...[
            BentoErrorCard(
              title: 'Could not refresh overview',
              message: _error!,
              onRetry: _syncData,
            ),
            const SizedBox(height: 12),
          ],

          // 1. Context-Aware Smart Hero
          if (inProgressOrder != null)
            _buildInProgressOrderHero(inProgressOrder, controller)
          else if (_connections.isNotEmpty)
            _buildServiceSummaryHero(
              activeCount: activeConnections.length,
              totalConnections: _connections.length,
              suspendedCount: suspendedCount,
              terminatedCount: terminatedCount,
              serviceTypes: serviceTypeLabels,
              totalDue: totalDue,
              isSuspended: isSuspended,
            )
          else if (_orders.isNotEmpty)
            _buildInProgressOrderHero(_orders.first, controller)
          else if (!_loading && _error == null)
            const BentoEmptyCard(
              icon: CupertinoIcons.antenna_radiowaves_left_right,
              iconColor: NexusColors.customerAccent,
              iconBackground: NexusColors.successBg,
              title: 'No Active Services',
              subtitle:
                  'Visit a Nexus retail store to place a new service order.',
            ),
          const SizedBox(height: 12),

          // 2. 2-Column Financial Bento Metrics
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: BentoMetricTile(
                    title: 'Current Due',
                    value: formatUsd(totalDue),
                    subtitle: latestInvoice ??
                        (_billing.isEmpty
                            ? 'No active bills'
                            : 'All billed settled'),
                    accentColor: totalDue > 0
                        ? NexusColors.dangerText
                        : NexusColors.successText,
                    onTap: () => context.go('/customer/bills'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: BentoMetricTile(
                    title: 'Deposit Held',
                    value: formatUsd(totalDepositHeld),
                    subtitle: maxDiscount > 0
                        ? '$maxDiscount% bulk off'
                        : (_deposits.isNotEmpty
                            ? '${_deposits.length} ${_deposits.length == 1 ? 'order' : 'orders'} · View'
                            : 'Security deposit'),
                    accentColor: NexusColors.publicAccent,
                    onTap: () => _showDepositsSummarySheet(totalDepositHeld),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 3. My Connections Grouped Bento Card
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 4, bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('MY CONNECTIONS', style: NexusTextStyles.eyebrow()),
                ),
                Text(
                  '${_connections.length}',
                  style: NexusTextStyles.monoCode(
                    fontSize: 12,
                    color: NexusColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (_connections.isNotEmpty)
            BentoCard(
              padding: EdgeInsets.zero,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < _connections.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 64),
                    _ConnectionOverviewRow(
                      connection: _connections[i],
                      icon: _serviceIcon(_connections[i].type),
                      accent: _serviceAccent(_connections[i].type),
                      hasPendingPlanChange:
                          _pendingPlanChangeFor(_connections[i]) != null,
                      onTap: () => _openConnectionOrder(_connections[i]),
                    ),
                  ],
                ],
              ),
            )
          else if (!_loading && _error == null)
            const BentoEmptyCard(
              icon: CupertinoIcons.wifi,
              iconColor: NexusColors.customerAccent,
              iconBackground: NexusColors.successBg,
              title: 'No Connected Lines Yet',
              subtitle:
                  'Active Broadband, Dial-Up, and Landline services appear here once installed.',
            ),

          // 4. Plan Changes Grouped Bento Card (shown when requests exist)
          if (_planChanges.isNotEmpty) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 4, bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child:
                        Text('PLAN CHANGES', style: NexusTextStyles.eyebrow()),
                  ),
                  Text(
                    '${_planChanges.length}',
                    style: NexusTextStyles.monoCode(
                      fontSize: 12,
                      color: NexusColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            BentoCard(
              padding: EdgeInsets.zero,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < _planChanges.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    _PlanChangeOverviewRow(
                      request: _planChanges[i],
                      onTap: () => _showPlanChangeDetailSheet(_planChanges[i]),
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
}

class _ConnectionOverviewRow extends StatelessWidget {
  const _ConnectionOverviewRow({
    required this.connection,
    required this.icon,
    required this.accent,
    required this.hasPendingPlanChange,
    required this.onTap,
  });

  final ConnectionModel connection;
  final IconData icon;
  final Color accent;
  final bool hasPendingPlanChange;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, size: 19, color: accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    connection.planName,
                    style: NexusTextStyles.bodyMedium().copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatAccountId(connection.accountId),
                    style: NexusTextStyles.monoCode(
                      fontSize: 11.5,
                      color: NexusColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (hasPendingPlanChange) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Plan change pending',
                      style: NexusTextStyles.caption(
                        color: NexusColors.warningText,
                      ).copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusPill.forStatus(connection.status),
            const SizedBox(width: 6),
            const BentoChevronCircle(size: 24),
          ],
        ),
      ),
    );
  }
}

class _PlanChangeOverviewRow extends StatelessWidget {
  const _PlanChangeOverviewRow({
    required this.request,
    required this.onTap,
  });

  final PlanChangeRequestModel request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isApplied = request.status == 'Approved' &&
        request.currentPlanId != null &&
        request.targetPlanId != null &&
        request.currentPlanId == request.targetPlanId;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: NexusColors.publicAccent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                CupertinoIcons.arrow_2_circlepath,
                size: 17,
                color: NexusColors.publicAccent,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isApplied
                        ? 'Applied: ${request.targetPlanName}'
                        : '${request.currentPlanName} → ${request.targetPlanName}',
                    style: NexusTextStyles.bodyMedium().copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatAccountId(request.accountId),
                    style: NexusTextStyles.monoCode(
                      fontSize: 11.5,
                      color: NexusColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusPill.forStatus(request.status),
          ],
        ),
      ),
    );
  }
}

class _DepositSummaryRow extends StatelessWidget {
  const _DepositSummaryRow({required this.deposit});

  final DepositLedgerModel deposit;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deposit.orderCode,
                      style: NexusTextStyles.monoCode(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${deposit.type.label} · ${formatLineCount(deposit.connectionCount)}',
                      style: NexusTextStyles.caption(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatUsd(deposit.balanceHeld),
                    style: NexusTextStyles.monoCode(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: NexusColors.publicAccent,
                    ),
                  ),
                  const SizedBox(height: 4),
                  StatusPill.forStatus(deposit.status),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: NexusColors.surfaceMuted,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _DepositBreakdownCell(
                    label: 'Required',
                    value: formatUsd(deposit.requiredAmount),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _DepositBreakdownCell(
                    label: 'Collected',
                    value: formatUsd(deposit.collectedAmount),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _DepositBreakdownCell(
                    label: 'Refundable',
                    value: formatUsd(deposit.refundableAmount),
                    accentColor: deposit.refundableAmount > 0
                        ? NexusColors.warningText
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DepositBreakdownCell extends StatelessWidget {
  const _DepositBreakdownCell({
    required this.label,
    required this.value,
    this.accentColor,
  });

  final String label;
  final String value;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: NexusTextStyles.caption(color: NexusColors.textTertiary)
              .copyWith(fontSize: 11),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: NexusTextStyles.monoCode(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: accentColor ?? NexusColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _AccountSuspendedBanner extends StatelessWidget {
  const _AccountSuspendedBanner();

  @override
  Widget build(BuildContext context) {
    return BentoCard(
      padding: const EdgeInsets.all(14),
      backgroundColor: NexusColors.warningBg,
      borderColor: NexusColors.warningText.withValues(alpha: 0.28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              CupertinoIcons.exclamationmark_triangle_fill,
              size: 18,
              color: NexusColors.warningText,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Account Suspended',
                  style: NexusTextStyles.cardTitle(
                    color: NexusColors.warningText,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Your subscriber account is suspended in read-only mode. Profile edits, online payments, plan changes, and ratings are disabled until an administrator reactivates your account.',
                  style: NexusTextStyles.caption(
                    color: NexusColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailMetaRow extends StatelessWidget {
  const _DetailMetaRow(this.label, this.value, {this.mono = false});

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label, style: NexusTextStyles.caption())),
        const SizedBox(width: 10),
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
