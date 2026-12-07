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
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';

/// Retail Orders & Customer Requests screen: 1-step walk-in order creation, online request confirmation, stage payments, and cancellation.
class RetailOrdersScreen extends StatefulWidget {
  const RetailOrdersScreen({super.key});

  @override
  State<RetailOrdersScreen> createState() => _RetailOrdersScreenState();
}

class _RetailOrdersScreenState extends State<RetailOrdersScreen> {
  String _tab = 'orders';
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  String? _autoConfirmWarning;
  int _loadSeq = 0;
  int? _confirmingRequestId;

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;

  List<ServiceRequestModel> _requests = const [];
  List<OrderModel> _orders = const [];
  Map<String, OrderWorkflowModel> _pendingFinalWorkflows = const {};
  List<CustomerModel> _customers = const [];
  List<ServicePlanModel> _plans = const [];
  List<PublicEquipmentModel> _equipment = const [];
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
            _requests = const [];
            _orders = const [];
            _pendingFinalWorkflows = const {};
            _customers = const [];
            _loading = false;
            _hasLoaded = false;
            _error = null;
            _autoConfirmWarning = null;
          });
        });
      } else {
        Future.microtask(() {
          if (!mounted) return;
          if (userChanged) {
            _hasLoaded = false;
            _error = null;
            _autoConfirmWarning = null;
          }
          _load();
        });
      }
    }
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
        repo.listPendingRequests(),
        repo.listOrders(),
        repo.listCustomers(),
        repo.listPlans(),
        repo.listPublicEquipment(),
        _cities.isEmpty ? repo.listCities() : Future.value(_cities),
      ]);
      if (!mounted || seq != _loadSeq) return;

      final orders = results[1] as List<OrderModel>;
      final finalBillingOrders = orders
          .where((o) =>
              o.status == 'PendingFinalBilling' &&
              roundUsd(o.additionalChargeTotal - o.additionalChargePaid) > 0)
          .toList();

      final workflowsMap = <String, OrderWorkflowModel>{};
      if (finalBillingOrders.isNotEmpty) {
        await Future.wait(
          finalBillingOrders.map((o) async {
            try {
              final wf = await repo.getOrderWorkflow(o.code);
              workflowsMap[o.code] = wf;
            } catch (_) {
              // Keep card usable even if single workflow detail fetch fails.
            }
          }),
        );
      }
      if (!mounted || seq != _loadSeq) return;

      setState(() {
        _requests = results[0] as List<ServiceRequestModel>;
        _orders = orders;
        _pendingFinalWorkflows = workflowsMap;
        _customers = results[2] as List<CustomerModel>;
        _plans = results[3] as List<ServicePlanModel>;
        _equipment = results[4] as List<PublicEquipmentModel>;
        _cities = results[5] as List<CityModel>;
        _loading = false;
        _hasLoaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      final msg = e is NexusApiException
          ? e.message
          : 'Could not load orders. Please try again.';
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

  String _cityLabel(String code) {
    for (final c in _cities) {
      if (c.code == code) return c.name;
    }
    return code;
  }

  Future<void> _confirmRequest(ServiceRequestModel req) async {
    if (_confirmingRequestId != null) return;
    final controller = NexusScope.read(context);
    final repo = controller.repository;
    setState(() => _confirmingRequestId = req.id);
    try {
      final order = await repo.confirmRequest(req.id);
      if (!mounted) {
        controller.notifyDataChanged();
        return;
      }
      if (_autoConfirmWarning != null) {
        setState(() => _autoConfirmWarning = null);
      }
      showNexusToast(
        context,
        'Confirmed REQ-#${req.id} → ${order.code}. Ready for deposit.',
      );
      await _onMutated();
    } catch (e) {
      if (mounted) {
        showNexusToast(
          context,
          e is NexusApiException
              ? e.message
              : 'Unable to confirm request. Please try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _confirmingRequestId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: NexusColors.retailAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          NexusPageHeader(
            title: 'Orders',
            subtitle: 'Walk-in orders & customer requests',
            role: NexusRole.retail,
            trailingAction: NexusHeaderActionPill(
              label: 'New Order',
              icon: CupertinoIcons.plus,
              color: NexusColors.retailAccent,
              onPressed: _showCreateOrderSheet,
            ),
          ),
          NexusSegmentedPill<String>(
            values: const ['orders', 'requests'],
            selected: _tab,
            accentColor: NexusColors.retailAccentText,
            labelBuilder: (v) => v == 'orders'
                ? 'Orders (${_orders.length})'
                : 'Requests (${_requests.length})',
            onChanged: (v) => setState(() => _tab = v),
          ),
          const SizedBox(height: 14),
          if (_autoConfirmWarning != null) ...[
            BentoCard(
              backgroundColor: NexusColors.warningBg,
              borderColor: NexusColors.warningText.withValues(alpha: 0.28),
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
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
                          'Order awaiting confirmation',
                          style: NexusTextStyles.bodyMedium(
                            color: NexusColors.warningText,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _autoConfirmWarning!,
                          style: NexusTextStyles.caption(
                            color: NexusColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Dismiss',
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        setState(() => _autoConfirmWarning = null),
                    icon: const Icon(
                      CupertinoIcons.xmark,
                      size: 16,
                      color: NexusColors.warningText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load orders',
              message: _error!,
              onRetry: _load,
            )
          else if (_tab == 'requests') ...[
            if (_requests.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.tray,
                iconColor: NexusColors.retailAccentText,
                iconBackground: NexusColors.warningBg,
                title: 'No pending requests',
                subtitle:
                    'Online customer requests appear here for confirmation; walk-in orders created here are confirmed immediately.',
              )
            else
              for (final req in _requests) ...[
                _RequestCard(
                  req: req,
                  cityLabel: _cityLabel(req.cityCode),
                  confirming: _confirmingRequestId == req.id,
                  onConfirm: () => _confirmRequest(req),
                ),
                const SizedBox(height: 12),
              ],
          ] else ...[
            if (_orders.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.bag,
                iconColor: NexusColors.retailAccentText,
                iconBackground: NexusColors.warningBg,
                title: 'No confirmed orders yet',
                subtitle: 'Tap + New Order to create a walk-in order.',
              )
            else
              for (final order in _orders) ...[
                _OrderCard(
                  order: order,
                  workflow: _pendingFinalWorkflows[order.code],
                  cityLabel: _cityLabel(order.cityCode),
                  onTap: () => showOrderDetailSheet(
                    context,
                    order,
                    fetchLiveDetail: true,
                    onUpdated: _onMutated,
                  ),
                  onSubmitDeposit: () => _showSubmitDepositSheet(order),
                  onSubmitExtraFee: () => _showSubmitExtraFeeSheet(order),
                  onCancelOrder: () => _showCancelOrderSheet(order),
                ),
                const SizedBox(height: 12),
              ],
          ],
        ],
      ),
    );
  }

  void _showCreateOrderSheet() {
    final activeCustomers = _customers
        .where((c) => c.status.toUpperCase() == 'ACTIVE')
        .toList(growable: false);
    final activePlans =
        _plans.where((p) => p.active).toList(growable: false);

    if (activeCustomers.isEmpty || activePlans.isEmpty) {
      showNexusToast(
        context,
        'Active customers and plans are required before creating an order.',
        isError: true,
      );
      return;
    }

    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Create Service Order',
      subtitle: 'Create and confirm a walk-in order in one step',
      child: _CreateOrderSheet(
        customers: activeCustomers,
        plans: activePlans,
        equipment: _equipment,
        onOrderCreated: (order, customerName) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          setState(() {
            _autoConfirmWarning = null;
            _tab = 'orders';
          });
          showNexusToast(
            context,
            'Order ${order.code} created for $customerName. Ready for deposit.',
          );
          await _onMutated();
        },
        onAutoConfirmFailed: (created, customerName, reason) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          setState(() {
            _tab = 'requests';
            _autoConfirmWarning =
                'Request #${created.id} for $customerName was saved, but automatic confirmation failed ($reason). Confirm it from Requests below.';
          });
          showNexusToast(
            context,
            'Request #${created.id} saved. Confirm manually in Requests.',
            isError: true,
          );
          await _onMutated();
        },
      ),
    );
  }

  void _showSubmitDepositSheet(OrderModel order) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Submit Security Deposit',
      subtitle: 'Order ${order.code} · ${order.customerName}',
      child: _SubmitDepositSheet(
        order: order,
        onSubmitted: (amount, isWaived) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(
            context,
            isWaived
                ? 'Submitted \$0.00 waiver for ${order.code}'
                : 'Submitted ${formatUsd(amount)} deposit for ${order.code}',
          );
          await _onMutated();
        },
      ),
    );
  }

  void _showSubmitExtraFeeSheet(OrderModel order) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Submit Extra Fee',
      subtitle: 'Order ${order.code} · ${order.customerName}',
      child: _SubmitExtraFeeSheet(
        order: order,
        onSubmitted: (amount) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(
            context,
            'Submitted extra fee ${formatUsd(amount)} for ${order.code}',
          );
          await _onMutated();
        },
      ),
    );
  }

  void _showCancelOrderSheet(OrderModel order) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Cancel Order ${order.code}',
      subtitle:
          '${order.customerName} · ${friendlyOrderStatusLabel(order.status)}',
      child: _CancelOrderSheet(
        orderCode: order.code,
        onCancelled: () async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(context, 'Cancelled order ${order.code}');
          await _onMutated();
        },
      ),
    );
  }
}

class _CreateOrderSheet extends StatefulWidget {
  const _CreateOrderSheet({
    required this.customers,
    required this.plans,
    required this.equipment,
    required this.onOrderCreated,
    required this.onAutoConfirmFailed,
  });

  final List<CustomerModel> customers;
  final List<ServicePlanModel> plans;
  final List<PublicEquipmentModel> equipment;
  final Future<void> Function(OrderModel order, String customerName)
      onOrderCreated;
  final Future<void> Function(
    ServiceRequestModel created,
    String customerName,
    String reason,
  ) onAutoConfirmFailed;

  @override
  State<_CreateOrderSheet> createState() => _CreateOrderSheetState();
}

class _CreateOrderSheetState extends State<_CreateOrderSheet> {
  late CustomerModel _selectedCustomer;
  late ServicePlanModel _selectedPlan;
  int? _selectedProductId;
  int _lines = 1;
  bool _hasLandline = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _selectedCustomer = widget.customers.first;
    _selectedPlan = widget.plans.first;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final controller = NexusScope.read(context);
    final repo = controller.repository;
    final customerId = _selectedCustomer.id;
    final customerName = _selectedCustomer.name;
    final planId = _selectedPlan.id;
    final hasLandline =
        _selectedPlan.type == ServiceType.dialUp && _hasLandline;
    final lines = _lines;
    final productId = _selectedProductId;

    setState(() => _submitting = true);

    ServiceRequestModel created;
    try {
      created = await repo.createRequest(
        customerId: customerId,
        planId: planId,
        hasNexusLandline: hasLandline,
        connectionCount: lines,
        requestedProductId: productId,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to create service order. Please try again.',
        isError: true,
      );
      return;
    }

    try {
      final order = await repo.confirmRequest(created.id);
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onOrderCreated(order, customerName);
    } catch (confirmErr) {
      if (mounted) {
        Navigator.of(context).pop();
      }
      final reason = confirmErr is NexusApiException
          ? confirmErr.message
          : 'unexpected error';
      await widget.onAutoConfirmFailed(
        created,
        customerName,
        reason,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final grossDeposit = _selectedPlan.type.standardDeposit * _lines;
    final waiverPct = bulkDepositDiscountPercent(_lines);
    final netDeposit = roundUsd(grossDeposit * (1 - waiverPct / 100.0));

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Customer', style: NexusTextStyles.caption()),
                const SizedBox(height: 6),
                DropdownButtonFormField<int>(
                  initialValue: _selectedCustomer.id,
                  isExpanded: true,
                  icon: const Icon(
                    CupertinoIcons.chevron_up_chevron_down,
                    size: 15,
                    color: NexusColors.textSecondary,
                  ),
                  dropdownColor: NexusColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  items: [
                    for (final c in widget.customers)
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(
                          '${c.code} · ${c.name}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (id) {
                          if (id != null) {
                            setState(() {
                              _selectedCustomer = widget.customers
                                  .firstWhere((c) => c.id == id);
                            });
                          }
                        },
                ),
                const SizedBox(height: 12),
                Text('Service Plan', style: NexusTextStyles.caption()),
                const SizedBox(height: 6),
                DropdownButtonFormField<int>(
                  initialValue: _selectedPlan.id,
                  isExpanded: true,
                  icon: const Icon(
                    CupertinoIcons.chevron_up_chevron_down,
                    size: 15,
                    color: NexusColors.textSecondary,
                  ),
                  dropdownColor: NexusColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  items: [
                    for (final p in widget.plans)
                      DropdownMenuItem(
                        value: p.id,
                        child: Text(
                          '${p.name} (${p.type.code}) · ${formatUsd(p.price)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (id) {
                          if (id != null) {
                            setState(() {
                              _selectedPlan =
                                  widget.plans.firstWhere((p) => p.id == id);
                            });
                          }
                        },
                ),
                const SizedBox(height: 12),
                Text('Preferred Modem / Router',
                    style: NexusTextStyles.caption()),
                const SizedBox(height: 6),
                DropdownButtonFormField<int?>(
                  initialValue: _selectedProductId,
                  isExpanded: true,
                  icon: const Icon(
                    CupertinoIcons.chevron_up_chevron_down,
                    size: 15,
                    color: NexusColors.textSecondary,
                  ),
                  dropdownColor: NexusColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('None / Choose later'),
                    ),
                    for (final eq in widget.equipment)
                      DropdownMenuItem<int?>(
                        value: eq.id,
                        child: Text(
                          '${eq.name} · ${formatUsd(eq.replacementPrice)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (id) => setState(() => _selectedProductId = id),
                ),
                if (_selectedPlan.type == ServiceType.dialUp) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: NexusColors.dialUpBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Existing Nexus Landline?',
                                style: NexusTextStyles.bodyMedium(
                                  color: NexusColors.dialUpText,
                                ),
                              ),
                              Text(
                                _hasLandline
                                    ? 'Technical checks Internet only'
                                    : 'If unchecked, Technical verifies landline during survey',
                                style: NexusTextStyles.caption(),
                              ),
                            ],
                          ),
                        ),
                        CupertinoSwitch(
                          value: _hasLandline,
                          onChanged: _submitting
                              ? null
                              : (v) => setState(() => _hasLandline = v),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text('Connection Lines', style: NexusTextStyles.caption()),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: NexusColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: (!_submitting && _lines > 1)
                            ? () => setState(() => _lines--)
                            : null,
                        icon: const Icon(CupertinoIcons.minus_circle, size: 20),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '$_lines line(s)',
                          style: NexusTextStyles.monoCode(fontSize: 15),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed:
                            _submitting ? null : () => setState(() => _lines++),
                        icon: const Icon(CupertinoIcons.plus_circle, size: 20),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const [1, 10, 15, 25, 51])
                      ChoiceChip(
                        label: Text('$preset'),
                        selected: _lines == preset,
                        showCheckmark: false,
                        shape: const StadiumBorder(),
                        selectedColor: NexusColors.warningBg,
                        side: BorderSide(
                          color: _lines == preset
                              ? NexusColors.retailAccentText
                                  .withValues(alpha: 0.45)
                              : NexusColors.borderSubtle,
                          width: _lines == preset ? 1.2 : 0.8,
                        ),
                        labelStyle: NexusTextStyles.caption(
                          color: _lines == preset
                              ? NexusColors.retailAccentText
                              : NexusColors.textPrimary,
                        ).copyWith(fontWeight: FontWeight.w600),
                        onSelected: _submitting
                            ? null
                            : (_) => setState(() => _lines = preset),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          BentoCard(
            padding: const EdgeInsets.all(14),
            backgroundColor: NexusColors.surfaceMuted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ESTIMATED BULK DEPOSIT QUOTE',
                    style: NexusTextStyles.eyebrow()),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Gross ${formatUsd(grossDeposit)} · $waiverPct% Waiver',
                        style: NexusTextStyles.caption(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatUsd(netDeposit),
                      style: NexusTextStyles.metricHero(
                        fontSize: 20,
                        color: NexusColors.successText,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: _submitting ? 'Creating Order...' : 'Create Order',
            color: NexusColors.retailAccent,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _SubmitDepositSheet extends StatefulWidget {
  const _SubmitDepositSheet({
    required this.order,
    required this.onSubmitted,
  });

  final OrderModel order;
  final Future<void> Function(double amount, bool isWaived) onSubmitted;

  @override
  State<_SubmitDepositSheet> createState() => _SubmitDepositSheetState();
}

class _SubmitDepositSheetState extends State<_SubmitDepositSheet> {
  static const _methods = [
    ('Cash', 'Cash'),
    ('BankTransfer', 'Bank Transfer'),
    ('Card', 'Card'),
    ('Cheque', 'Cheque'),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _refCtrl;
  late final TextEditingController _noteCtrl;
  final String _operationId = generateOperationId('DEP');

  late final double _requiredDeposit;
  late final bool _isWaived;
  String _method = 'Cash';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _requiredDeposit = roundUsd(
      (widget.order.depositRequired - widget.order.depositCollected)
          .clamp(0.0, 999999.0),
    );
    _isWaived = _requiredDeposit <= 0;
    if (_isWaived) {
      _method = 'Waiver';
    }
    _refCtrl = TextEditingController(
      text: _isWaived
          ? 'WAIVE-${widget.order.code}'
          : 'DEP-${widget.order.code}',
    );
    _noteCtrl = TextEditingController(
      text: _isWaived
          ? '100% bulk deposit waiver submission'
          : 'Deposit collected at Store Counter',
    );
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repo = NexusScope.read(context).repository;
    setState(() => _submitting = true);
    try {
      await repo.submitInitialPayment(
        widget.order.code,
        amount: _requiredDeposit,
        method: _isWaived ? 'Waiver' : _method,
        reference: _refCtrl.text.trim(),
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        operationId: _operationId,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onSubmitted(_requiredDeposit, _isWaived);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to submit deposit. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_submitting,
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
                  Text('SECURITY DEPOSIT DUE', style: NexusTextStyles.eyebrow()),
                  const SizedBox(height: 8),
                  _BreakdownLine(
                    'Required Deposit (${widget.order.bulkDiscountPercent}% waiver)',
                    formatUsd(widget.order.depositRequired),
                  ),
                  if (widget.order.depositCollected > 0)
                    _BreakdownLine(
                      'Already Collected',
                      formatUsd(widget.order.depositCollected),
                    ),
                  const Divider(height: 16),
                  _BreakdownLine(
                    _isWaived ? 'Bulk Waiver Amount' : 'Deposit to Submit',
                    formatUsd(_requiredDeposit),
                    bold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!_isWaived) ...[
                    Text('Payment Method', style: NexusTextStyles.caption()),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final m in _methods)
                          ChoiceChip(
                            label: Text(m.$2),
                            selected: _method == m.$1,
                            showCheckmark: false,
                            shape: const StadiumBorder(),
                            selectedColor: NexusColors.warningBg,
                            side: BorderSide(
                              color: _method == m.$1
                                  ? NexusColors.retailAccentText
                                      .withValues(alpha: 0.45)
                                  : NexusColors.borderSubtle,
                              width: _method == m.$1 ? 1.2 : 0.8,
                            ),
                            labelStyle: NexusTextStyles.caption(
                              color: _method == m.$1
                                  ? NexusColors.retailAccentText
                                  : NexusColors.textPrimary,
                            ).copyWith(fontWeight: FontWeight.w600),
                            onSelected: _submitting
                                ? null
                                : (_) => setState(() => _method = m.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: NexusColors.successBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            CupertinoIcons.checkmark_seal_fill,
                            size: 16,
                            color: NexusColors.successText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '100% Bulk Deposit Waiver applies automatically.',
                              style: NexusTextStyles.caption(
                                color: NexusColors.successText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text('Reference', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _refCtrl,
                    enabled: !_submitting,
                    decoration: InputDecoration(
                      hintText: 'DEP-${widget.order.code}',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Reference is required'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  Text('Note (Optional)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    decoration: const InputDecoration(
                      hintText: 'Counter note for Billing review',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting
                  ? 'Submitting...'
                  : _isWaived
                      ? 'Submit \$0.00 Waiver'
                      : 'Submit ${formatUsd(_requiredDeposit)} (${friendlyMethodLabel(_method)})',
              color: NexusColors.retailAccent,
              icon: CupertinoIcons.checkmark_shield_fill,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _SubmitExtraFeeSheet extends StatefulWidget {
  const _SubmitExtraFeeSheet({
    required this.order,
    required this.onSubmitted,
  });

  final OrderModel order;
  final Future<void> Function(double amount) onSubmitted;

  @override
  State<_SubmitExtraFeeSheet> createState() => _SubmitExtraFeeSheetState();
}

class _SubmitExtraFeeSheetState extends State<_SubmitExtraFeeSheet> {
  static const _methods = [
    ('Cash', 'Cash'),
    ('BankTransfer', 'Bank Transfer'),
    ('Card', 'Card'),
    ('Cheque', 'Cheque'),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _refCtrl;
  final _noteCtrl =
      TextEditingController(text: 'Post-survey charge collected in store');
  final String _operationId = generateOperationId('ADJ');

  late final double _remaining;
  String _method = 'Cash';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _remaining = roundUsd(
      (widget.order.additionalChargeTotal - widget.order.additionalChargePaid)
          .clamp(0.0, 999999.0),
    );
    _refCtrl = TextEditingController(text: 'ADJ-${widget.order.code}');
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repo = NexusScope.read(context).repository;
    setState(() => _submitting = true);
    try {
      await repo.submitFinalPayment(
        widget.order.code,
        amount: _remaining,
        method: _method,
        reference: _refCtrl.text.trim(),
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        operationId: _operationId,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onSubmitted(_remaining);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to submit extra fee. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_submitting,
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
                  Text('POST-SURVEY EXTRA CHARGE',
                      style: NexusTextStyles.eyebrow()),
                  const SizedBox(height: 8),
                  _BreakdownLine(
                    'Approved Extra Total',
                    formatUsd(widget.order.additionalChargeTotal),
                  ),
                  if (widget.order.additionalChargePaid > 0)
                    _BreakdownLine(
                      'Already Paid',
                      formatUsd(widget.order.additionalChargePaid),
                    ),
                  const Divider(height: 16),
                  _BreakdownLine(
                    'Remaining Due',
                    formatUsd(_remaining),
                    bold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Payment Method', style: NexusTextStyles.caption()),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final m in _methods)
                        ChoiceChip(
                          label: Text(m.$2),
                          selected: _method == m.$1,
                          showCheckmark: false,
                          shape: const StadiumBorder(),
                          selectedColor: NexusColors.warningBg,
                          side: BorderSide(
                            color: _method == m.$1
                                ? NexusColors.retailAccentText
                                    .withValues(alpha: 0.45)
                                : NexusColors.borderSubtle,
                            width: _method == m.$1 ? 1.2 : 0.8,
                          ),
                          labelStyle: NexusTextStyles.caption(
                            color: _method == m.$1
                                ? NexusColors.retailAccentText
                                : NexusColors.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w600),
                          onSelected: _submitting
                              ? null
                              : (_) => setState(() => _method = m.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Reference', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _refCtrl,
                    enabled: !_submitting,
                    decoration: InputDecoration(
                      hintText: 'ADJ-${widget.order.code}',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Reference is required'
                        : null,
                  ),
                  const SizedBox(height: 10),
                  Text('Note (Optional)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    decoration: const InputDecoration(
                      hintText: 'Counter note for Billing review',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting
                  ? 'Submitting...'
                  : 'Submit ${formatUsd(_remaining)} (${friendlyMethodLabel(_method)})',
              color: NexusColors.retailAccent,
              icon: CupertinoIcons.checkmark_shield_fill,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _CancelOrderSheet extends StatefulWidget {
  const _CancelOrderSheet({
    required this.orderCode,
    required this.onCancelled,
  });

  final String orderCode;
  final Future<void> Function() onCancelled;

  @override
  State<_CancelOrderSheet> createState() => _CancelOrderSheetState();
}

class _CancelOrderSheetState extends State<_CancelOrderSheet> {
  final _formKey = GlobalKey<FormState>();
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final repo = NexusScope.read(context).repository;
    setState(() => _submitting = true);
    try {
      await repo.cancelOrder(
        widget.orderCode,
        reason: _reasonCtrl.text.trim(),
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onCancelled();
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to cancel order. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_submitting,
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
                  Text('Cancellation Reason', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _reasonCtrl,
                    enabled: !_submitting,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText:
                          'Enter customer or operational reason for cancellation',
                    ),
                    validator: (v) => (v == null || v.trim().length < 3)
                        ? 'Please provide a cancellation reason'
                        : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting ? 'Cancelling...' : 'Confirm Cancellation',
              color: NexusColors.dangerText,
              icon: CupertinoIcons.xmark_circle_fill,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.req,
    required this.cityLabel,
    required this.confirming,
    required this.onConfirm,
  });

  final ServiceRequestModel req;
  final String cityLabel;
  final bool confirming;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final waiver = bulkDepositDiscountPercent(req.connectionCount);
    final requiredDeposit =
        req.type.standardDeposit * req.connectionCount * (1 - waiver / 100.0);

    return BentoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: req.type),
              StatusPill(
                label: 'REQ-#${req.id}',
                textColor: NexusColors.warningText,
                backgroundColor: NexusColors.warningBg,
              ),
            ],
            trailing: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  formatUsd(requiredDeposit),
                  style: NexusTextStyles.metricHero(
                    fontSize: 18,
                    color: NexusColors.successText,
                  ),
                ),
                Text(
                  '${req.connectionCount}L · $waiver% waiver',
                  style: NexusTextStyles.caption(
                    color: NexusColors.textTertiary,
                  ).copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(req.customerName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 2),
          Text(
            '${req.planName} · $cityLabel (${req.cityCode})',
            style: NexusTextStyles.caption(),
          ),
          if (req.requestedProductName != null &&
              req.requestedProductName!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Preferred Hardware: ${req.requestedProductName}',
              style: NexusTextStyles.caption(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (req.type == ServiceType.dialUp) ...[
            const SizedBox(height: 6),
            Text(
              req.hasNexusLandline
                  ? 'Has Nexus Landline'
                  : 'No Nexus Landline · Dual check needed',
              style: NexusTextStyles.caption(color: NexusColors.dialUpText),
            ),
          ],
          const SizedBox(height: 12),
          NexusPrimaryButton(
            label: confirming
                ? 'Confirming...'
                : 'Confirm → Issue ${req.type.code} Order ID',
            compact: true,
            color: NexusColors.retailAccent,
            icon: CupertinoIcons.checkmark_seal_fill,
            onPressed: confirming ? null : onConfirm,
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({
    required this.order,
    required this.workflow,
    required this.cityLabel,
    required this.onTap,
    required this.onSubmitDeposit,
    required this.onSubmitExtraFee,
    required this.onCancelOrder,
  });

  final OrderModel order;
  final OrderWorkflowModel? workflow;
  final String cityLabel;
  final VoidCallback onTap;
  final VoidCallback onSubmitDeposit;
  final VoidCallback onSubmitExtraFee;
  final VoidCallback onCancelOrder;

  @override
  Widget build(BuildContext context) {
    final canSubmitDeposit = order.status == 'Pending';
    final extraRemaining = roundUsd(
      (order.additionalChargeTotal - order.additionalChargePaid)
          .clamp(0.0, double.infinity),
    );
    final isFinalBillingWithDue =
        order.status == 'PendingFinalBilling' && extraRemaining > 0;
    final pendingStage2 = workflow?.pendingStage2Payment;
    final hasPendingStage2 =
        order.hasPendingStage2Payment || pendingStage2 != null;
    final rejectedStage2 = workflow?.latestRejectedStage2;
    final canCancel = order.status != 'Connected' &&
        order.status != 'Cancelled' &&
        order.status != 'NotFeasible';

    return BentoCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: order.type),
              StatusPill.forOrderStatus(order.status),
            ],
            trailing: const BentoChevronCircle(),
          ),
          const SizedBox(height: 10),
          Text(order.customerName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 4),
          Text(
            '${order.planName} · ${order.connectionCount} line(s) · $cityLabel (${order.cityCode})',
            style: NexusTextStyles.caption(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (order.requestedProductName != null &&
              order.requestedProductName!.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              'Hardware: ${order.requestedProductName}',
              style: NexusTextStyles.caption(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (isFinalBillingWithDue && hasPendingStage2) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: NexusColors.infoBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: NexusColors.infoText.withValues(alpha: 0.22),
                  width: 0.75,
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    CupertinoIcons.clock_fill,
                    size: 13,
                    color: NexusColors.infoText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Extra Fee Submitted · Awaiting Billing',
                      style: NexusTextStyles.caption(
                        color: NexusColors.infoText,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (isFinalBillingWithDue &&
              !hasPendingStage2 &&
              rejectedStage2?.rejectionReason != null) ...[
            const SizedBox(height: 6),
            Text(
              'Rejected by Billing: ${rejectedStage2!.rejectionReason}',
              style: NexusTextStyles.caption(color: NexusColors.dangerText),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CopyableCodeBadge(rawCode: order.code, label: 'Order'),
              if (order.accountId != null)
                CopyableCodeBadge(
                  rawCode: order.accountId!,
                  displayCode: formatAccountId(order.accountId!),
                  label: 'Account',
                ),
            ],
          ),
          if (canSubmitDeposit ||
              (isFinalBillingWithDue && !hasPendingStage2) ||
              canCancel) ...[
            const Divider(height: 18),
            if (canSubmitDeposit && canCancel)
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: NexusPrimaryButton(
                      label: 'Submit Deposit',
                      compact: true,
                      color: NexusColors.retailAccent,
                      icon: CupertinoIcons.money_dollar_circle_fill,
                      onPressed: onSubmitDeposit,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: NexusSecondaryButton(
                      label: 'Cancel Order',
                      compact: true,
                      foregroundColor: NexusColors.dangerText,
                      onPressed: onCancelOrder,
                    ),
                  ),
                ],
              )
            else if (canSubmitDeposit)
              NexusPrimaryButton(
                label: 'Submit Deposit',
                compact: true,
                color: NexusColors.retailAccent,
                icon: CupertinoIcons.money_dollar_circle_fill,
                onPressed: onSubmitDeposit,
              )
            else if (isFinalBillingWithDue && !hasPendingStage2 && canCancel)
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: NexusPrimaryButton(
                      label: 'Submit Extra Fee (${formatUsd(extraRemaining)})',
                      compact: true,
                      color: NexusColors.retailAccent,
                      icon: CupertinoIcons.money_dollar_circle_fill,
                      onPressed: onSubmitExtraFee,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: NexusSecondaryButton(
                      label: 'Cancel Order',
                      compact: true,
                      foregroundColor: NexusColors.dangerText,
                      onPressed: onCancelOrder,
                    ),
                  ),
                ],
              )
            else if (isFinalBillingWithDue && !hasPendingStage2)
              NexusPrimaryButton(
                label: 'Submit Extra Fee (${formatUsd(extraRemaining)})',
                compact: true,
                color: NexusColors.retailAccent,
                icon: CupertinoIcons.money_dollar_circle_fill,
                onPressed: onSubmitExtraFee,
              )
            else if (canCancel)
              NexusSecondaryButton(
                label: 'Cancel Order',
                compact: true,
                foregroundColor: NexusColors.dangerText,
                onPressed: onCancelOrder,
              ),
          ],
        ],
      ),
    );
  }
}

class _BreakdownLine extends StatelessWidget {
  const _BreakdownLine(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: bold
                  ? NexusTextStyles.bodyMedium()
                  : NexusTextStyles.caption(),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: NexusTextStyles.monoCode(
                fontSize: bold ? 14 : 12.5,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
