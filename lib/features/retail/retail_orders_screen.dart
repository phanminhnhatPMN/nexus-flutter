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
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';

/// Retail Orders screen: atomic 1-step walk-in order creation, legacy request confirm/delete, stage payments, and cancellation.
class RetailOrdersScreen extends StatefulWidget {
  const RetailOrdersScreen({super.key});

  @override
  State<RetailOrdersScreen> createState() => _RetailOrdersScreenState();
}

class _RetailOrdersScreenState extends State<RetailOrdersScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _statusFilter = 'all'; // 'all' | 'action' | 'active' | 'closed'
  String _tab = 'orders';
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;
  int? _confirmingRequestId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;

  List<ServiceRequestModel> _requests = const [];
  List<OrderModel> _orders = const [];
  Map<String, OrderWorkflowModel> _pendingFinalWorkflows = const {};
  final Set<String> _ratedCodes = {};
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
            _ratedCodes.clear();
            _customers = const [];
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
            _ratedCodes.clear();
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

      final loadedRequests = results[0] as List<ServiceRequestModel>;
      setState(() {
        _requests = loadedRequests;
        _orders = orders;
        _pendingFinalWorkflows = workflowsMap;
        _customers = results[2] as List<CustomerModel>;
        _plans = results[3] as List<ServicePlanModel>;
        _equipment = results[4] as List<PublicEquipmentModel>;
        _cities = results[5] as List<CityModel>;
        if (loadedRequests.isEmpty && _tab == 'requests') {
          _tab = 'orders';
        }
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

  void _showDeleteRequestSheet(ServiceRequestModel req) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Delete Pending Request',
      subtitle: 'REQ-#${req.id} · ${req.customerName}',
      child: _DeletePendingRequestSheet(
        req: req,
        cityLabel: _cityLabel(req.cityCode),
        onDeleted: () async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(context, 'Deleted pending request REQ-#${req.id}');
          await _onMutated();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showRequestsTab = _requests.isNotEmpty;
    final effectiveTab = showRequestsTab ? _tab : 'orders';
    final needle = _query.trim().toLowerCase();
    final filteredOrders = _orders.where((o) {
      final extraDue = roundUsd(
        (o.additionalChargeTotal - o.additionalChargePaid)
            .clamp(0.0, double.infinity),
      );
      final matchesFilter = switch (_statusFilter) {
        'action' => o.status == 'Pending' ||
            (o.status == 'PendingFinalBilling' &&
                extraDue > 0 &&
                !o.hasPendingStage2Payment &&
                _pendingFinalWorkflows[o.code]?.pendingStage2Payment == null),
        'active' => o.status != 'Cancelled' && o.status != 'NotFeasible',
        'closed' => o.status == 'Cancelled' || o.status == 'NotFeasible',
        _ => true,
      };
      if (!matchesFilter) return false;
      if (needle.isEmpty) return true;
      return o.code.toLowerCase().contains(needle) ||
          o.customerName.toLowerCase().contains(needle) ||
          o.customerPhone.toLowerCase().contains(needle) ||
          o.planName.toLowerCase().contains(needle) ||
          (o.accountId?.toLowerCase().contains(needle) ?? false) ||
          _cityLabel(o.cityCode).toLowerCase().contains(needle);
    }).toList();

    return RefreshIndicator(
      color: NexusColors.retailAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          NexusPageHeader(
            title: 'Orders',
            subtitle: 'Create & manage store orders',
            role: NexusRole.retail,
            trailingAction: NexusHeaderActionPill(
              label: 'New Order',
              icon: CupertinoIcons.plus,
              color: NexusColors.retailAccent,
              onPressed: _hasLoaded ? _showCreateOrderSheet : null,
            ),
          ),
          if (showRequestsTab) ...[
            NexusSegmentedPill<String>(
              values: const ['orders', 'requests'],
              selected: effectiveTab,
              accentColor: NexusColors.retailAccentText,
              labelBuilder: (v) => v == 'orders'
                  ? 'Orders (${_orders.length})'
                  : 'Requests (${_requests.length})',
              onChanged: (v) => setState(() => _tab = v),
            ),
            const SizedBox(height: 12),
          ],
          if (effectiveTab == 'orders') ...[
            BentoCard(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: TextField(
                controller: _searchCtrl,
                maxLength: 120,
                textInputAction: TextInputAction.search,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  filled: false,
                  fillColor: Colors.transparent,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  counterText: '',
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  hintText: 'Search order ID, customer, phone, or plan...',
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
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final chip in const [
                    ('all', 'All'),
                    ('action', 'Action Needed'),
                    ('active', 'Active'),
                    ('closed', 'Closed'),
                  ]) ...[
                    ChoiceChip(
                      label: Text(chip.$2),
                      selected: _statusFilter == chip.$1,
                      showCheckmark: false,
                      shape: const StadiumBorder(),
                      selectedColor: NexusColors.warningBg,
                      side: BorderSide(
                        color: _statusFilter == chip.$1
                            ? NexusColors.retailAccentText
                                .withValues(alpha: 0.45)
                            : NexusColors.borderSubtle,
                        width: _statusFilter == chip.$1 ? 1.2 : 0.8,
                      ),
                      labelStyle: NexusTextStyles.caption(
                        color: _statusFilter == chip.$1
                            ? NexusColors.retailAccentText
                            : NexusColors.textPrimary,
                      ).copyWith(fontWeight: FontWeight.w600),
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _statusFilter = chip.$1);
                      },
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ] else if (showRequestsTab)
            const SizedBox(height: 2),
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load orders',
              message: _error!,
              onRetry: _load,
            )
          else if (effectiveTab == 'requests') ...[
            if (_requests.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.tray,
                iconColor: NexusColors.retailAccentText,
                iconBackground: NexusColors.warningBg,
                title: 'No unconfirmed requests',
                subtitle:
                    'No legacy pending requests waiting. Walk-in orders are created directly.',
              )
            else
              for (final req in _requests) ...[
                _RequestCard(
                  req: req,
                  cityLabel: _cityLabel(req.cityCode),
                  confirming: _confirmingRequestId == req.id,
                  onConfirm: () => _confirmRequest(req),
                  onDelete: () => _showDeleteRequestSheet(req),
                ),
                const SizedBox(height: 12),
              ],
          ] else ...[
            if (_orders.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.bag,
                iconColor: NexusColors.retailAccentText,
                iconBackground: NexusColors.warningBg,
                title: 'No service orders yet',
                subtitle: 'Tap + New Order to create a store order.',
              )
            else if (filteredOrders.isEmpty)
              BentoEmptyCard(
                icon: CupertinoIcons.bag,
                iconColor: NexusColors.retailAccentText,
                iconBackground: NexusColors.warningBg,
                title: 'No matching orders',
                subtitle: 'Try clearing the search query or filter.',
                action: NexusSecondaryButton(
                  label: 'Reset Filters',
                  compact: true,
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() {
                      _query = '';
                      _statusFilter = 'all';
                    });
                  },
                ),
              )
            else
              for (final order in filteredOrders) ...[
                Builder(
                  builder: (context) {
                    final hasSubmittedFeedback = order.hasFeedback ||
                        order.feedbackRating != null ||
                        _ratedCodes.contains(order.code);
                    final canCancel = order.status != 'Connected' &&
                        order.status != 'Cancelled' &&
                        order.status != 'NotFeasible';
                    return _OrderCard(
                      order: order,
                      workflow: _pendingFinalWorkflows[order.code],
                      cityLabel: _cityLabel(order.cityCode),
                      hasSubmittedFeedback: hasSubmittedFeedback,
                      onTap: () => showOrderDetailSheet(
                        context,
                        order,
                        allowRating: !hasSubmittedFeedback,
                        fetchLiveDetail: true,
                        onCancelOrder: canCancel
                            ? () => _showCancelOrderSheet(order)
                            : null,
                        onUpdated: _onMutated,
                      ),
                      onSubmitDeposit: () => _showSubmitDepositSheet(order),
                      onSubmitExtraFee: () => _showSubmitExtraFeeSheet(order),
                      onRate: (order.status == 'Connected' &&
                              !hasSubmittedFeedback)
                          ? () => showFeedbackRatingSheet(
                                context,
                                order,
                                onSubmitted: () {
                                  if (mounted) {
                                    setState(() => _ratedCodes.add(order.code));
                                  }
                                  _onMutated();
                                },
                              )
                          : null,
                    );
                  },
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

    if (activePlans.isEmpty) {
      showNexusToast(
        context,
        'An active service plan is required before creating an order.',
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
        cities: _cities,
        plans: activePlans,
        equipment: _equipment,
        onCustomerCreated: (createdCustomer) {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          setState(() {
            _customers = [
              createdCustomer,
              ..._customers.where((c) => c.id != createdCustomer.id),
            ];
          });
          controller.notifyDataChanged();
          _lastDataVersion = controller.dataVersion;
        },
        onOrderCreated: (order, customerName, credentials) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          setState(() {
            _tab = 'orders';
          });
          final refreshFuture = _onMutated();
          showNexusToast(
            context,
            credentials != null
                ? 'Order ${order.code} created for $customerName with login @${credentials.username}.'
                : 'Order ${order.code} created for $customerName. Ready for deposit.',
          );
          if (credentials != null) {
            await showPortalCredentialsSheet(
              context,
              credentials: credentials,
              accentColor: NexusColors.retailAccent,
            );
          }
          await refreshFuture;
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
        order: order,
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
    required this.cities,
    required this.plans,
    required this.equipment,
    required this.onCustomerCreated,
    required this.onOrderCreated,
  });

  final List<CustomerModel> customers;
  final List<CityModel> cities;
  final List<ServicePlanModel> plans;
  final List<PublicEquipmentModel> equipment;
  final void Function(CustomerModel customer) onCustomerCreated;
  final Future<void> Function(
    OrderModel order,
    String customerName,
    IssuedPortalCredentials? credentials,
  ) onOrderCreated;

  @override
  State<_CreateOrderSheet> createState() => _CreateOrderSheetState();
}

class _CreateOrderSheetState extends State<_CreateOrderSheet> {
  static final _phoneRegex = RegExp(r'^\+?[0-9]{7,15}$');
  static const List<String> _canonicalCustomerTypes = [
    'Individual',
    'Corporate',
    'Enterprise',
    'Government',
  ];

  final _formKey = GlobalKey<FormState>();
  final _customerSearchCtrl = TextEditingController();
  final _linesCtrl = TextEditingController(text: '1');
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  late List<CustomerModel> _customers;
  late List<CityModel> _cityOptions;
  late String _customerMode; // 'existing' | 'new'
  String _customerQuery = '';
  CustomerModel? _selectedCustomer;
  late String _newCustomerCity;
  String _newCustomerType = 'Individual';
  String? _partialFailureNotice;
  IssuedPortalCredentials? _lastIssuedCredentials;

  late ServicePlanModel _selectedPlan;
  int? _selectedProductId;
  int _lines = 1;
  bool _hasLandline = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _customers = List<CustomerModel>.of(widget.customers);
    _cityOptions = List<CityModel>.of(widget.cities);
    _customerMode = _customers.isNotEmpty ? 'existing' : 'new';
    _selectedCustomer = _customers.isNotEmpty ? _customers.first : null;
    _newCustomerCity = _cityOptions.isNotEmpty ? _cityOptions.first.code : '';
    _selectedPlan = widget.plans.first;
    final firstInStock = widget.equipment.where((e) => e.inStock).firstOrNull;
    _selectedProductId = firstInStock?.id;
  }

  @override
  void dispose() {
    _customerSearchCtrl.dispose();
    _linesCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  String _cityLabel(String code) {
    for (final c in _cityOptions) {
      if (c.code == code) return c.name;
    }
    return code;
  }

  List<CustomerModel> _filteredCustomers() {
    final needle = _customerQuery.trim().toLowerCase();
    if (needle.isEmpty) return _customers;
    return _customers.where((c) {
      return c.name.toLowerCase().contains(needle) ||
          c.code.toLowerCase().contains(needle) ||
          c.phone.toLowerCase().contains(needle) ||
          c.cityCode.toLowerCase().contains(needle) ||
          _cityLabel(c.cityCode).toLowerCase().contains(needle);
    }).toList(growable: false);
  }

  void _onCustomerSearchChanged(String value) {
    setState(() {
      _customerQuery = value;
      final filtered = _filteredCustomers();
      if (filtered.isEmpty) {
        _selectedCustomer = null;
      } else if (_selectedCustomer == null ||
          !filtered.any((c) => c.id == _selectedCustomer!.id)) {
        _selectedCustomer = filtered.first;
      }
    });
  }

  void _setLines(int next) {
    final clamped = next.clamp(1, 10000);
    setState(() {
      _lines = clamped;
      _linesCtrl.value = TextEditingValue(
        text: '$clamped',
        selection: TextSelection.collapsed(offset: '$clamped'.length),
      );
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_customerMode == 'existing') {
      if (_selectedCustomer == null) {
        showNexusToast(
          context,
          'Select an active customer or switch to New Customer.',
          isError: true,
        );
        return;
      }
    } else {
      if (_newCustomerCity.isEmpty) {
        showNexusToast(
          context,
          'Select a territory city before creating an order.',
          isError: true,
        );
        return;
      }
    }

    final parsedLines = int.tryParse(_linesCtrl.text.trim());
    if (parsedLines == null || parsedLines < 1 || parsedLines > 10000) {
      showNexusToast(
        context,
        'Enter a connection quantity between 1 and 10,000.',
        isError: true,
      );
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    final repo = NexusScope.read(context).repository;
    final planId = _selectedPlan.id;
    final hasLandline =
        _selectedPlan.type == ServiceType.dialUp && _hasLandline;
    final lines = parsedLines;
    final productId = _selectedProductId;
    final selectedItem = productId != null
        ? widget.equipment.where((e) => e.id == productId).firstOrNull
        : null;
    if (selectedItem == null || !selectedItem.inStock) {
      showNexusToast(
        context,
        selectedItem == null
            ? 'Select an in-stock router / equipment model before creating an order.'
            : '${selectedItem.name} is out of stock. Choose an in-stock router.',
        isError: true,
      );
      return;
    }

    setState(() {
      _submitting = true;
      _partialFailureNotice = null;
    });

    CustomerModel? newlyCreatedCustomer;
    IssuedPortalCredentials? newlyIssuedCredentials;
    int customerId;
    String customerName;

    if (_customerMode == 'new') {
      try {
        newlyCreatedCustomer = await repo.createCustomer(
          name: _nameCtrl.text.trim(),
          phone: _phoneCtrl.text.trim(),
          address: _addressCtrl.text.trim(),
          cityCode: _newCustomerCity,
          customerType: _newCustomerType,
          status: 'ACTIVE',
          createPortalLogin: true,
        );
      } catch (e) {
        if (!mounted) return;
        setState(() => _submitting = false);
        showNexusToast(
          context,
          e is NexusApiException
              ? e.message
              : 'Unable to create customer profile. Please check inputs.',
          isError: true,
        );
        return;
      }

      customerId = newlyCreatedCustomer.id;
      customerName = newlyCreatedCustomer.name;

      final username = newlyCreatedCustomer.portalUsername?.trim();
      final tempPassword = newlyCreatedCustomer.temporaryPassword;
      if (username != null &&
          username.isNotEmpty &&
          tempPassword != null &&
          tempPassword.isNotEmpty) {
        newlyIssuedCredentials = IssuedPortalCredentials(
          customerCode: newlyCreatedCustomer.code,
          customerName: newlyCreatedCustomer.name,
          username: username,
          temporaryPassword: tempPassword,
          isReset: false,
        );
      }

      widget.onCustomerCreated(newlyCreatedCustomer);
    } else {
      customerId = _selectedCustomer!.id;
      customerName = _selectedCustomer!.name;
    }

    try {
      final order = await repo.createWalkInOrder(
        customerId: customerId,
        planId: planId,
        hasNexusLandline: hasLandline,
        connectionCount: lines,
        requestedProductId: productId,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onOrderCreated(order, customerName, newlyIssuedCredentials);
    } catch (e) {
      if (!mounted) return;
      final errMsg = e is NexusApiException
          ? e.message
          : 'Unable to create service order. Please try again.';
      if (newlyCreatedCustomer != null) {
        final createdProfile = newlyCreatedCustomer;
        setState(() {
          _customers = [
            createdProfile,
            ..._customers.where((c) => c.id != createdProfile.id),
          ];
          _customerSearchCtrl.clear();
          _customerQuery = '';
          _selectedCustomer = createdProfile;
          _customerMode = 'existing';
          _nameCtrl.clear();
          _phoneCtrl.clear();
          _addressCtrl.clear();
          _newCustomerType = 'Individual';
          _partialFailureNotice =
              'Customer ${createdProfile.code} (${createdProfile.name}) was created and selected under Existing. Creating the order failed ($errMsg). Retry below without duplicating the customer.';
          _lastIssuedCredentials = newlyIssuedCredentials;
          _submitting = false;
        });
        showNexusToast(
          context,
          'Customer ${createdProfile.code} created, but order creation failed.',
          isError: true,
        );
        if (newlyIssuedCredentials != null) {
          await showPortalCredentialsSheet(
            context,
            credentials: newlyIssuedCredentials,
            accentColor: NexusColors.retailAccent,
          );
        }
        return;
      }

      setState(() => _submitting = false);
      showNexusToast(context, errMsg, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredCustomers = _filteredCustomers();
    final inStockEquipment =
        widget.equipment.where((e) => e.inStock).toList(growable: false);
    final hasInStockEquipment = inStockEquipment.isNotEmpty;
    final effectiveLines = _lines.clamp(1, 10000);
    final grossDeposit =
        roundUsd(_selectedPlan.type.standardDeposit * effectiveLines);
    final waiverPct = bulkDepositDiscountPercent(effectiveLines);
    final netDeposit = roundUsd(grossDeposit * (1 - waiverPct / 100.0));
    final planCycleRental = roundUsd(_selectedPlan.price * effectiveLines);
    final serviceTax = computeNexusServiceTax(planCycleRental);
    final estimatedFirstInvoice = roundUsd(planCycleRental + serviceTax);
    final cycleSuffix = formatPlanCycleSuffix(_selectedPlan.validityMonths);
    final canSubmit = !_submitting &&
        hasInStockEquipment &&
        _selectedProductId != null &&
        ((_customerMode == 'existing' && _selectedCustomer != null) ||
            (_customerMode == 'new' && _cityOptions.isNotEmpty));

    return PopScope(
      canPop: !_submitting,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NexusSegmentedPill<String>(
              values: const ['existing', 'new'],
              selected: _customerMode,
              accentColor: NexusColors.retailAccentText,
              labelBuilder: (v) =>
                  v == 'existing' ? 'Existing' : 'New Customer',
              onChanged: (v) {
                if (_submitting) return;
                setState(() {
                  _customerMode = v;
                  if (v == 'new') {
                    _partialFailureNotice = null;
                    if (_newCustomerCity.isEmpty && _cityOptions.isNotEmpty) {
                      _newCustomerCity = _cityOptions.first.code;
                    }
                  }
                });
              },
            ),
            if (_partialFailureNotice != null) ...[
              const SizedBox(height: 12),
              BentoCard(
                backgroundColor: NexusColors.warningBg,
                borderColor: NexusColors.warningText.withValues(alpha: 0.28),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            CupertinoIcons.exclamationmark_triangle_fill,
                            size: 16,
                            color: NexusColors.warningText,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _partialFailureNotice!,
                            style: NexusTextStyles.caption(
                              color: NexusColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_lastIssuedCredentials != null) ...[
                      const SizedBox(height: 10),
                      NexusSecondaryButton(
                        label: 'View Issued Login',
                        icon: CupertinoIcons.lock_shield,
                        foregroundColor: NexusColors.retailAccentText,
                        compact: true,
                        onPressed: _submitting
                            ? null
                            : () {
                                showPortalCredentialsSheet(
                                  context,
                                  credentials: _lastIssuedCredentials!,
                                  accentColor: NexusColors.retailAccent,
                                );
                              },
                      ),
                    ],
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
                  if (_customerMode == 'existing') ...[
                    Text('Customer', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    if (_customers.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: NexusColors.warningBg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'No active customers available. Switch to New Customer above to register a walk-in subscriber.',
                          style: NexusTextStyles.caption(
                            color: NexusColors.warningText,
                          ),
                        ),
                      )
                    else ...[
                      TextField(
                        controller: _customerSearchCtrl,
                        enabled: !_submitting,
                        maxLength: 120,
                        textInputAction: TextInputAction.search,
                        onChanged: _onCustomerSearchChanged,
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: 'Search name, CUS code, or phone...',
                          prefixIcon:
                              const Icon(CupertinoIcons.search, size: 17),
                          suffixIcon: _customerQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    CupertinoIcons.clear_circled_solid,
                                    size: 17,
                                  ),
                                  onPressed: _submitting
                                      ? null
                                      : () {
                                          _customerSearchCtrl.clear();
                                          _onCustomerSearchChanged('');
                                        },
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (filteredCustomers.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: NexusColors.surfaceMuted,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            'No active customers match "${_customerQuery.trim()}".',
                            style: NexusTextStyles.caption(),
                          ),
                        )
                      else ...[
                        DropdownButtonFormField<int>(
                          key: ValueKey(
                            'order-customer-${_selectedCustomer?.id}-${filteredCustomers.length}-${_customerQuery.trim()}',
                          ),
                          initialValue: filteredCustomers
                                  .any((c) => c.id == _selectedCustomer?.id)
                              ? _selectedCustomer?.id
                              : null,
                          isExpanded: true,
                          icon: const Icon(
                            CupertinoIcons.chevron_up_chevron_down,
                            size: 15,
                            color: NexusColors.textSecondary,
                          ),
                          dropdownColor: NexusColors.surface,
                          borderRadius: BorderRadius.circular(14),
                          items: [
                            for (final c in filteredCustomers)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text(
                                  '${c.code} · ${c.name} (${c.phone})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: _submitting
                              ? null
                              : (id) {
                                  if (id != null) {
                                    setState(() {
                                      _selectedCustomer = filteredCustomers
                                          .firstWhere((c) => c.id == id);
                                    });
                                  }
                                },
                        ),
                        if (_selectedCustomer != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            '${_selectedCustomer!.phone} · ${_cityLabel(_selectedCustomer!.cityCode)} (${_selectedCustomer!.cityCode}) · ${_selectedCustomer!.address}',
                            style: NexusTextStyles.caption(),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ],
                  ] else ...[
                    Text('Customer Type', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: _newCustomerType,
                      isExpanded: true,
                      icon: const Icon(
                        CupertinoIcons.chevron_up_chevron_down,
                        size: 15,
                        color: NexusColors.textSecondary,
                      ),
                      dropdownColor: NexusColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      items: [
                        for (final t in _canonicalCustomerTypes)
                          DropdownMenuItem(
                            value: t,
                            child: Text(t, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: _submitting
                          ? null
                          : (v) {
                              if (v != null) {
                                setState(() => _newCustomerType = v);
                              }
                            },
                    ),
                    const SizedBox(height: 10),
                    Text('Full Name', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _nameCtrl,
                      enabled: !_submitting,
                      maxLength: 120,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'Full name or company',
                        counterText: '',
                      ),
                      validator: (v) {
                        final trimmed = (v ?? '').trim();
                        if (trimmed.isEmpty) return 'Full name is required';
                        if (trimmed.length > 120) return 'Max 120 characters';
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    Text('Phone', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _phoneCtrl,
                      enabled: !_submitting,
                      maxLength: 32,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: '+8490...',
                        counterText: '',
                      ),
                      validator: (v) {
                        final trimmed = (v ?? '').trim();
                        if (!_phoneRegex.hasMatch(trimmed)) {
                          return 'Enter 7–15 digits (optional leading +)';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    Text('Territory City', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    if (_cityOptions.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: NexusColors.warningBg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          'No territory cities available.',
                          style: NexusTextStyles.caption(
                            color: NexusColors.warningText,
                          ),
                        ),
                      )
                    else
                      DropdownButtonFormField<String>(
                        initialValue: _newCustomerCity,
                        isExpanded: true,
                        icon: const Icon(
                          CupertinoIcons.chevron_up_chevron_down,
                          size: 15,
                          color: NexusColors.textSecondary,
                        ),
                        dropdownColor: NexusColors.surface,
                        borderRadius: BorderRadius.circular(14),
                        items: [
                          for (final c in _cityOptions)
                            DropdownMenuItem(
                              value: c.code,
                              child: Text(
                                '${c.code} · ${c.name}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: _submitting
                            ? null
                            : (v) {
                                if (v != null) {
                                  setState(() => _newCustomerCity = v);
                                }
                              },
                      ),
                    const SizedBox(height: 10),
                    Text('Address', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _addressCtrl,
                      enabled: !_submitting,
                      maxLength: 240,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        hintText: 'Street, Ward, District',
                        counterText: '',
                      ),
                      validator: (v) {
                        final trimmed = (v ?? '').trim();
                        if (trimmed.isEmpty) {
                          return 'Installation address is required';
                        }
                        if (trimmed.length > 240) return 'Max 240 characters';
                        return null;
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            CupertinoIcons.lock_shield,
                            size: 14,
                            color: NexusColors.textSecondary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'A customer login (@username and temporary password) is created automatically.',
                            style: NexusTextStyles.caption(),
                          ),
                        ),
                      ],
                    ),
                  ],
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
                            '${p.name} (${p.type.code}) · ${formatUsd(p.price)}${formatPlanCycleSuffix(p.validityMonths)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _submitting
                        ? null
                        : (id) {
                            if (id != null) {
                              final nextPlan =
                                  widget.plans.firstWhere((p) => p.id == id);
                              setState(() {
                                _selectedPlan = nextPlan;
                                if (nextPlan.type != ServiceType.dialUp) {
                                  _hasLandline = false;
                                }
                              });
                            }
                          },
                  ),
                  const SizedBox(height: 12),
                  Text('Router / Equipment', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  if (!hasInStockEquipment)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: NexusColors.warningBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: NexusColors.warningText.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              CupertinoIcons.exclamationmark_triangle_fill,
                              size: 16,
                              color: NexusColors.warningText,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.equipment.isEmpty
                                  ? 'No active routers available in inventory. Replenish stock before creating new orders.'
                                  : 'All active routers are currently out of stock. Replenish inventory before creating new orders.',
                              style: NexusTextStyles.caption(
                                color: NexusColors.warningText,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    DropdownButtonFormField<int?>(
                      initialValue: _selectedProductId,
                      isExpanded: true,
                      hint: const Text('Select a router / modem'),
                      icon: const Icon(
                        CupertinoIcons.chevron_up_chevron_down,
                        size: 15,
                        color: NexusColors.textSecondary,
                      ),
                      dropdownColor: NexusColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      items: [
                        for (final eq in widget.equipment)
                          DropdownMenuItem<int?>(
                            value: eq.id,
                            enabled: eq.inStock,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${eq.name} · ${formatUsd(eq.replacementPrice)}',
                                    overflow: TextOverflow.ellipsis,
                                    style: eq.inStock
                                        ? null
                                        : NexusTextStyles.body(
                                            color: NexusColors.textTertiary,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: eq.inStock
                                        ? NexusColors.successBg
                                        : NexusColors.dangerBg,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    eq.inStock ? 'In Stock' : 'Out of Stock',
                                    maxLines: 1,
                                    style: NexusTextStyles.caption(
                                      color: eq.inStock
                                          ? NexusColors.successText
                                          : NexusColors.dangerText,
                                    ).copyWith(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: _submitting
                          ? null
                          : (id) {
                              if (id != null) {
                                final match =
                                    widget.equipment.where((e) => e.id == id);
                                if (match.isNotEmpty && !match.first.inStock) {
                                  showNexusToast(
                                    context,
                                    '${match.first.name} is currently out of stock.',
                                    isError: true,
                                  );
                                  return;
                                }
                              }
                              setState(() => _selectedProductId = id);
                            },
                    ),
                    if (widget.equipment.any((e) => !e.inStock)) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Out-of-stock models cannot be selected for new orders.',
                        style: NexusTextStyles.caption(),
                      ),
                    ],
                  ],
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
                  Text('Connections / Equipment Qty',
                      style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: (!_submitting && _lines > 1)
                            ? () => _setLines(_lines - 1)
                            : null,
                        icon:
                            const Icon(CupertinoIcons.minus_circle, size: 22),
                      ),
                      Expanded(
                        child: TextFormField(
                          controller: _linesCtrl,
                          enabled: !_submitting,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(5),
                          ],
                          decoration: const InputDecoration(
                            hintText: '1',
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
                            ),
                          ),
                          onChanged: (v) {
                            final parsed = int.tryParse(v.trim());
                            if (parsed != null &&
                                parsed >= 1 &&
                                parsed <= 10000) {
                              setState(() => _lines = parsed);
                            }
                          },
                          validator: (v) {
                            final parsed = int.tryParse((v ?? '').trim());
                            if (parsed == null ||
                                parsed < 1 ||
                                parsed > 10000) {
                              return 'Enter 1–10,000';
                            }
                            return null;
                          },
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: (!_submitting && _lines < 10000)
                            ? () => _setLines(_lines + 1)
                            : null,
                        icon: const Icon(CupertinoIcons.plus_circle, size: 22),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in const [
                        (1, '1'),
                        (10, '10 · 25%'),
                        (15, '15 · 50%'),
                        (25, '25 · 75%'),
                        (51, '51 · 100%'),
                      ])
                        ChoiceChip(
                          label: Text(preset.$2),
                          selected: _lines == preset.$1,
                          showCheckmark: false,
                          shape: const StadiumBorder(),
                          selectedColor: NexusColors.warningBg,
                          side: BorderSide(
                            color: _lines == preset.$1
                                ? NexusColors.retailAccentText
                                    .withValues(alpha: 0.45)
                                : NexusColors.borderSubtle,
                            width: _lines == preset.$1 ? 1.2 : 0.8,
                          ),
                          labelStyle: NexusTextStyles.caption(
                            color: _lines == preset.$1
                                ? NexusColors.retailAccentText
                                : NexusColors.textPrimary,
                          ).copyWith(fontWeight: FontWeight.w600),
                          onSelected: _submitting
                              ? null
                              : (_) {
                                  HapticFeedback.selectionClick();
                                  _setLines(preset.$1);
                                },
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
                  Text(
                    'ESTIMATED DEPOSIT & FIRST INVOICE',
                    style: NexusTextStyles.eyebrow(),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          waiverPct > 0
                              ? 'Gross ${formatUsd(grossDeposit)} · $waiverPct% Bulk Waiver'
                              : 'Standard security deposit',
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
                  const Divider(height: 16),
                  _BreakdownLine(
                    'Plan Cycle Rental (${formatLineCount(effectiveLines)}$cycleSuffix)',
                    formatUsd(planCycleRental),
                  ),
                  _BreakdownLine(
                    'Service Tax (12.24%)',
                    formatUsd(serviceTax),
                  ),
                  _BreakdownLine(
                    'Estimated First Invoice',
                    formatUsd(estimatedFirstInvoice),
                    bold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting ? 'Creating Order...' : 'Create Order',
              color: NexusColors.retailAccent,
              isLoading: _submitting,
              onPressed: canSubmit ? _submit : null,
            ),
          ],
        ),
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
    ('Cheque', 'Cheque'),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _refCtrl;
  late final TextEditingController _noteCtrl;
  late String _operationId;

  late final double _requiredDeposit;
  late final bool _isWaived;
  String _method = 'Cash';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _operationId = generateOperationId('DEP');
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

  void _refreshOperationId() {
    _operationId = generateOperationId('DEP');
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitDeposit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();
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
                        for (final m in _methods) _buildMethodChip(m),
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
                    maxLength: 100,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => _refreshOperationId(),
                    decoration: InputDecoration(
                      hintText: 'DEP-${widget.order.code}',
                      counterText: '',
                    ),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return 'Reference is required';
                      if (trimmed.length > 100) return 'Max 100 characters';
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  Text('Note (Optional)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    maxLength: 500,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => _refreshOperationId(),
                    decoration: const InputDecoration(
                      hintText: 'Counter note for Billing review',
                      counterText: '',
                    ),
                    onFieldSubmitted: (_) => _submitDeposit(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting
                  ? 'Submitting...'
                  : _isWaived
                      ? 'Submit Waiver'
                      : 'Submit ${formatUsd(_requiredDeposit)} (${friendlyMethodLabel(_method)})',
              color: NexusColors.retailAccent,
              icon: CupertinoIcons.checkmark_shield_fill,
              isLoading: _submitting,
              onPressed: _submitting ? null : _submitDeposit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMethodChip((String, String) method) {
    final selected = _method == method.$1;
    return ChoiceChip(
      label: Text(method.$2),
      selected: selected,
      showCheckmark: false,
      shape: const StadiumBorder(),
      selectedColor: NexusColors.warningBg,
      side: BorderSide(
        color: selected
            ? NexusColors.retailAccentText.withValues(alpha: 0.45)
            : NexusColors.borderSubtle,
        width: selected ? 1.2 : 0.8,
      ),
      labelStyle: NexusTextStyles.caption(
        color:
            selected ? NexusColors.retailAccentText : NexusColors.textPrimary,
      ).copyWith(fontWeight: FontWeight.w600),
      onSelected: _submitting
          ? null
          : (_) {
              HapticFeedback.selectionClick();
              _refreshOperationId();
              setState(() => _method = method.$1);
            },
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
    ('Cheque', 'Cheque'),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _refCtrl;
  final _noteCtrl =
      TextEditingController(text: 'Post-survey charge collected in store');
  late String _operationId;

  late final double _remaining;
  String _method = 'Cash';
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _operationId = generateOperationId('ADJ');
    _remaining = roundUsd(
      (widget.order.additionalChargeTotal - widget.order.additionalChargePaid)
          .clamp(0.0, 999999.0),
    );
    _refCtrl = TextEditingController(text: 'ADJ-${widget.order.code}');
  }

  void _refreshOperationId() {
    _operationId = generateOperationId('ADJ');
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitExtraFee() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();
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
                      for (final m in _methods) _buildMethodChip(m),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Reference', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _refCtrl,
                    enabled: !_submitting,
                    maxLength: 100,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => _refreshOperationId(),
                    decoration: InputDecoration(
                      hintText: 'ADJ-${widget.order.code}',
                      counterText: '',
                    ),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return 'Reference is required';
                      if (trimmed.length > 100) return 'Max 100 characters';
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  Text('Note (Optional)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _noteCtrl,
                    enabled: !_submitting,
                    maxLength: 500,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => _refreshOperationId(),
                    decoration: const InputDecoration(
                      hintText: 'Counter note for Billing review',
                      counterText: '',
                    ),
                    onFieldSubmitted: (_) => _submitExtraFee(),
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
              isLoading: _submitting,
              onPressed: _submitting ? null : _submitExtraFee,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMethodChip((String, String) method) {
    final selected = _method == method.$1;
    return ChoiceChip(
      label: Text(method.$2),
      selected: selected,
      showCheckmark: false,
      shape: const StadiumBorder(),
      selectedColor: NexusColors.warningBg,
      side: BorderSide(
        color: selected
            ? NexusColors.retailAccentText.withValues(alpha: 0.45)
            : NexusColors.borderSubtle,
        width: selected ? 1.2 : 0.8,
      ),
      labelStyle: NexusTextStyles.caption(
        color:
            selected ? NexusColors.retailAccentText : NexusColors.textPrimary,
      ).copyWith(fontWeight: FontWeight.w600),
      onSelected: _submitting
          ? null
          : (_) {
              HapticFeedback.selectionClick();
              _refreshOperationId();
              setState(() => _method = method.$1);
            },
    );
  }
}

class _CancelOrderSheet extends StatefulWidget {
  const _CancelOrderSheet({
    required this.order,
    required this.onCancelled,
  });

  final OrderModel order;
  final Future<void> Function() onCancelled;

  @override
  State<_CancelOrderSheet> createState() => _CancelOrderSheetState();
}

class _CancelOrderSheetState extends State<_CancelOrderSheet> {
  static const _quickReasons = [
    'Customer requested',
    'Duplicate order',
    'Wrong plan',
  ];

  final _formKey = GlobalKey<FormState>();
  final _reasonCtrl = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitCancel() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final repo = NexusScope.read(context).repository;
    setState(() => _submitting = true);
    try {
      await repo.cancelOrder(
        widget.order.code,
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
    final order = widget.order;
    final heldDeposit = order.depositCollected;
    final heldExtra = order.additionalChargePaid;
    final hasHeldFunds = heldDeposit > 0 || heldExtra > 0;

    return PopScope(
      canPop: !_submitting,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BentoCard(
              padding: const EdgeInsets.all(14),
              backgroundColor: NexusColors.dangerBg,
              borderColor: NexusColors.dangerText.withValues(alpha: 0.25),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      CupertinoIcons.exclamationmark_triangle_fill,
                      size: 18,
                      color: NexusColors.dangerText,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'This action cannot be undone',
                          style: NexusTextStyles.bodyMedium(
                            color: NexusColors.dangerText,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          hasHeldFunds
                              ? 'Held funds (Deposit ${formatUsd(heldDeposit)}${heldExtra > 0 ? ', Extra Fee ${formatUsd(heldExtra)}' : ''}) will move to Billing for refund.'
                              : 'Order ${order.code} will be closed permanently.',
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
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Quick Reasons', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final reason in _quickReasons)
                        ActionChip(
                          label: Text(reason),
                          onPressed: _submitting
                              ? null
                              : () {
                                  _reasonCtrl.text = reason;
                                  setState(() {});
                                },
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('Cancellation Reason', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _reasonCtrl,
                    enabled: !_submitting,
                    maxLength: 450,
                    maxLines: 3,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText:
                          'Enter customer or operational reason for cancellation',
                      counterText: '',
                    ),
                    onFieldSubmitted: (_) => _submitCancel(),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.length < 3) {
                        return 'Please provide a cancellation reason';
                      }
                      if (trimmed.length > 450) {
                        return 'Max 450 characters';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting ? 'Cancelling...' : 'Confirm Cancellation',
              color: NexusColors.dangerText,
              icon: CupertinoIcons.xmark_circle_fill,
              isLoading: _submitting,
              onPressed: _submitting ? null : _submitCancel,
            ),
          ],
        ),
      ),
    );
  }
}

class _DeletePendingRequestSheet extends StatefulWidget {
  const _DeletePendingRequestSheet({
    required this.req,
    required this.cityLabel,
    required this.onDeleted,
  });

  final ServiceRequestModel req;
  final String cityLabel;
  final Future<void> Function() onDeleted;

  @override
  State<_DeletePendingRequestSheet> createState() =>
      _DeletePendingRequestSheetState();
}

class _DeletePendingRequestSheetState
    extends State<_DeletePendingRequestSheet> {
  bool _submitting = false;

  Future<void> _deleteRequest() async {
    if (_submitting) return;
    final repo = NexusScope.read(context).repository;
    setState(() => _submitting = true);
    try {
      await repo.deletePendingRequest(widget.req.id);
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onDeleted();
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to delete pending request. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final req = widget.req;
    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(14),
            backgroundColor: NexusColors.dangerBg,
            borderColor: NexusColors.dangerText.withValues(alpha: 0.25),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    CupertinoIcons.exclamationmark_triangle_fill,
                    size: 18,
                    color: NexusColors.dangerText,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Remove unconfirmed request?',
                        style: NexusTextStyles.bodyMedium(
                          color: NexusColors.dangerText,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Deleting REQ-#${req.id} releases any reserved equipment and cannot be undone.',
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
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _BreakdownLine('Customer', req.customerName),
                _BreakdownLine('Plan', req.planName),
                _BreakdownLine(
                  'Territory',
                  '${widget.cityLabel} (${req.cityCode})',
                ),
                _BreakdownLine('Lines', formatLineCount(req.connectionCount)),
                if (req.requestedProductName != null &&
                    req.requestedProductName!.isNotEmpty)
                  _BreakdownLine('Hardware', req.requestedProductName!),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: NexusSecondaryButton(
                  label: 'Keep Request',
                  compact: true,
                  onPressed:
                      _submitting ? null : () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NexusPrimaryButton(
                  label: _submitting ? 'Deleting...' : 'Delete Request',
                  compact: true,
                  color: NexusColors.dangerText,
                  icon: CupertinoIcons.trash,
                  isLoading: _submitting,
                  onPressed: _submitting ? null : _deleteRequest,
                ),
              ),
            ],
          ),
        ],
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
    required this.onDelete,
  });

  final ServiceRequestModel req;
  final String cityLabel;
  final bool confirming;
  final VoidCallback onConfirm;
  final VoidCallback onDelete;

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
                  '${formatLineCount(req.connectionCount)} · $waiver% waiver',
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
                  : 'No Nexus Landline · Landline checked during survey',
              style: NexusTextStyles.caption(color: NexusColors.dialUpText),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: NexusPrimaryButton(
                  label: confirming ? 'Confirming...' : 'Confirm Order',
                  compact: true,
                  color: NexusColors.retailAccent,
                  icon: CupertinoIcons.checkmark_seal_fill,
                  isLoading: confirming,
                  onPressed: confirming ? null : onConfirm,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: NexusSecondaryButton(
                  label: 'Delete',
                  compact: true,
                  icon: CupertinoIcons.trash,
                  foregroundColor: NexusColors.dangerText,
                  onPressed: confirming ? null : onDelete,
                ),
              ),
            ],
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
    required this.hasSubmittedFeedback,
    required this.onTap,
    required this.onSubmitDeposit,
    required this.onSubmitExtraFee,
    this.onRate,
  });

  final OrderModel order;
  final OrderWorkflowModel? workflow;
  final String cityLabel;
  final bool hasSubmittedFeedback;
  final VoidCallback onTap;
  final VoidCallback onSubmitDeposit;
  final VoidCallback onSubmitExtraFee;
  final VoidCallback? onRate;

  @override
  Widget build(BuildContext context) {
    final canSubmitDeposit = order.status == 'Pending';
    final depositRemaining = roundUsd(
      (order.depositRequired - order.depositCollected)
          .clamp(0.0, double.infinity),
    );
    final isDepositWaived = depositRemaining <= 0;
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
    final canRate =
        order.status == 'Connected' && !hasSubmittedFeedback && onRate != null;

    return BentoCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: order.type),
              StatusPill.forOrderStatus(order.status),
              if (order.status == 'Connected' && hasSubmittedFeedback)
                const StatusPill(
                  label: 'Feedback Submitted',
                  textColor: NexusColors.successText,
                  backgroundColor: NexusColors.successBg,
                ),
            ],
            trailing: const BentoChevronCircle(),
          ),
          const SizedBox(height: 10),
          Text(order.customerName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 4),
          Text(
            '${order.planName} · ${formatLineCount(order.connectionCount)} · $cityLabel (${order.cityCode})',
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
              canRate) ...[
            const Divider(height: 18),
            if (canSubmitDeposit)
              NexusPrimaryButton(
                label: isDepositWaived ? 'Submit Waiver' : 'Submit Deposit',
                compact: true,
                color: NexusColors.retailAccent,
                icon: CupertinoIcons.money_dollar_circle_fill,
                onPressed: onSubmitDeposit,
              )
            else if (isFinalBillingWithDue && !hasPendingStage2)
              NexusPrimaryButton(
                label: 'Extra Fee · ${formatUsd(extraRemaining)}',
                compact: true,
                color: NexusColors.retailAccent,
                icon: CupertinoIcons.money_dollar_circle_fill,
                onPressed: onSubmitExtraFee,
              )
            else if (canRate)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Record customer feedback',
                      style: NexusTextStyles.caption(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: NexusColors.warningBg,
                    borderRadius: BorderRadius.circular(999),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onRate,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              CupertinoIcons.star_fill,
                              size: 13,
                              color: NexusColors.retailAccentText,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Rate',
                              style: NexusTextStyles.caption(
                                color: NexusColors.retailAccentText,
                              ).copyWith(fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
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
