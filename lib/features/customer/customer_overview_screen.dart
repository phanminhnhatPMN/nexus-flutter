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

/// Customer Portal Overview & Quick Order Lookup.
class CustomerOverviewScreen extends StatefulWidget {
  const CustomerOverviewScreen({super.key});

  @override
  State<CustomerOverviewScreen> createState() => _CustomerOverviewScreenState();
}

class _CustomerOverviewScreenState extends State<CustomerOverviewScreen> {
  final _trackController = TextEditingController();

  List<OrderModel> _orders = const [];
  List<BillingAccountModel> _billing = const [];
  List<DepositLedgerModel> _deposits = const [];
  OrderFeedbackItem? _primaryFeedback;
  bool _loading = false;
  bool _tracking = false;
  String? _error;

  int? _lastDataVersion;
  String? _lastUsername;
  bool? _lastAuth;
  NexusRole? _lastRole;
  int _loadSeq = 0;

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

  @override
  void dispose() {
    _trackController.dispose();
    super.dispose();
  }

  OrderModel? _pickPrimaryOrder(List<OrderModel> orders) {
    if (orders.isEmpty) return null;
    const inactiveOrDone = <String>{
      'Connected',
      'Active',
      'Cancelled',
      'NotFeasible',
      'TemporarilyInactive',
      'PermanentlyInactive',
    };
    return orders.firstWhere(
      (o) => !inactiveOrDone.contains(o.status),
      orElse: () => orders.firstWhere(
        (o) => o.status == 'Connected' || o.status == 'Active',
        orElse: () => orders.first,
      ),
    );
  }

  Future<void> _syncData({bool resetCache = false}) async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.customer) {
      _loadSeq++;
      setState(() {
        _orders = const [];
        _billing = const [];
        _deposits = const [];
        _primaryFeedback = null;
        _trackController.clear();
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
        _primaryFeedback = null;
        _trackController.clear();
      }
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait<dynamic>([
        controller.repository.listCustomerOrders(),
        controller.repository.listCustomerBilling(),
        controller.repository.listCustomerDeposits().catchError(
              (_) => const <DepositLedgerModel>[],
            ),
      ]);
      if (!mounted || seq != _loadSeq) return;
      final orders = results[0] as List<OrderModel>;
      final billing = results[1] as List<BillingAccountModel>;
      final deposits = results[2] as List<DepositLedgerModel>;

      OrderFeedbackItem? primaryFeedback;
      final primary = _pickPrimaryOrder(orders);
      if (primary != null &&
          primary.status == 'Connected' &&
          primary.feedbackRating == null) {
        try {
          final detail =
              await controller.repository.getCustomerOrderDetail(primary.code);
          if (detail.feedback.isNotEmpty) {
            primaryFeedback = detail.feedback.first;
          }
        } catch (_) {
          // Non-fatal fallback if detail fetch fails.
        }
      }

      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _orders = orders;
        _billing = billing;
        _deposits = deposits;
        _primaryFeedback = primaryFeedback;
        if (_trackController.text.trim().isEmpty && orders.isNotEmpty) {
          _trackController.text = orders.first.code;
        }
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

  Future<void> _trackOrder() async {
    if (_tracking) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.customer) {
      return;
    }

    final q = _trackController.text.trim().toUpperCase().replaceAll('-', '');
    if (q.isEmpty) {
      showNexusToast(context, 'Enter an Order ID to inspect.', isError: true);
      return;
    }

    setState(() => _tracking = true);
    try {
      var orderCode = q;
      if (q.length == 16) {
        final byAccount = _orders.where(
          (o) => o.accountId != null && o.accountId!.toUpperCase() == q,
        );
        if (byAccount.isNotEmpty) {
          orderCode = byAccount.first.code;
        } else {
          final tracked = await controller.repository.trackAccount(q);
          orderCode = tracked.orderId;
        }
      }
      final detail =
          await controller.repository.getCustomerOrderDetail(orderCode);
      if (!mounted) return;
      await showOrderDetailSheet(
        context,
        detail.order,
        detail: detail,
        allowRating: true,
      );
    } on NexusApiException catch (e) {
      if (!mounted) return;
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      showNexusToast(context, 'Unable to load order $q.', isError: true);
    } finally {
      if (mounted) {
        setState(() => _tracking = false);
      }
    }
  }

  double _orderProgress(String status) => resolveOrderWorkflowProgress(status);

  @override
  Widget build(BuildContext context) {
    final controller = NexusScope.of(context);
    final session = controller.session;
    final subtitle = session.isAuthenticated
        ? '${session.customerCode ?? 'Customer'} · ${session.displayName ?? session.username ?? ''}'
        : 'Customer Portal';

    final primaryOrder = _pickPrimaryOrder(_orders);
    final primaryRating =
        primaryOrder?.feedbackRating ?? _primaryFeedback?.rating;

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
        : _billing.fold<double>(
              0.0,
              (sum, b) => sum + b.depositHeld,
            ) +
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
          if (_loading && _orders.isEmpty) ...[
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

          // Active Order Hero Ring Card
          if (primaryOrder != null)
            Builder(
              builder: (context) {
                final normalized = primaryOrder.status;
                final Color ringColor;
                final List<Color> gradientColors;
                if (normalized == 'Connected') {
                  ringColor = NexusColors.successText;
                  gradientColors = const [
                    Color(0xFFF4FCF6),
                    Color(0xFFFFFFFF),
                  ];
                } else if (normalized == 'NotFeasible' ||
                    normalized == 'Cancelled') {
                  ringColor = NexusColors.dangerText;
                  gradientColors = const [
                    Color(0xFFFFF5F4),
                    Color(0xFFFFFFFF),
                  ];
                } else if (normalized == 'TemporarilyInactive' ||
                    normalized == 'PermanentlyInactive') {
                  ringColor = NexusColors.warningText;
                  gradientColors = const [
                    Color(0xFFFFFAF2),
                    Color(0xFFFFFFFF),
                  ];
                } else {
                  ringColor = NexusColors.customerAccentBright;
                  gradientColors = const [
                    Color(0xFFF5FAFF),
                    Color(0xFFFFFFFF),
                  ];
                }
                return BentoCard(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: gradientColors,
                  ),
                  borderColor: ringColor.withValues(alpha: 0.18),
                  onTap: () => showOrderDetailSheet(
                    context,
                    primaryOrder,
                    allowRating: true,
                    fetchLiveDetail: controller.isAuthenticated,
                  ),
                  child: Row(
                    children: [
                      NexusActivityRing(
                        progress: _orderProgress(primaryOrder.status),
                        color: ringColor,
                        size: 82,
                        strokeWidth: 10,
                        centerIcon: primaryOrder.status == 'Connected'
                            ? CupertinoIcons.checkmark_alt
                            : CupertinoIcons.arrow_up_right_circle,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  primaryOrder.status == 'Connected'
                                      ? 'Active Order'
                                      : 'Latest Order',
                                  style: NexusTextStyles.caption(),
                                ),
                                StatusPill.forOrderStatus(primaryOrder.status),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              primaryOrder.code,
                              style: NexusTextStyles.monoCode(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${primaryOrder.planName} · ${formatLineCount(primaryOrder.connectionCount)}',
                              style: NexusTextStyles.bodyMedium(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: primaryRating != null
                                      ? Row(
                                          children: [
                                            for (var i = 0; i < 5; i++)
                                              Icon(
                                                i < primaryRating
                                                    ? CupertinoIcons.star_fill
                                                    : CupertinoIcons.star,
                                                size: 14,
                                                color: NexusColors.retailAccent,
                                              ),
                                            const SizedBox(width: 6),
                                            Flexible(
                                              child: Text(
                                                'Rated $primaryRating/5',
                                                style: NexusTextStyles.caption(),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        )
                                      : Text(
                                          primaryOrder.status == 'Connected'
                                              ? 'Tap to view details or rate service'
                                              : orderWorkflowNextCue(
                                                  primaryOrder.status,
                                                ),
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
              },
            )
          else if (!_loading && _error == null)
            const BentoEmptyCard(
              icon: CupertinoIcons.cube_box,
              iconColor: NexusColors.customerAccent,
              iconBackground: NexusColors.successBg,
              title: 'No Active Orders',
              subtitle: 'Visit a Nexus retail store to place a new service order.',
            ),
          const SizedBox(height: 12),

          // 2-Column Bento Metrics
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
                        : 'Security deposit',
                    accentColor: NexusColors.publicAccent,
                    onTap: () => context.go(
                      (_billing.isEmpty && _orders.isNotEmpty)
                          ? '/customer/orders'
                          : '/customer/bills',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Compact 1-Row Order Tracker
          BentoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Track Order', style: NexusTextStyles.cardTitle()),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _trackController,
                        builder: (context, value, _) {
                          return TextField(
                            controller: _trackController,
                            style: NexusTextStyles.monoCode(fontSize: 14.5),
                            textInputAction: TextInputAction.search,
                            textCapitalization: TextCapitalization.characters,
                            autocorrect: false,
                            onSubmitted: (_) => _trackOrder(),
                            decoration: InputDecoration(
                              hintText: 'Order ID or Account ID',
                              prefixIcon: const Icon(
                                CupertinoIcons.search,
                                size: 18,
                              ),
                              suffixIcon: value.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear',
                                      onPressed: () => _trackController.clear(),
                                      icon: const Icon(
                                        CupertinoIcons.xmark_circle_fill,
                                        size: 17,
                                        color: NexusColors.textTertiary,
                                      ),
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: NexusColors.customerAccent
                                .withValues(alpha: 0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: FilledButton(
                        onPressed: _tracking ? null : _trackOrder,
                        style: FilledButton.styleFrom(
                          backgroundColor: NexusColors.customerAccent,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                          shape: const CircleBorder(),
                        ),
                        child: _tracking
                            ? const CupertinoActivityIndicator(
                                radius: 9,
                                color: Colors.white,
                              )
                            : const Icon(CupertinoIcons.arrow_right, size: 20),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
