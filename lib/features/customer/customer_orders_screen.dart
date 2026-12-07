import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';

/// Customer Orders, New Service Request, & Service Rating (1–5 stars) list.
class CustomerOrdersScreen extends StatefulWidget {
  const CustomerOrdersScreen({super.key});

  @override
  State<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends State<CustomerOrdersScreen> {
  List<OrderModel> _orders = const [];
  List<ServiceRequestModel> _requests = const [];
  List<ServicePlanModel> _plans = const [];
  List<CityModel> _cities = const [];
  List<PublicEquipmentModel> _equipment = const [];
  final Map<String, OrderFeedbackItem> _feedbackByCode = {};
  final Set<String> _ratedCodes = {};

  bool _loading = false;
  bool _openingRequestSheet = false;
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
        _loadData(resetCache: userChanged);
      });
    }
  }

  String _cityName(String code) {
    for (final city in _cities) {
      if (city.code == code) return city.name;
    }
    return NexusMockData.cityName(code);
  }

  Future<void> _loadData({bool resetCache = false}) async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.customer) {
      _loadSeq++;
      setState(() {
        _orders = const [];
        _requests = const [];
        _plans = const [];
        _cities = const [];
        _equipment = const [];
        _feedbackByCode.clear();
        _ratedCodes.clear();
        _loading = false;
        _error = null;
      });
      return;
    }

    final seq = ++_loadSeq;
    setState(() {
      if (resetCache) {
        _orders = const [];
        _requests = const [];
        _feedbackByCode.clear();
        _ratedCodes.clear();
      }
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait<dynamic>([
        controller.repository.listCustomerOrders(),
        controller.repository.listPlans(),
        controller.repository.listCustomerRequests(),
        controller.repository.listCities(),
        controller.repository.listPublicEquipment().catchError(
              (_) => const <PublicEquipmentModel>[],
            ),
      ]);
      if (!mounted || seq != _loadSeq) return;
      final orders = results[0] as List<OrderModel>;
      final plans = (results[1] as List<ServicePlanModel>)
          .where((p) => p.active)
          .toList();
      final requests = results[2] as List<ServiceRequestModel>;
      final cities = results[3] as List<CityModel>;
      final equipment = results[4] as List<PublicEquipmentModel>;

      // Hydrate feedback on live Connected orders so already-rated orders render stars cleanly.
      final connectedWithoutFeedback = orders
          .where((o) => o.status == 'Connected' && o.feedbackRating == null)
          .toList();
      final hydratedFeedback = <String, OrderFeedbackItem>{};
      if (connectedWithoutFeedback.isNotEmpty) {
        final detailResults = await Future.wait(
          connectedWithoutFeedback.map(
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
        _plans = plans.isNotEmpty
            ? plans
            : NexusMockData.plans.where((p) => p.active).toList();
        _requests = requests;
        _cities = cities.isNotEmpty ? cities : List.of(NexusMockData.cities);
        _equipment = equipment;
        if (resetCache) {
          _feedbackByCode.clear();
        }
        _feedbackByCode.addAll(hydratedFeedback);
        _error = null;
      });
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

  Future<void> _openNewRequestSheet() async {
    if (_openingRequestSheet) return;
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.customer) {
      return;
    }

    _openingRequestSheet = true;
    try {
      final results = await Future.wait<dynamic>([
        _plans.isEmpty
            ? controller.repository
                .listPlans()
                .catchError((_) => const <ServicePlanModel>[])
            : Future.value(_plans),
        _cities.isEmpty
            ? controller.repository
                .listCities()
                .catchError((_) => const <CityModel>[])
            : Future.value(_cities),
        _equipment.isEmpty
            ? controller.repository
                .listPublicEquipment()
                .catchError((_) => const <PublicEquipmentModel>[])
            : Future.value(_equipment),
      ]);

      final activePlans = (results[0] as List<ServicePlanModel>)
          .where((p) => p.active)
          .toList();
      final plans = activePlans.isNotEmpty
          ? activePlans
          : NexusMockData.plans.where((p) => p.active).toList();
      final rawCities = results[1] as List<CityModel>;
      final cities =
          rawCities.isNotEmpty ? rawCities : List.of(NexusMockData.cities);
      final equipment = results[2] as List<PublicEquipmentModel>;

      if (!mounted) return;
      setState(() {
        _plans = plans;
        _cities = cities;
        _equipment = equipment;
      });

      await showNexusBottomSheet<void>(
        context,
        title: 'New Service Request',
        subtitle: 'Submit for Store confirmation & site survey',
        child: _NewServiceRequestForm(
          plans: plans,
          cities: cities,
          equipment: equipment,
        ),
      );
    } finally {
      _openingRequestSheet = false;
    }
  }

  void _markRated(String orderCode) {
    if (!mounted) return;
    setState(() => _ratedCodes.add(orderCode));
  }

  @override
  Widget build(BuildContext context) {
    final controller = NexusScope.of(context);
    final confirmedIds = _orders.map((o) => o.requestId).toSet();
    final pendingRequests =
        _requests.where((r) => !confirmedIds.contains(r.id)).toList();

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: _loadData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 114),
          children: [
            NexusPageHeader(
              title: 'My Orders',
              subtitle: 'Track Progress & Rate Service',
              role: NexusRole.customer,
              trailingAction: NexusHeaderActionPill(
                label: 'Request',
                icon: CupertinoIcons.add,
                color: NexusColors.customerAccent,
                onPressed: _openNewRequestSheet,
              ),
            ),
            if (_loading && _orders.isEmpty && pendingRequests.isEmpty) ...[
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
            if (pendingRequests.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'PENDING REQUESTS (${pendingRequests.length})',
                  style: NexusTextStyles.eyebrow(),
                ),
              ),
              for (final req in pendingRequests) ...[
                BentoCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: NexusColors.warningText.withValues(alpha: 0.24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BentoHeaderRow(
                        badges: [
                          ServiceTypeBadge(type: req.type),
                          StatusPill.forStatus('Pending'),
                        ],
                        trailing: Text(
                          '#${req.id}',
                          style: NexusTextStyles.monoCode(
                            color: NexusColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(req.planName, style: NexusTextStyles.cardTitle()),
                      const SizedBox(height: 2),
                      Text(
                        '${req.connectionCount} line(s) · ${_cityName(req.cityCode)}${req.requestedProductName != null ? ' · ${req.requestedProductName}' : ''}',
                        style: NexusTextStyles.caption(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            CupertinoIcons.clock,
                            size: 13,
                            color: NexusColors.warningText,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Awaiting Retail confirmation',
                              style: NexusTextStyles.caption(
                                color: NexusColors.warningText,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 4),
            ],
            if (_orders.isEmpty && !_loading)
              const BentoEmptyCard(
                icon: CupertinoIcons.cube_box,
                iconColor: NexusColors.customerAccent,
                iconBackground: NexusColors.successBg,
                title: 'No orders yet',
                subtitle:
                    'Tap Request above to apply for Broadband, Dial-Up, or Landline service.',
              )
            else
              for (final order in _orders) ...[
                _buildOrderCard(context, order, controller.isAuthenticated),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
    );
  }

  Widget _buildOrderCard(
    BuildContext context,
    OrderModel order,
    bool isAuthenticated,
  ) {
    final hydrated = _feedbackByCode[order.code];
    final effectiveRating = order.feedbackRating ?? hydrated?.rating;
    final effectiveComment = order.feedbackComment ?? hydrated?.comment;
    final isLocallyRated = _ratedCodes.contains(order.code);
    final isHalted =
        order.status == 'NotFeasible' || order.status == 'Cancelled';
    final isClosed = order.status == 'TemporarilyInactive' ||
        order.status == 'PermanentlyInactive';
    final stepIndex = orderWorkflowStepIndex(order.status);

    return BentoCard(
      onTap: () => showOrderDetailSheet(
        context,
        order,
        allowRating: true,
        fetchLiveDetail: isAuthenticated,
        onUpdated: () => _markRated(order.code),
      ),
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
          Text(order.planName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 4),
          Text(
            _buildOrderLineSummary(order),
            style: NexusTextStyles.caption(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (order.status != 'Connected' && !isClosed) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: isHalted ? 0.25 : (stepIndex + 1) / 8.0,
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
                      ? friendlyOrderStatusLabel(order.status)
                      : 'Step ${stepIndex + 1} of 8',
                  style: NexusTextStyles.caption(
                    color: isHalted
                        ? NexusColors.dangerText
                        : NexusColors.customerAccent,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
          if (order.additionalChargeTotal > 0) ...[
            const SizedBox(height: 8),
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
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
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
          const Divider(height: 22),
          if (effectiveRating != null)
            Row(
              children: [
                for (var s = 0; s < 5; s++)
                  Icon(
                    s < effectiveRating
                        ? CupertinoIcons.star_fill
                        : CupertinoIcons.star,
                    size: 16,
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
          else if (isLocallyRated)
            Row(
              children: [
                const Icon(
                  CupertinoIcons.checkmark_seal_fill,
                  size: 16,
                  color: NexusColors.successText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Feedback submitted',
                    style: NexusTextStyles.caption(
                      color: NexusColors.successText,
                    ),
                  ),
                ),
              ],
            )
          else if (order.status == 'Connected')
            NexusPrimaryButton(
              label: 'Rate Service (1–5 Stars)',
              compact: true,
              color: NexusColors.customerAccent,
              icon: CupertinoIcons.star_fill,
              onPressed: () => showFeedbackRatingSheet(
                context,
                order,
                onSubmitted: () => _markRated(order.code),
              ),
            )
          else
            Text(
              'Tap to view progress, reports & timeline',
              style: NexusTextStyles.caption(),
            ),
        ],
      ),
    );
  }

  String _buildOrderLineSummary(OrderModel order) {
    final parts = <String>[
      '${order.connectionCount} line(s)',
      _cityName(order.cityCode),
      '${formatUsd(order.snapshotPrice)}/cycle',
      if (order.requestedProductName != null) order.requestedProductName!,
    ];
    return parts.join(' · ');
  }
}

class _NewServiceRequestForm extends StatefulWidget {
  const _NewServiceRequestForm({
    required this.plans,
    required this.cities,
    required this.equipment,
  });

  final List<ServicePlanModel> plans;
  final List<CityModel> cities;
  final List<PublicEquipmentModel> equipment;

  @override
  State<_NewServiceRequestForm> createState() => _NewServiceRequestFormState();
}

class _NewServiceRequestFormState extends State<_NewServiceRequestForm> {
  final TextEditingController _addressCtrl = TextEditingController();
  late ServicePlanModel _selectedPlan;
  int _connectionCount = 1;
  bool _hasNexusLandline = false;
  int? _selectedProductId;
  String? _customCityCode;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _selectedPlan = widget.plans.first;
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.customer) {
      showNexusToast(
        context,
        'Sign in as Customer to submit requests.',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      final created = await controller.repository.createCustomerRequest(
        planId: _selectedPlan.id,
        hasNexusLandline: _hasNexusLandline,
        connectionCount: _connectionCount,
        address:
            _addressCtrl.text.trim().isEmpty ? null : _addressCtrl.text.trim(),
        cityCode: _customCityCode,
        requestedProductId: _selectedProductId,
      );
      controller.notifyDataChanged();
      if (!mounted) return;
      Navigator.of(context).pop();
      showNexusToast(
        context,
        'Submitted request #${created.id} · ${created.planName}',
      );
    } on NexusApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        'Unable to submit service request.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final perLineDeposit = _selectedPlan.type.standardDeposit;
    final grossDeposit = perLineDeposit * _connectionCount;
    final discountPct = bulkDepositDiscountPercent(_connectionCount);
    final requiredDeposit =
        roundUsd(grossDeposit * (100 - discountPct) / 100.0);
    final isDialUp = _selectedPlan.type == ServiceType.dialUp;
    final advancePerLine = _selectedPlan.advancePerConnection;

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(14),
            backgroundColor: NexusColors.surfaceMuted,
            borderColor: NexusColors.borderSubtle,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                    for (final plan in widget.plans)
                      DropdownMenuItem(
                        value: plan.id,
                        child: Text(
                          '${plan.name} (${plan.type.code}) · ${formatUsd(plan.price)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (id) {
                          if (id == null) return;
                          final next =
                              widget.plans.firstWhere((p) => p.id == id);
                          setState(() {
                            _selectedPlan = next;
                            if (next.type != ServiceType.dialUp) {
                              _hasNexusLandline = false;
                            }
                          });
                        },
                ),
                const SizedBox(height: 12),
                Text(
                  'Preferred Modem / Router (Optional)',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<int?>(
                  initialValue: widget.equipment
                          .any((e) => e.id == _selectedProductId)
                      ? _selectedProductId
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
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text(
                        'No preference / Choose later',
                        overflow: TextOverflow.ellipsis,
                      ),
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
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Connections (Lines)',
                        style: NexusTextStyles.caption(),
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: NexusColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: NexusColors.borderSubtle),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: _submitting || _connectionCount <= 1
                                ? null
                                : () => setState(() => _connectionCount--),
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              CupertinoIcons.minus_circle,
                              size: 19,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              '$_connectionCount',
                              style: NexusTextStyles.monoCode(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _submitting || _connectionCount >= 100
                                ? null
                                : () => setState(() => _connectionCount++),
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            padding: EdgeInsets.zero,
                            icon: const Icon(
                              CupertinoIcons.plus_circle,
                              size: 19,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const [1, 10, 15, 25, 51])
                      ChoiceChip(
                        showCheckmark: false,
                        shape: const StadiumBorder(),
                        selectedColor:
                            NexusColors.customerAccent.withValues(alpha: 0.14),
                        backgroundColor: NexusColors.surfaceMuted,
                        side: BorderSide(
                          color: _connectionCount == preset
                              ? NexusColors.customerAccent
                              : NexusColors.hairline,
                        ),
                        labelStyle: NexusTextStyles.monoCode(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _connectionCount == preset
                              ? NexusColors.customerAccent
                              : NexusColors.textPrimary,
                        ),
                        label: Text('$preset'),
                        selected: _connectionCount == preset,
                        onSelected: _submitting
                            ? null
                            : (_) => setState(() => _connectionCount = preset),
                      ),
                  ],
                ),
                if (isDialUp) ...[
                  const Divider(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Existing Nexus Landline',
                              style: NexusTextStyles.bodyMedium(),
                            ),
                            Text(
                              'If unchecked, Technical verifies landline feasibility during site survey.',
                              style: NexusTextStyles.caption(),
                            ),
                          ],
                        ),
                      ),
                      CupertinoSwitch(
                        value: _hasNexusLandline,
                        activeTrackColor: NexusColors.customerAccent,
                        onChanged: _submitting
                            ? null
                            : (v) => setState(() => _hasNexusLandline = v),
                      ),
                    ],
                  ),
                ],
                const Divider(height: 20),
                Text(
                  'Install City (Optional Override)',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String?>(
                  initialValue: widget.cities.any((c) => c.code == _customCityCode)
                      ? _customCityCode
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
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Use profile city'),
                    ),
                    for (final city in widget.cities)
                      DropdownMenuItem<String?>(
                        value: city.code,
                        child: Text(
                          '${city.code} · ${city.name}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _customCityCode = v),
                ),
                const SizedBox(height: 12),
                Text(
                  'Install Address (Optional Override)',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _addressCtrl,
                  enabled: !_submitting,
                  decoration: const InputDecoration(
                    hintText: 'Leave blank to use profile address',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          BentoCard(
            padding: const EdgeInsets.all(14),
            backgroundColor: NexusColors.surfaceMuted,
            borderColor: NexusColors.borderSubtle,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BULK DEPOSIT WAIVER PREVIEW',
                  style: NexusTextStyles.eyebrow(),
                ),
                const SizedBox(height: 8),
                _PreviewRow('Gross Deposit', formatUsd(grossDeposit)),
                _PreviewRow(
                  'Bulk Waiver ($discountPct%)',
                  '-${formatUsd(roundUsd(grossDeposit - requiredDeposit))}',
                ),
                if (advancePerLine != null && advancePerLine > 0)
                  _PreviewRow(
                    'Advance Policy',
                    '${formatUsd(advancePerLine)} / line',
                  ),
                const Divider(height: 14),
                _PreviewRow(
                  'Required Security Deposit',
                  formatUsd(requiredDeposit),
                  bold: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: _submitting ? 'Submitting...' : 'Submit Service Request',
            color: NexusColors.customerAccent,
            icon: CupertinoIcons.paperplane_fill,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  const _PreviewRow(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style:
                  bold ? NexusTextStyles.bodyMedium() : NexusTextStyles.caption(),
            ),
          ),
          Text(
            value,
            style: NexusTextStyles.monoCode(
              fontSize: bold ? 13.5 : 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
