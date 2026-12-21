import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';
import 'package:app_nexus_service/features/shared/workflow_evidence_widgets.dart';

/// Technical Site Survey Queue (`SurveyPending` orders with optional re-survey loop).
class TechnicalSurveyScreen extends StatefulWidget {
  const TechnicalSurveyScreen({super.key});

  @override
  State<TechnicalSurveyScreen> createState() => _TechnicalSurveyScreenState();
}

class _TechnicalSurveyScreenState extends State<TechnicalSurveyScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  List<OrderWorkflowModel> _orders = const [];
  List<EquipmentModel> _equipment = const [];
  Map<String, String> _cityNames = const {};
  bool _equipmentLoadFailed = false;
  bool _loading = true;
  String? _error;
  int _loadSeq = 0;
  int? _lastDataVersion;
  String? _lastUsername;
  bool _scheduledLoad = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _resolveCityName(String cityCode) {
    final live = _cityNames[cityCode];
    if (live != null && live.isNotEmpty) return '$live ($cityCode)';
    return 'City $cityCode';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = NexusScope.of(context);
    final username = controller.session.username;
    final version = controller.dataVersion;

    if (!controller.isAuthenticated || controller.role != NexusRole.technical) {
      _lastUsername = username;
      _lastDataVersion = version;
      _loadSeq++;
      if (_orders.isNotEmpty ||
          _equipment.isNotEmpty ||
          _cityNames.isNotEmpty ||
          _query.isNotEmpty ||
          _loading ||
          _error != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _searchController.clear();
          setState(() {
            _orders = const [];
            _equipment = const [];
            _cityNames = const {};
            _equipmentLoadFailed = false;
            _query = '';
            _loading = false;
            _error = null;
          });
        });
      }
      return;
    }

    if (_lastUsername != username || _lastDataVersion != version) {
      final userChanged = _lastUsername != username;
      _lastUsername = username;
      _lastDataVersion = version;
      if (!_scheduledLoad) {
        _scheduledLoad = true;
        Future.microtask(() {
          _scheduledLoad = false;
          if (!mounted) return;
          if (userChanged) {
            _searchController.clear();
            setState(() {
              _orders = const [];
              _equipment = const [];
              _cityNames = const {};
              _equipmentLoadFailed = false;
              _query = '';
              _loading = true;
              _error = null;
            });
          }
          _loadQueue();
        });
      }
    }
  }

  Future<void> _loadQueue() async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.technical) {
      return;
    }
    final seq = ++_loadSeq;
    if (mounted && (_orders.isEmpty || _error != null) && !_loading) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final repo = controller.repository;
      var equipmentLoadFailed = false;
      final results = await Future.wait([
        repo.listTechnicalWorkflowQueue(stage: 'survey'),
        repo.listEquipmentStock().catchError((_) {
          equipmentLoadFailed = true;
          return const <EquipmentModel>[];
        }),
        if (_cityNames.isEmpty)
          repo.listCities().catchError((_) => const <CityModel>[])
        else
          Future.value(const <CityModel>[]),
      ]);
      if (!mounted || seq != _loadSeq) return;
      final cities = results[2] as List<CityModel>;
      setState(() {
        _orders = results[0] as List<OrderWorkflowModel>;
        _equipment = results[1] as List<EquipmentModel>;
        _equipmentLoadFailed = equipmentLoadFailed;
        if (cities.isNotEmpty) {
          _cityNames = {for (final c in cities) c.code: c.name};
        }
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _error = friendlyWorkflowError(e);
      });
    }
  }

  void _openWorkflowDetail(OrderWorkflowModel order) {
    showOrderDetailSheet(
      context,
      order.order,
      fetchLiveDetail: true,
      hidePricing: true,
    );
  }

  void _openSurveySheet(OrderWorkflowModel order) {
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Site Survey',
      subtitle: '${order.code} · ${order.customerName}',
      child: _SurveySubmissionSheet(
        order: order,
        cityName: _resolveCityName(order.cityCode),
        equipment: _equipment,
        equipmentLoadFailed: _equipmentLoadFailed,
        onSubmitted: (updated) {
          final ver = updated.latestSurvey?.version ?? 1;
          if (mounted) {
            showNexusToast(
              context,
              'Survey v$ver submitted · Sent to Tech-Lead for approval',
              rootOverlay: rootOverlay,
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final needle = _query.trim().toLowerCase();
    final filtered = needle.isEmpty
        ? _orders
        : _orders.where((o) {
            return o.code.toLowerCase().contains(needle) ||
                o.customerName.toLowerCase().contains(needle) ||
                o.address.toLowerCase().contains(needle) ||
                o.planName.toLowerCase().contains(needle);
          }).toList();

    return WorkflowRefreshScrollBody(
      onRefresh: _loadQueue,
      accentColor: NexusColors.technicalAccent,
      children: [
        const NexusPageHeader(
          title: 'Survey',
          subtitle: 'Site Checks & Cable Distance',
          role: NexusRole.technical,
        ),
        if (!_loading && _error == null && _orders.isNotEmpty) ...[
          BentoCard(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: TextField(
              controller: _searchController,
              maxLength: 120,
              textInputAction: TextInputAction.search,
              onChanged: (value) => setState(() => _query = value),
              onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
              decoration: InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: 'Search order, customer, address, plan...',
                prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(
                          CupertinoIcons.clear_circled_solid,
                          size: 18,
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (_loading)
          const BentoLoadingCard()
        else if (_error != null)
          BentoErrorCard(
            title: 'Unable to load surveys',
            message: _error!,
            onRetry: _loadQueue,
          )
        else if (_orders.isEmpty)
          BentoEmptyCard(
            icon: CupertinoIcons.checkmark_seal,
            iconColor: NexusColors.technicalAccent,
            iconBackground: NexusColors.technicalAccent.withValues(alpha: 0.12),
            title: 'No orders awaiting site survey.',
            subtitle: 'New paid orders appear here once ready for field checks.',
          )
        else if (filtered.isEmpty)
          BentoEmptyCard(
            icon: CupertinoIcons.search,
            iconColor: NexusColors.technicalAccent,
            iconBackground: NexusColors.technicalAccent.withValues(alpha: 0.12),
            title: 'No matching surveys',
            subtitle: 'No pending surveys match "${_query.trim()}".',
            action: NexusSecondaryButton(
              label: 'Clear Search',
              compact: true,
              foregroundColor: NexusColors.technicalAccent,
              onPressed: () {
                _searchController.clear();
                setState(() => _query = '');
              },
            ),
          )
        else
          for (final order in filtered) ...[
            _SurveyOrderCard(
              order: order,
              onStartSurvey: () => _openSurveySheet(order),
              onViewWorkflow: () => _openWorkflowDetail(order),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _SurveyOrderCard extends StatelessWidget {
  const _SurveyOrderCard({
    required this.order,
    required this.onStartSurvey,
    required this.onViewWorkflow,
  });

  final OrderWorkflowModel order;
  final VoidCallback onStartSurvey;
  final VoidCallback onViewWorkflow;

  @override
  Widget build(BuildContext context) {
    final latestSurvey = order.latestSurvey;
    final needsResurvey = latestSurvey?.decision == 'RejectedForResurvey';

    return BentoCard(
      onTap: onStartSurvey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: order.serviceType),
              needsResurvey
                  ? StatusPill.forStatus('RejectedForResurvey')
                  : StatusPill.forOrderStatus(order.status),
            ],
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: NexusColors.surfaceMuted,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${order.connectionCount}L',
                style: NexusTextStyles.monoCode(
                  fontSize: 12,
                  color: NexusColors.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(order.customerName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CopyableCodeBadge(rawCode: order.code, label: 'Order'),
              if (order.requestedProductName != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: NexusColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        CupertinoIcons.cube_box,
                        size: 13,
                        color: NexusColors.textSecondary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          order.requestedProductName!,
                          style: NexusTextStyles.caption(
                            color: NexusColors.textSecondary,
                          ).copyWith(fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            order.planName,
            style: NexusTextStyles.caption(color: NexusColors.textSecondary)
                .copyWith(fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(
                CupertinoIcons.location_solid,
                size: 13,
                color: NexusColors.technicalAccent,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  order.address,
                  style: NexusTextStyles.caption(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (needsResurvey) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: NexusColors.warningBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: NexusColors.warningText.withValues(alpha: 0.28),
                  width: 1,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      CupertinoIcons.arrow_counterclockwise_circle_fill,
                      size: 16,
                      color: NexusColors.warningText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (latestSurvey?.reviewNote ?? '').isNotEmpty
                          ? 'Re-survey requested: ${latestSurvey!.reviewNote}'
                          : 'Tech-Lead requested an updated site survey.',
                      style: NexusTextStyles.caption(
                        color: NexusColors.warningText,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: NexusPrimaryButton(
                  label: 'Submit Survey',
                  compact: true,
                  color: NexusColors.technicalAccent,
                  icon: CupertinoIcons.doc_text_search,
                  onPressed: onStartSurvey,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: NexusSecondaryButton(
                  label: 'View Workflow',
                  compact: true,
                  foregroundColor: NexusColors.technicalAccent,
                  onPressed: onViewWorkflow,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SurveySubmissionSheet extends StatefulWidget {
  const _SurveySubmissionSheet({
    required this.order,
    required this.cityName,
    required this.equipment,
    required this.equipmentLoadFailed,
    required this.onSubmitted,
  });

  final OrderWorkflowModel order;
  final String cityName;
  final List<EquipmentModel> equipment;
  final bool equipmentLoadFailed;
  final ValueChanged<OrderWorkflowModel> onSubmitted;

  @override
  State<_SurveySubmissionSheet> createState() => _SurveySubmissionSheetState();
}

class _SurveySubmissionSheetState extends State<_SurveySubmissionSheet> {
  final _distanceController = TextEditingController();
  bool _distanceOk = true;
  bool _serverAvailable = true;
  bool _landlineFeasible = true;
  int? _recommendedProductId;
  late final List<EquipmentModel> _activeEquipment;
  String? _inactiveEquipmentNotice;
  final _notesController = TextEditingController();

  Uint8List? _attachmentBytes;
  String? _attachmentFileName;
  String? _attachmentContentType;
  bool _submitting = false;

  static final TextInputFormatter _decimalFormatter =
      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'));

  bool get _isEquipmentLocked => widget.order.requestedProductId != null;

  String get _lockedEquipmentName {
    final id = widget.order.requestedProductId;
    if (id == null) return 'No equipment required';
    final fromOrder = widget.order.requestedProductName?.trim();
    if (fromOrder != null && fromOrder.isNotEmpty) return fromOrder;
    for (final e in widget.equipment) {
      if (e.id == id) return e.name;
    }
    return 'Equipment #$id';
  }

  @override
  void initState() {
    super.initState();
    _activeEquipment = widget.equipment.where((e) => e.active).toList()
      ..sort((a, b) {
        final aMatch = a.serviceType == widget.order.serviceType ? 0 : 1;
        final bMatch = b.serviceType == widget.order.serviceType ? 0 : 1;
        return aMatch.compareTo(bMatch);
      });
    final prev = widget.order.latestSurvey;
    if (_isEquipmentLocked) {
      _recommendedProductId = widget.order.requestedProductId;
    } else if (!widget.equipmentLoadFailed) {
      final candidateProductId = prev?.recommendedProductId;
      final candidateProductName = prev?.recommendedProductName;
      if (candidateProductId != null) {
        if (_activeEquipment.any((e) => e.id == candidateProductId)) {
          _recommendedProductId = candidateProductId;
        } else {
          final label = (candidateProductName != null &&
                  candidateProductName.trim().isNotEmpty)
              ? candidateProductName.trim()
              : '#$candidateProductId';
          _inactiveEquipmentNotice =
              'Previously selected equipment "$label" is no longer active and was cleared. Choose an active item or leave "No equipment required".';
        }
      }
    }
    if (prev != null) {
      if (prev.distanceMeters != null) {
        _distanceController.text = formatQuantity(prev.distanceMeters!);
      } else {
        final extraCableNameLower = kExtraCableItemName.toLowerCase();
        SurveyMaterialItemModel? extraCableItem;
        for (final m in prev.materials) {
          if (m.itemName.trim().toLowerCase() == extraCableNameLower &&
              m.unit.trim().toLowerCase() == kExtraCableUnit &&
              (m.unitPrice - kExtraCableRatePerMeterUsd).abs() < 0.0001 &&
              m.quantity > 0) {
            extraCableItem = m;
            break;
          }
        }
        if (extraCableItem != null) {
          _distanceController.text = formatQuantity(
            kFreeCableAllowanceMeters + extraCableItem.quantity,
          );
        }
      }
      _distanceOk = prev.distanceOk;
      _serverAvailable = prev.serverAvailable;
      if (prev.landlineFeasible != null) {
        _landlineFeasible = prev.landlineFeasible!;
      }
      if (prev.siteNotes.isNotEmpty) {
        _notesController.text = prev.siteNotes;
      }
    }
    _distanceController.addListener(_refreshTotals);
  }

  void _refreshTotals() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _distanceController.removeListener(_refreshTotals);
    _distanceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  bool get _needsLandlineCheck =>
      widget.order.serviceType == ServiceType.dialUp &&
      !widget.order.hasNexusLandline;

  Future<void> _submit() async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final rawDist = _distanceController.text.trim();
    final distanceMeters = rawDist.isEmpty ? null : double.tryParse(rawDist);
    if (rawDist.isNotEmpty &&
        (distanceMeters == null ||
            !hasAtMostTwoDecimals(distanceMeters) ||
            distanceMeters < 0 ||
            distanceMeters > 99999999.99)) {
      showNexusToast(
        context,
        'Enter a valid Loop / Cable Distance in meters.',
        isError: true,
      );
      return;
    }

    if (_attachmentBytes == null || _attachmentBytes!.isEmpty) {
      showNexusToast(
        context,
        'Please attach a site survey photo before submitting.',
        isError: true,
      );
      return;
    }

    final extraMeters = distanceMeters != null
        ? computeBillableExtraCableMeters(distanceMeters)
        : 0.0;

    final submitMaterials = <SurveyMaterialDraft>[
      if (extraMeters > 0)
        SurveyMaterialDraft(
          itemName: kExtraCableItemName,
          unit: kExtraCableUnit,
          quantity: extraMeters,
          unitPrice: kExtraCableRatePerMeterUsd,
          note: 'Over 100 m free allowance',
        ),
    ];

    final controller = NexusScope.read(context);
    setState(() => _submitting = true);
    try {
      final updated = await controller.repository.submitSurveyReport(
        widget.order.code,
        distanceMeters: distanceMeters,
        distanceOk: _distanceOk,
        serverAvailable: _serverAvailable,
        landlineFeasible: _needsLandlineCheck ? _landlineFeasible : null,
        recommendedProductId: _isEquipmentLocked
            ? widget.order.requestedProductId
            : _recommendedProductId,
        proposedEquipmentFee: 0,
        proposedInstallationFee: 0,
        siteNotes: _notesController.text.trim(),
        materials: submitMaterials,
        attachmentBytes: _attachmentBytes,
        attachmentFileName: _attachmentFileName,
        attachmentContentType: _attachmentContentType,
      );
      controller.notifyDataChanged();
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onSubmitted(updated);
    } catch (e) {
      if (mounted) {
        showNexusToast(context, friendlyWorkflowError(e), isError: true);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  EquipmentModel? get _selectedEquipment {
    final targetId = _isEquipmentLocked
        ? widget.order.requestedProductId
        : _recommendedProductId;
    if (targetId == null) return null;
    for (final e in _activeEquipment) {
      if (e.id == targetId) return e;
    }
    return null;
  }

  double _parseNonNeg(TextEditingController ctrl) {
    final val = double.tryParse(ctrl.text.trim());
    if (val == null || !val.isFinite || val < 0) return 0;
    return val;
  }

  @override
  Widget build(BuildContext context) {
    final prev = widget.order.latestSurvey;
    final needsResurvey = prev?.decision == 'RejectedForResurvey';
    final selectedEquip = _selectedEquipment;
    final lowStockWarning = selectedEquip != null &&
        selectedEquip.quantityInStock < widget.order.connectionCount;

    final totalMeters = roundUsd(_parseNonNeg(_distanceController));
    final extraMeters = computeBillableExtraCableMeters(totalMeters);
    final extraCableFee = computeExtraCableFee(extraMeters);
    final tax = computeNexusServiceTax(extraCableFee);
    final total = roundUsd(extraCableFee + tax);

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WorkflowStepBanner(
            status: widget.order.status,
            accentColor: NexusColors.technicalAccent,
          ),
          if (needsResurvey) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: NexusColors.warningBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: NexusColors.warningText.withValues(alpha: 0.28),
                  width: 1,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      CupertinoIcons.arrow_counterclockwise_circle_fill,
                      size: 16,
                      color: NexusColors.warningText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (prev?.reviewNote ?? '').trim().isNotEmpty
                          ? 'Tech-Lead re-survey note: ${prev!.reviewNote!.trim()}'
                          : 'Tech-Lead requested an updated site survey.',
                      style: NexusTextStyles.caption(
                        color: NexusColors.warningText,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text('ORDER CONTEXT', style: NexusTextStyles.eyebrow()),
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ContextLine(
                  'Plan & Lines',
                  '${widget.order.planName} × ${widget.order.connectionCount}',
                ),
                const SizedBox(height: 6),
                _ContextLine(
                  'Address',
                  '${widget.order.address} · ${widget.cityName}',
                ),
                const SizedBox(height: 6),
                _ContextLine(
                  'Requested Equip.',
                  widget.order.requestedProductName?.trim().isNotEmpty == true
                      ? widget.order.requestedProductName!.trim()
                      : 'None',
                ),
                const SizedBox(height: 10),
                NexusSecondaryButton(
                  label: 'View Workflow',
                  compact: true,
                  foregroundColor: NexusColors.technicalAccent,
                  icon: CupertinoIcons.doc_text,
                  onPressed: _submitting
                      ? null
                      : () => showOrderDetailSheet(
                            context,
                            widget.order.order,
                            fetchLiveDetail: true,
                            hidePricing: true,
                          ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text('SITE CHECKS', style: NexusTextStyles.eyebrow()),
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Loop / Cable Distance (meters)',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _distanceController,
                  enabled: !_submitting,
                  textInputAction: TextInputAction.next,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [_decimalFormatter],
                  style: NexusTextStyles.monoCode(fontSize: 15),
                  decoration: const InputDecoration(
                    hintText: 'e.g., 120',
                    suffixText: 'm',
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'First 100 m included free. Over 100 m auto-billed at \$1.00 / 10m (\$0.10/m).',
                  style: NexusTextStyles.caption(),
                ),
                const Divider(height: 20),
                WorkflowSwitchRow(
                  label: 'Distance Within Range',
                  value: _distanceOk,
                  enabled: !_submitting,
                  onChanged: (v) => setState(() => _distanceOk = v),
                ),
                const SizedBox(height: 8),
                WorkflowSwitchRow(
                  label: 'Server Port Available',
                  value: _serverAvailable,
                  enabled: !_submitting,
                  onChanged: (v) => setState(() => _serverAvailable = v),
                ),
                if (_needsLandlineCheck) ...[
                  const SizedBox(height: 8),
                  WorkflowSwitchRow(
                    label: 'Landline Feasible',
                    value: _landlineFeasible,
                    enabled: !_submitting,
                    onChanged: (v) => setState(() => _landlineFeasible = v),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text('EQUIPMENT', style: NexusTextStyles.eyebrow()),
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_isEquipmentLocked) ...[
                  Text('Assigned Equipment', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: NexusColors.surfaceMuted,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: NexusColors.borderSubtle,
                        width: 0.75,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: NexusColors.technicalAccent
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: const Icon(
                            CupertinoIcons.lock_fill,
                            size: 14,
                            color: NexusColors.technicalAccent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _lockedEquipmentName,
                                style: NexusTextStyles.bodyMedium().copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Locked from service order',
                                style: NexusTextStyles.caption(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  if (widget.equipmentLoadFailed) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: NexusColors.warningBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: NexusColors.warningText.withValues(alpha: 0.28),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              CupertinoIcons.exclamationmark_triangle_fill,
                              size: 15,
                              color: NexusColors.warningText,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Unable to load active equipment catalog. Pull to refresh before selecting recommended hardware.',
                              style: NexusTextStyles.caption(
                                color: NexusColors.warningText,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_inactiveEquipmentNotice != null) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: NexusColors.warningBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: NexusColors.warningText.withValues(alpha: 0.28),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              CupertinoIcons.exclamationmark_triangle_fill,
                              size: 15,
                              color: NexusColors.warningText,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _inactiveEquipmentNotice!,
                              style: NexusTextStyles.caption(
                                color: NexusColors.warningText,
                              ).copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  Text(
                    'Recommended Equipment',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int?>(
                    initialValue: _recommendedProductId,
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
                          'No equipment required',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final item in _activeEquipment)
                        DropdownMenuItem<int?>(
                          value: item.id,
                          child: Text(
                            '${item.name} (Stock: ${item.quantityInStock})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _submitting
                        ? null
                        : (id) => setState(() => _recommendedProductId = id),
                  ),
                ],
                if (lowStockWarning) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: NexusColors.warningBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          CupertinoIcons.exclamationmark_triangle_fill,
                          size: 15,
                          color: NexusColors.warningText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Low stock (${selectedEquip.quantityInStock} available vs ${formatLineCount(widget.order.connectionCount)} needed).',
                            style: NexusTextStyles.caption(
                              color: NexusColors.warningText,
                            ).copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text('EXTRA CABLE CHARGES', style: NexusTextStyles.eyebrow()),
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: NexusColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AUTO-CALCULATED EXTRA CABLE FEE',
                        style: NexusTextStyles.eyebrow(),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'First 100 m of Loop / Cable Distance is free; excess billed at \$1.00 / 10m (\$0.10/m).',
                        style: NexusTextStyles.caption(),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        extraMeters > 0
                            ? '${formatQuantity(totalMeters)} m − 100 m free = ${formatQuantity(extraMeters)} m × \$0.10/m = ${formatUsd(extraCableFee)}'
                            : 'Within 100 m free allowance · \$0.00',
                        style: NexusTextStyles.monoCode(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: extraCableFee > 0
                              ? NexusColors.readableAccent(
                                  NexusColors.technicalAccent,
                                )
                              : NexusColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: NexusColors.technicalAccent.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PROPOSED CHARGES PREVIEW',
                        style: NexusTextStyles.eyebrow(),
                      ),
                      const SizedBox(height: 8),
                      _SurveyPreviewRow(
                        'Extra Cable Pulling',
                        extraMeters > 0
                            ? '${formatQuantity(extraMeters)} m · ${formatUsd(extraCableFee)}'
                            : '\$0.00',
                        valueColor: extraCableFee > 0
                            ? NexusColors.textPrimary
                            : NexusColors.textTertiary,
                      ),
                      const SizedBox(height: 6),
                      _SurveyPreviewRow(
                        'Service Tax (12.24%)',
                        formatUsd(tax),
                        valueColor: tax > 0
                            ? NexusColors.textPrimary
                            : NexusColors.textTertiary,
                      ),
                      const Divider(height: 16),
                      _SurveyPreviewRow(
                        'Estimated Stage 2 Total',
                        formatUsd(total),
                        bold: true,
                        valueColor: NexusColors.readableAccent(
                          NexusColors.technicalAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text('EVIDENCE', style: NexusTextStyles.eyebrow()),
          ),
          EvidencePhotoPickerCard(
            title: 'Site Photo',
            requiredBadge: true,
            enabled: !_submitting,
            bytes: _attachmentBytes,
            fileName: _attachmentFileName,
            onPicked: (bytes, name, contentType) => setState(() {
              _attachmentBytes = bytes;
              _attachmentFileName = name;
              _attachmentContentType = contentType;
            }),
            onCleared: () => setState(() {
              _attachmentBytes = null;
              _attachmentFileName = null;
              _attachmentContentType = null;
            }),
          ),
          const SizedBox(height: 12),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Site Notes', style: NexusTextStyles.caption()),
                const SizedBox(height: 6),
                TextField(
                  controller: _notesController,
                  enabled: !_submitting,
                  maxLength: 1000,
                  textInputAction: TextInputAction.done,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText:
                        'Conduit condition, pole clearance, routing notes...',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: needsResurvey ? 'Resubmit Survey' : 'Submit Survey',
            isLoading: _submitting,
            color: NexusColors.technicalAccent,
            icon: CupertinoIcons.paperplane_fill,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _ContextLine extends StatelessWidget {
  const _ContextLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 108,
          child: Text(label, style: NexusTextStyles.caption()),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: NexusTextStyles.bodyMedium(),
          ),
        ),
      ],
    );
  }
}

class _SurveyPreviewRow extends StatelessWidget {
  const _SurveyPreviewRow(
    this.label,
    this.value, {
    this.bold = false,
    this.valueColor = NexusColors.textPrimary,
  });

  final String label;
  final String value;
  final bool bold;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: Text(
            label,
            style: bold
                ? NexusTextStyles.cardTitle()
                : NexusTextStyles.caption(),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: NexusTextStyles.monoCode(
              fontSize: bold ? 16 : 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }
}
