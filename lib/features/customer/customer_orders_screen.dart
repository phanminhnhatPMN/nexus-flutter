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
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';

enum _CustomerOrderTab { active, other }

enum _OtherOrderStatusFilter {
  all,
  inProgress,
  suspended,
  terminated,
  cancelled,
}

/// Customer Orders & Service Rating (1–5 stars) list with compact Apple-clean cards,
/// 2 primary tabs (`Active` | `Inactive & Pending`), and 1-tap status filter chips.
class CustomerOrdersScreen extends StatefulWidget {
  const CustomerOrdersScreen({super.key});

  @override
  State<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends State<CustomerOrdersScreen> {
  static const Set<String> _nonInProgressStatuses = <String>{
    'Connected',
    'Active',
    'Cancelled',
    'NotFeasible',
    'TemporarilyInactive',
    'PermanentlyInactive',
  };

  List<OrderModel> _orders = const [];
  final Map<String, ConnectionModel> _connectionsByOrder = {};
  final Map<String, ConnectionModel> _connectionsByAccount = {};
  List<PlanChangeRequestModel> _planChanges = const [];
  List<ServicePlanModel> _plans = const [];
  final Map<String, OrderFeedbackItem> _feedbackByCode = {};
  final Set<String> _ratedCodes = {};
  _CustomerOrderTab _tab = _CustomerOrderTab.active;
  _OtherOrderStatusFilter _otherFilter = _OtherOrderStatusFilter.all;
  bool _userPickedTab = false;

  bool _loading = false;
  String? _error;

  int? _lastDataVersion;
  String? _lastUsername;
  bool? _lastAuth;
  NexusRole? _lastRole;
  String? _lastHandledFocusKey;
  String? _pendingFocusOrderCode;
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
        _loadData(resetCache: userChanged);
      });
    }

    final uri = GoRouterState.of(context).uri;
    if (uri.path == '/customer/orders') {
      final queryOrder = uri.queryParameters['order']?.trim();
      final querySeq = uri.queryParameters['seq']?.trim() ?? '';
      final focusKey = (queryOrder != null && queryOrder.isNotEmpty)
          ? '${queryOrder.toUpperCase()}#$querySeq'
          : null;
      if (focusKey != null && focusKey != _lastHandledFocusKey) {
        _lastHandledFocusKey = focusKey;
        _pendingFocusOrderCode = queryOrder!.toUpperCase();
        if (!changed && !_loading && _orders.isNotEmpty) {
          Future.microtask(() {
            if (mounted) _tryConsumePendingFocus();
          });
        }
      }
    }
  }

  Future<void> _loadData({bool resetCache = false}) async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.customer) {
      _loadSeq++;
      setState(() {
        _orders = const [];
        _connectionsByOrder.clear();
        _connectionsByAccount.clear();
        _planChanges = const [];
        _plans = const [];
        _feedbackByCode.clear();
        _ratedCodes.clear();
        _tab = _CustomerOrderTab.active;
        _otherFilter = _OtherOrderStatusFilter.all;
        _userPickedTab = false;
        _lastHandledFocusKey = null;
        _pendingFocusOrderCode = null;
        _loading = false;
        _error = null;
      });
      return;
    }

    final seq = ++_loadSeq;
    setState(() {
      if (resetCache) {
        _orders = const [];
        _connectionsByOrder.clear();
        _connectionsByAccount.clear();
        _planChanges = const [];
        _plans = const [];
        _feedbackByCode.clear();
        _ratedCodes.clear();
        _tab = _CustomerOrderTab.active;
        _otherFilter = _OtherOrderStatusFilter.all;
        _userPickedTab = false;
      }
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait<dynamic>([
        controller.repository.listCustomerOrders(),
        controller.repository
            .listCustomerConnections()
            .catchError((_) => const <ConnectionModel>[]),
        controller.repository
            .listCustomerPlanChanges()
            .catchError((_) => const <PlanChangeRequestModel>[]),
        controller.repository
            .listPublicPlans()
            .catchError((_) => const <ServicePlanModel>[]),
      ]);
      final orders = results[0] as List<OrderModel>;
      final connections = results[1] as List<ConnectionModel>;
      final planChanges = results[2] as List<PlanChangeRequestModel>;
      final plans = (results[3] as List<ServicePlanModel>)
          .where((p) => p.active)
          .toList();
      if (!mounted || seq != _loadSeq) return;

      // Hydrate feedback on rated live Connected orders so stars & comment render cleanly.
      final connectedWithFeedback = orders
          .where(
            (o) =>
                o.status == 'Connected' &&
                o.hasFeedback &&
                o.feedbackRating == null,
          )
          .toList();
      final hydratedFeedback = <String, OrderFeedbackItem>{};
      if (connectedWithFeedback.isNotEmpty) {
        final detailResults = await Future.wait(
          connectedWithFeedback.map(
            (o) => controller.repository
                .getCustomerOrderDetail(o.code)
                .then<OrderDetailModel?>((d) => d)
                .catchError((_) => null),
          ),
        );
        for (final detail in detailResults) {
          if (detail != null && detail.feedback.isNotEmpty) {
            hydratedFeedback[detail.order.code] = detail.feedback.first;
          }
        }
      }

      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _orders = orders;
        _connectionsByOrder
          ..clear()
          ..addEntries(
            connections
                .where((c) => c.orderCode.trim().isNotEmpty)
                .map((c) => MapEntry(c.orderCode.trim().toUpperCase(), c)),
          );
        _connectionsByAccount
          ..clear()
          ..addEntries(
            connections
                .where((c) => c.accountId.trim().isNotEmpty)
                .map((c) => MapEntry(c.accountId.trim().toUpperCase(), c)),
          );
        _planChanges = planChanges;
        _plans = plans;
        if (resetCache) {
          _feedbackByCode.clear();
        }
        _feedbackByCode.addAll(hydratedFeedback);
        if (!_userPickedTab && _pendingFocusOrderCode == null) {
          final hasActive = _orders.any(_isConnected);
          final hasOther = _orders.any((o) => !_isConnected(o));
          _tab = (!hasActive && hasOther)
              ? _CustomerOrderTab.other
              : _CustomerOrderTab.active;
        }
        _error = null;
      });
      _tryConsumePendingFocus(dataReady: true);
    } on NexusApiException catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _error = 'Unable to load orders.');
    } finally {
      if (mounted && seq == _loadSeq) {
        setState(() => _loading = false);
      }
    }
  }

  void _markRated(String orderCode) {
    if (!mounted) return;
    setState(() => _ratedCodes.add(orderCode));
  }

  PlanChangeRequestModel? _pendingPlanChangeFor(ConnectionModel? conn) {
    if (conn == null) return null;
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

  void _openOrderDetail(
    BuildContext context,
    OrderModel order,
    bool isAuthenticated,
  ) {
    final isSuspended = NexusScope.read(context).isCustomerSuspended;
    final matchedConnection = _connectionFor(order);
    final hasSubmittedFeedback =
        order.hasFeedback || _ratedCodes.contains(order.code);
    showOrderDetailSheet(
      context,
      order,
      connection: matchedConnection,
      connectionStatus: matchedConnection?.status,
      pendingPlanChange: _pendingPlanChangeFor(matchedConnection),
      availablePlans: _plans,
      allowPlanChange: !isSuspended && isAuthenticated && matchedConnection != null,
      allowRating: !isSuspended && !hasSubmittedFeedback,
      fetchLiveDetail: isAuthenticated,
      onUpdated: () => _markRated(order.code),
    );
  }

  void _tryConsumePendingFocus({bool dataReady = false}) {
    final targetCode = _pendingFocusOrderCode;
    if (targetCode == null || !mounted) return;
    OrderModel? match;
    for (final order in _orders) {
      if (order.code.trim().toUpperCase() == targetCode ||
          (order.accountId?.trim().toUpperCase() == targetCode)) {
        match = order;
        break;
      }
    }
    if (match == null) {
      if (dataReady) {
        _pendingFocusOrderCode = null;
      }
      return;
    }

    _pendingFocusOrderCode = null;
    final targetOrder = match;
    final isActive = _isConnected(targetOrder);
    setState(() {
      _userPickedTab = true;
      if (isActive) {
        _tab = _CustomerOrderTab.active;
      } else {
        _tab = _CustomerOrderTab.other;
        if (_isSuspended(targetOrder)) {
          _otherFilter = _OtherOrderStatusFilter.suspended;
        } else if (_isTerminated(targetOrder)) {
          _otherFilter = _OtherOrderStatusFilter.terminated;
        } else if (_isInProgress(targetOrder)) {
          _otherFilter = _OtherOrderStatusFilter.inProgress;
        } else if (_isCancelled(targetOrder)) {
          _otherFilter = _OtherOrderStatusFilter.cancelled;
        } else {
          _otherFilter = _OtherOrderStatusFilter.all;
        }
      }
    });

    final isAuthenticated = NexusScope.read(context).isAuthenticated;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _openOrderDetail(context, targetOrder, isAuthenticated);
    });
  }

  ConnectionModel? _connectionFor(OrderModel order) {
    final byOrder = _connectionsByOrder[order.code.trim().toUpperCase()];
    if (byOrder != null) return byOrder;
    final accountId = order.accountId?.trim();
    if (accountId != null && accountId.isNotEmpty) {
      return _connectionsByAccount[accountId.toUpperCase()];
    }
    return null;
  }

  /// Joins live Connection lifecycle status onto installed orders so suspended
  /// or terminated services never masquerade as green Connected cards.
  String _effectiveStatus(OrderModel order) {
    if (order.status == 'Connected') {
      final connStatus = _connectionFor(order)?.status;
      if (connStatus == 'TemporarilyInactive' ||
          connStatus == 'PermanentlyInactive') {
        return connStatus!;
      }
    }
    return order.status;
  }

  bool _isInProgress(OrderModel order) =>
      !_nonInProgressStatuses.contains(_effectiveStatus(order));

  bool _isConnected(OrderModel order) {
    final status = _effectiveStatus(order);
    return status == 'Connected' || status == 'Active';
  }

  bool _isSuspended(OrderModel order) =>
      _effectiveStatus(order) == 'TemporarilyInactive';

  bool _isTerminated(OrderModel order) =>
      _effectiveStatus(order) == 'PermanentlyInactive';

  bool _isCancelled(OrderModel order) {
    final status = _effectiveStatus(order);
    return status == 'Cancelled' || status == 'NotFeasible';
  }

  bool _matchesOtherFilter(OrderModel order) => switch (_otherFilter) {
        _OtherOrderStatusFilter.all => true,
        _OtherOrderStatusFilter.inProgress => _isInProgress(order),
        _OtherOrderStatusFilter.suspended => _isSuspended(order),
        _OtherOrderStatusFilter.terminated => _isTerminated(order),
        _OtherOrderStatusFilter.cancelled => _isCancelled(order),
      };

  String _otherFilterLabel(_OtherOrderStatusFilter filter) => switch (filter) {
        _OtherOrderStatusFilter.all => 'All',
        _OtherOrderStatusFilter.inProgress => 'In Progress',
        _OtherOrderStatusFilter.suspended => 'Suspended',
        _OtherOrderStatusFilter.terminated => 'Terminated',
        _OtherOrderStatusFilter.cancelled => 'Cancelled',
      };

  (Color fg, Color bg) _otherFilterPalette(_OtherOrderStatusFilter filter) =>
      switch (filter) {
        _OtherOrderStatusFilter.all => (
            NexusColors.readableAccent(NexusColors.customerAccent),
            NexusColors.successBg,
          ),
        _OtherOrderStatusFilter.inProgress => (
            NexusColors.infoText,
            NexusColors.infoBg,
          ),
        _OtherOrderStatusFilter.suspended => (
            NexusColors.warningText,
            NexusColors.warningBg,
          ),
        _OtherOrderStatusFilter.terminated ||
        _OtherOrderStatusFilter.cancelled =>
          (NexusColors.dangerText, NexusColors.dangerBg),
      };

  Widget _buildOtherStatusFilterBar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (var i = 0; i < _OtherOrderStatusFilter.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Builder(
              builder: (context) {
                final filter = _OtherOrderStatusFilter.values[i];
                final selected = _otherFilter == filter;
                final (fg, bg) = _otherFilterPalette(filter);
                return Material(
                  color: selected ? bg : NexusColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      if (!selected) {
                        HapticFeedback.selectionClick();
                        setState(() => _otherFilter = filter);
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
                        _otherFilterLabel(filter),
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

  (String title, String subtitle) _emptyFilterCopy() {
    if (_tab == _CustomerOrderTab.active) {
      return (
        'No active orders',
        'Active connected lines appear here once installation is completed.',
      );
    }
    return switch (_otherFilter) {
      _OtherOrderStatusFilter.all => (
          'No inactive or pending orders',
          'All of your service orders are currently active.',
        ),
      _OtherOrderStatusFilter.inProgress => (
          'No orders in progress',
          'None of your orders are currently in provisioning.',
        ),
      _OtherOrderStatusFilter.suspended => (
          'No suspended orders',
          'None of your service lines are temporarily suspended.',
        ),
      _OtherOrderStatusFilter.terminated => (
          'No terminated orders',
          'None of your service lines have been permanently closed.',
        ),
      _OtherOrderStatusFilter.cancelled => (
          'No cancelled orders',
          'None of your orders were cancelled or marked not feasible.',
        ),
    };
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

  @override
  Widget build(BuildContext context) {
    final controller = NexusScope.of(context);
    final isSuspended = controller.isCustomerSuspended;
    final activeOrders = _orders.where(_isConnected).toList();
    final otherOrders = _orders.where((o) => !_isConnected(o)).toList();
    final visibleOrders = _tab == _CustomerOrderTab.active
        ? activeOrders
        : otherOrders.where(_matchesOtherFilter).toList();
    final (emptyTitle, emptySubtitle) = _emptyFilterCopy();

    return RefreshIndicator(
      color: NexusColors.customerAccent,
      onRefresh: _loadData,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'My Orders',
            subtitle: 'Track your service orders & progress',
            role: NexusRole.customer,
          ),
          if (isSuspended) ...[
            BentoCard(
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
                          'Your subscriber account is suspended in read-only mode. Plan change requests and installation ratings are disabled until an administrator reactivates your account.',
                          style: NexusTextStyles.caption(
                            color: NexusColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          NexusSegmentedPill<_CustomerOrderTab>(
            values: _CustomerOrderTab.values,
            selected: _tab,
            accentColor: NexusColors.customerAccent,
            labelBuilder: (tab) => switch (tab) {
              _CustomerOrderTab.active => 'Active (${activeOrders.length})',
              _CustomerOrderTab.other =>
                'Inactive & Pending (${otherOrders.length})',
            },
            onChanged: (next) => setState(() {
              _tab = next;
              _userPickedTab = true;
            }),
          ),
          if (_tab == _CustomerOrderTab.other && _orders.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildOtherStatusFilterBar(),
          ],
          const SizedBox(height: 12),
          if (_loading && _orders.isEmpty) ...[
            const BentoLoadingCard(),
            const SizedBox(height: 12),
          ],
          if (_error != null) ...[
            BentoErrorCard(
              title: 'Could not load orders',
              message: _error!,
              onRetry: _loadData,
            ),
            const SizedBox(height: 12),
          ],
          if (_orders.isEmpty && !_loading && _error == null)
            const BentoEmptyCard(
              icon: CupertinoIcons.cube_box,
              iconColor: NexusColors.customerAccent,
              iconBackground: NexusColors.successBg,
              title: 'No service orders yet',
              subtitle:
                  'Visit a Nexus retail store to place a new service order.',
            )
          else if (visibleOrders.isEmpty && !_loading && _error == null)
            BentoEmptyCard(
              icon: CupertinoIcons.cube_box,
              iconColor: NexusColors.customerAccent,
              iconBackground: NexusColors.successBg,
              title: emptyTitle,
              subtitle: emptySubtitle,
            )
          else
            for (final order in visibleOrders) ...[
              _buildOrderCard(
                context,
                order,
                controller.isAuthenticated,
                isSuspended,
              ),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  Widget _buildOrderCard(
    BuildContext context,
    OrderModel order,
    bool isAuthenticated,
    bool isSuspended,
  ) {
    final hydrated = _feedbackByCode[order.code];
    final effectiveRating = order.feedbackRating ?? hydrated?.rating;
    final effectiveComment = order.feedbackComment ?? hydrated?.comment;
    final hasSubmittedFeedback =
        order.hasFeedback || _ratedCodes.contains(order.code);
    final matchedConnection = _connectionFor(order);
    final effectiveStatus = _effectiveStatus(order);
    final isHalted =
        effectiveStatus == 'NotFeasible' || effectiveStatus == 'Cancelled';
    final isTempSuspended = effectiveStatus == 'TemporarilyInactive';
    final isPermClosed = effectiveStatus == 'PermanentlyInactive';
    final isClosed = isTempSuspended || isPermClosed;
    final stepIndex = resolveOrderWorkflowStepIndex(effectiveStatus);
    final accent = _serviceAccent(order.type);

    return BentoCard(
      padding: const EdgeInsets.all(14),
      onTap: () => _openOrderDetail(context, order, isAuthenticated),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Compact Header: Service Icon + Plan/Status + full-width 1-line Meta
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _serviceIcon(order.type),
                  size: 19,
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            order.planName,
                            style: NexusTextStyles.cardTitle(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusPill.forOrderStatus(effectiveStatus),
                        const SizedBox(width: 6),
                        const BentoChevronCircle(size: 24),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            order.code,
                            style: NexusTextStyles.monoCode(
                              fontSize: 12,
                              color: NexusColors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            ' · ${formatLineCount(order.connectionCount)} · ${formatUsd(order.snapshotPrice)}/cycle',
                            style: NexusTextStyles.caption(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          // 2. Slim 8-Step Progress Bar (in-progress or halted orders only)
          if (effectiveStatus != 'Connected' && !isClosed) ...[
            const SizedBox(height: 11),
            Builder(
              builder: (context) {
                final safeStep = stepIndex < 0 ? 0 : stepIndex;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: isHalted ? 0.25 : (safeStep + 1) / 8.0,
                              minHeight: 4.5,
                              backgroundColor: NexusColors.surfaceMuted,
                              color: isHalted
                                  ? NexusColors.dangerText
                                  : NexusColors.customerAccent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isHalted
                              ? friendlyOrderStatusLabel(effectiveStatus)
                              : 'Step ${safeStep + 1} of 8',
                          style: NexusTextStyles.caption(
                            color: isHalted
                                ? NexusColors.dangerText
                                : NexusColors.customerAccent,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      orderWorkflowNextCue(effectiveStatus),
                      style: NexusTextStyles.caption(
                        color: isHalted
                            ? NexusColors.dangerText
                            : NexusColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                );
              },
            ),
          ],

          // 3. Extra Charges Strip (only when applicable)
          if (order.additionalChargeTotal > 0) ...[
            const SizedBox(height: 9),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: order.additionalChargePaid >= order.additionalChargeTotal
                    ? NexusColors.successBg
                    : NexusColors.warningBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    order.additionalChargePaid >= order.additionalChargeTotal
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.exclamationmark_circle_fill,
                    size: 13,
                    color:
                        order.additionalChargePaid >= order.additionalChargeTotal
                            ? NexusColors.successText
                            : NexusColors.warningText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Extra charges: ${formatUsd(order.additionalChargeTotal)} · Paid ${formatUsd(order.additionalChargePaid)}',
                      style: NexusTextStyles.caption(
                        color: order.additionalChargePaid >=
                                order.additionalChargeTotal
                            ? NexusColors.successText
                            : NexusColors.warningText,
                      ).copyWith(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // 4. Harmonized Compact Footer (Stars / Feedback Submitted / Compact Rate Chip)
          const Divider(height: 18),
          if (effectiveRating != null)
            Row(
              children: [
                for (var s = 0; s < 5; s++)
                  Icon(
                    s < effectiveRating
                        ? CupertinoIcons.star_fill
                        : CupertinoIcons.star,
                    size: 15,
                    color: NexusColors.retailAccent,
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    (effectiveComment != null && effectiveComment.isNotEmpty)
                        ? effectiveComment
                        : 'Feedback recorded',
                    style: NexusTextStyles.caption(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          else if (hasSubmittedFeedback)
            Row(
              children: [
                const Icon(
                  CupertinoIcons.checkmark_seal_fill,
                  size: 15,
                  color: NexusColors.successText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Feedback Submitted',
                    style: NexusTextStyles.caption(
                      color: NexusColors.successText,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            )
          else if (effectiveStatus == 'Connected')
            Row(
              children: [
                Expanded(
                  child: Text(
                    isSuspended
                        ? 'Ratings disabled while suspended'
                        : 'How was the installation?',
                    style: NexusTextStyles.caption(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Material(
                  color: isSuspended
                      ? NexusColors.surfaceMuted
                      : NexusColors.successBg,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: isSuspended
                        ? null
                        : () => showFeedbackRatingSheet(
                              context,
                              order,
                              onSubmitted: () => _markRated(order.code),
                            ),
                    borderRadius: BorderRadius.circular(999),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.star_fill,
                            size: 13,
                            color: isSuspended
                                ? NexusColors.textTertiary
                                : NexusColors.successText,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Rate',
                            style: NexusTextStyles.caption(
                              color: isSuspended
                                  ? NexusColors.textTertiary
                                  : NexusColors.successText,
                            ).copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            )
          else if (isTempSuspended)
            Text(
              (matchedConnection?.suspendReason != null &&
                      matchedConnection!.suspendReason!.trim().isNotEmpty)
                  ? 'Suspended · ${matchedConnection.suspendReason!.trim()}'
                  : 'Service temporarily suspended · Tap for details',
              style: NexusTextStyles.caption(color: NexusColors.warningText)
                  .copyWith(fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          else if (isPermClosed)
            Text(
              'Service permanently terminated · Tap for details',
              style: NexusTextStyles.caption(color: NexusColors.dangerText)
                  .copyWith(fontWeight: FontWeight.w600),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          else
            Text(
              'Tap to view timeline & details',
              style: NexusTextStyles.caption(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
  }
}
