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
import 'package:app_nexus_service/features/shared/workflow_evidence_widgets.dart';

/// Technical Site Survey Queue (`SurveyPending` orders with optional re-survey loop).
class TechnicalSurveyScreen extends StatefulWidget {
  const TechnicalSurveyScreen({super.key});

  @override
  State<TechnicalSurveyScreen> createState() => _TechnicalSurveyScreenState();
}

class _TechnicalSurveyScreenState extends State<TechnicalSurveyScreen> {
  List<OrderWorkflowModel> _orders = const [];
  List<EquipmentModel> _equipment = const [];
  bool _loading = true;
  String? _error;
  int _loadSeq = 0;
  int? _lastDataVersion;
  String? _lastUsername;
  bool _scheduledLoad = false;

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
          _loading ||
          _error != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _orders = const [];
            _equipment = const [];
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
            setState(() {
              _orders = const [];
              _equipment = const [];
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
      final results = await Future.wait([
        repo.listTechnicalWorkflowQueue(stage: 'survey'),
        repo.listEquipmentStock(),
      ]);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _orders = results[0] as List<OrderWorkflowModel>;
        _equipment = results[1] as List<EquipmentModel>;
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

  void _openSurveySheet(OrderWorkflowModel order) {
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Site Survey',
      subtitle: '${order.code} · ${order.customerName}',
      child: _SurveySubmissionSheet(
        order: order,
        equipment: _equipment,
        onSubmitted: (updated) {
          final ver = updated.latestSurvey?.version ?? 1;
          if (mounted) {
            showNexusToast(
              context,
              'Survey v$ver submitted · Sent to Tech-Lead for pricing',
              rootOverlay: rootOverlay,
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WorkflowRefreshScrollBody(
      onRefresh: _loadQueue,
      accentColor: NexusColors.technicalAccent,
      children: [
        const NexusPageHeader(
          title: 'Survey',
          subtitle: 'Site Checks & Material Estimates',
          role: NexusRole.technical,
        ),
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
        else
          for (final order in _orders) ...[
            _SurveyOrderCard(
              order: order,
              onStartSurvey: () => _openSurveySheet(order),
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
  });

  final OrderWorkflowModel order;
  final VoidCallback onStartSurvey;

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
          NexusPrimaryButton(
            label: 'Submit Survey',
            compact: true,
            color: NexusColors.technicalAccent,
            icon: CupertinoIcons.doc_text_search,
            onPressed: onStartSurvey,
          ),
        ],
      ),
    );
  }
}

class _SurveySubmissionSheet extends StatefulWidget {
  const _SurveySubmissionSheet({
    required this.order,
    required this.equipment,
    required this.onSubmitted,
  });

  final OrderWorkflowModel order;
  final List<EquipmentModel> equipment;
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
  final _equipFeeController = TextEditingController();
  final _installFeeController = TextEditingController();
  final _extraCableController = TextEditingController();
  final _notesController = TextEditingController();

  final List<SurveyMaterialDraft> _materials = [];
  bool _showMaterialForm = false;
  final _matNameController = TextEditingController();
  final _matUnitController = TextEditingController(text: 'm');
  final _matQtyController = TextEditingController(text: '1');
  final _matPriceController = TextEditingController();

  Uint8List? _attachmentBytes;
  String? _attachmentFileName;
  String? _attachmentContentType;
  bool _submitting = false;

  static final TextInputFormatter _decimalFormatter =
      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'));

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
    final candidateProductId =
        prev != null ? prev.recommendedProductId : widget.order.requestedProductId;
    final candidateProductName = prev != null
        ? prev.recommendedProductName
        : widget.order.requestedProductName;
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
    if (prev != null) {
      if (prev.distanceMeters != null) {
        final dist = prev.distanceMeters!;
        _distanceController.text = dist == dist.roundToDouble()
            ? dist.toStringAsFixed(0)
            : dist.toStringAsFixed(2);
      }
      _distanceOk = prev.distanceOk;
      _serverAvailable = prev.serverAvailable;
      if (prev.landlineFeasible != null) {
        _landlineFeasible = prev.landlineFeasible!;
      }
      if (prev.proposedEquipmentFee > 0) {
        _equipFeeController.text = prev.proposedEquipmentFee.toStringAsFixed(2);
      }
      if (prev.proposedInstallationFee > 0) {
        _installFeeController.text =
            prev.proposedInstallationFee.toStringAsFixed(2);
      }
      if (prev.siteNotes.isNotEmpty) {
        _notesController.text = prev.siteNotes;
      }
      final extraCableNameLower = kExtraCableItemName.toLowerCase();
      SurveyMaterialItemModel? extraCableItem;
      for (final m in prev.materials) {
        if (m.itemName.trim().toLowerCase() == extraCableNameLower) {
          extraCableItem ??= m;
          continue;
        }
        _materials.add(
          SurveyMaterialDraft(
            itemName: m.itemName,
            unit: m.unit,
            quantity: m.quantity,
            unitPrice: m.unitPrice,
            note: m.note,
          ),
        );
      }
      if (extraCableItem != null && extraCableItem.quantity > 0) {
        final q = extraCableItem.quantity;
        _extraCableController.text = q == q.roundToDouble()
            ? q.toStringAsFixed(0)
            : q.toStringAsFixed(2);
      }
    }
    _equipFeeController.addListener(_refreshTotals);
    _installFeeController.addListener(_refreshTotals);
    _extraCableController.addListener(_refreshTotals);
  }

  void _refreshTotals() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _equipFeeController.removeListener(_refreshTotals);
    _installFeeController.removeListener(_refreshTotals);
    _extraCableController.removeListener(_refreshTotals);
    _distanceController.dispose();
    _equipFeeController.dispose();
    _installFeeController.dispose();
    _extraCableController.dispose();
    _notesController.dispose();
    _matNameController.dispose();
    _matUnitController.dispose();
    _matQtyController.dispose();
    _matPriceController.dispose();
    super.dispose();
  }

  bool get _needsLandlineCheck =>
      widget.order.serviceType == ServiceType.dialUp &&
      !widget.order.hasNexusLandline;

  void _addMaterial() {
    if (_submitting) return;
    final name = _matNameController.text.trim();
    if (name.isEmpty) {
      showNexusToast(context, 'Enter a material name.', isError: true);
      return;
    }
    final qty = double.tryParse(_matQtyController.text.trim()) ?? -1;
    if (!hasAtMostTwoDecimals(qty) || qty < 0.01 || qty > 99999999.99) {
      showNexusToast(
        context,
        'Enter a valid material quantity above zero.',
        isError: true,
      );
      return;
    }
    final rawPrice = _matPriceController.text.trim();
    final price = rawPrice.isEmpty ? 0.0 : (double.tryParse(rawPrice) ?? -1);
    if (!hasAtMostTwoDecimals(price) || price < 0 || price > 9999999999.99) {
      showNexusToast(
        context,
        'Enter a valid unit price.',
        isError: true,
      );
      return;
    }
    final unit = _matUnitController.text.trim().isEmpty
        ? 'unit'
        : _matUnitController.text.trim();

    setState(() {
      _materials.add(
        SurveyMaterialDraft(
          itemName: name,
          unit: unit,
          quantity: qty,
          unitPrice: roundUsd(price),
        ),
      );
      _matNameController.clear();
      _matQtyController.text = '1';
      _matPriceController.clear();
      _showMaterialForm = false;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_matNameController.text.trim().isNotEmpty) {
      setState(() => _showMaterialForm = true);
      showNexusToast(
        context,
        'Tap "Add Item" to include your draft material, or clear it first.',
        isError: true,
      );
      return;
    }

    final rawDist = _distanceController.text.trim();
    final distanceMeters = rawDist.isEmpty ? null : double.tryParse(rawDist);
    if (rawDist.isNotEmpty &&
        (distanceMeters == null ||
            !hasAtMostTwoDecimals(distanceMeters) ||
            distanceMeters < 0 ||
            distanceMeters > 99999999.99)) {
      showNexusToast(
        context,
        'Enter a valid distance in meters.',
        isError: true,
      );
      return;
    }

    final eqFeeRaw = _equipFeeController.text.trim();
    final equipFee = eqFeeRaw.isEmpty ? 0.0 : double.tryParse(eqFeeRaw);
    if (equipFee == null ||
        !hasAtMostTwoDecimals(equipFee) ||
        equipFee < 0 ||
        equipFee > 9999999999.99) {
      showNexusToast(
        context,
        'Enter a valid equipment fee.',
        isError: true,
      );
      return;
    }

    final instFeeRaw = _installFeeController.text.trim();
    final installFee = instFeeRaw.isEmpty ? 0.0 : double.tryParse(instFeeRaw);
    if (installFee == null ||
        !hasAtMostTwoDecimals(installFee) ||
        installFee < 0 ||
        installFee > 9999999999.99) {
      showNexusToast(
        context,
        'Enter a valid installation fee.',
        isError: true,
      );
      return;
    }

    final rawExtraCable = _extraCableController.text.trim();
    final extraCableMeters =
        rawExtraCable.isEmpty ? 0.0 : double.tryParse(rawExtraCable);
    if (extraCableMeters == null ||
        !hasAtMostTwoDecimals(extraCableMeters) ||
        extraCableMeters < 0 ||
        extraCableMeters > 99999999.99) {
      showNexusToast(
        context,
        'Enter a valid extra cable length in meters.',
        isError: true,
      );
      return;
    }

    final submitMaterials = <SurveyMaterialDraft>[
      if (extraCableMeters > 0)
        SurveyMaterialDraft(
          itemName: kExtraCableItemName,
          unit: kExtraCableUnit,
          quantity: roundUsd(extraCableMeters),
          unitPrice: kExtraCableRatePerMeterUsd,
          note: 'Auto-calculated at \$1.00 per 10m (\$0.10/m)',
        ),
      ..._materials,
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
        recommendedProductId: _recommendedProductId,
        proposedEquipmentFee: roundUsd(equipFee),
        proposedInstallationFee: roundUsd(installFee),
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
    if (_recommendedProductId == null) return null;
    for (final e in _activeEquipment) {
      if (e.id == _recommendedProductId) return e;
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

    final equipFee = roundUsd(_parseNonNeg(_equipFeeController));
    final installFee = roundUsd(_parseNonNeg(_installFeeController));
    final extraCableMeters = roundUsd(_parseNonNeg(_extraCableController));
    final extraCableFee = computeExtraCableFee(extraCableMeters);
    final otherMaterialTotal = roundUsd(
      _materials.fold<double>(
        0.0,
        (sum, item) => sum + roundUsd(item.quantity * item.unitPrice),
      ),
    );
    final subtotal =
        roundUsd(equipFee + installFee + extraCableFee + otherMaterialTotal);
    final tax = computeNexusServiceTax(subtotal);
    final total = roundUsd(subtotal + tax);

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
            child: Text('SITE CHECKS', style: NexusTextStyles.eyebrow()),
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Distance (meters)', style: NexusTextStyles.caption()),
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
                    hintText: 'e.g., 85',
                    suffixText: 'm',
                  ),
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
            child: Text('EQUIPMENT & FEES', style: NexusTextStyles.eyebrow()),
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                Text('Recommended Equipment', style: NexusTextStyles.caption()),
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
                          '${item.name} · ${formatUsd(item.replacementPrice)} · Stock ${item.quantityInStock}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (id) => setState(() => _recommendedProductId = id),
                ),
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
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Equipment Fee (\$)',
                            style: NexusTextStyles.caption(),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _equipFeeController,
                            enabled: !_submitting,
                            textInputAction: TextInputAction.next,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [_decimalFormatter],
                            style: NexusTextStyles.monoCode(fontSize: 14),
                            decoration: const InputDecoration(
                              prefixText: '\$ ',
                              hintText: '0.00',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Installation Fee (\$)',
                            style: NexusTextStyles.caption(),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _installFeeController,
                            enabled: !_submitting,
                            textInputAction: TextInputAction.next,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [_decimalFormatter],
                            style: NexusTextStyles.monoCode(fontSize: 14),
                            decoration: const InputDecoration(
                              prefixText: '\$ ',
                              hintText: '0.00',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text('MATERIALS', style: NexusTextStyles.eyebrow()),
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Extra Cable Pulling (meters)',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _extraCableController,
                  enabled: !_submitting,
                  textInputAction: TextInputAction.next,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [_decimalFormatter],
                  style: NexusTextStyles.monoCode(fontSize: 14),
                  decoration: const InputDecoration(
                    hintText: 'e.g., 13',
                    suffixText: 'm',
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: NexusColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Auto-priced at \$1.00 / 10m (\$0.10/m)',
                          style: NexusTextStyles.caption(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        extraCableMeters > 0
                            ? '${formatQuantity(extraCableMeters)} m · ${formatUsd(extraCableFee)}'
                            : '\$0.00',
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
                const Divider(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Extra Materials',
                        style: NexusTextStyles.cardTitle(),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _submitting
                          ? null
                          : () => setState(
                                () => _showMaterialForm = !_showMaterialForm,
                              ),
                      style: TextButton.styleFrom(
                        foregroundColor: NexusColors.readableAccent(
                          NexusColors.technicalAccent,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: const Size(44, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(
                        _showMaterialForm
                            ? CupertinoIcons.minus_circle
                            : CupertinoIcons.plus_circle_fill,
                        size: 16,
                      ),
                      label:
                          Text(_showMaterialForm ? 'Close' : 'Add Material'),
                    ),
                  ],
                ),
                if (_materials.isEmpty && !_showMaterialForm) ...[
                  const SizedBox(height: 4),
                  Text(
                    'No additional custom materials added.',
                    style: NexusTextStyles.caption(),
                  ),
                ],
                if (_materials.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  for (var i = 0; i < _materials.length; i++) ...[
                    _MaterialDraftRow(
                      item: _materials[i],
                      onRemove: _submitting
                          ? null
                          : () => setState(() => _materials.removeAt(i)),
                    ),
                    if (i != _materials.length - 1) const SizedBox(height: 6),
                  ],
                ],
                if (_showMaterialForm) ...[
                  const Divider(height: 20),
                  Text('Material Name', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _matNameController,
                    enabled: !_submitting,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      hintText: 'e.g., Outdoor Fiber Drop',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Unit', style: NexusTextStyles.caption()),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _matUnitController,
                              enabled: !_submitting,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(hintText: 'm'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Qty', style: NexusTextStyles.caption()),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _matQtyController,
                              enabled: !_submitting,
                              textInputAction: TextInputAction.next,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              inputFormatters: [_decimalFormatter],
                              style: NexusTextStyles.monoCode(fontSize: 13.5),
                              decoration: const InputDecoration(hintText: '1'),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Unit Price',
                              style: NexusTextStyles.caption(),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _matPriceController,
                              enabled: !_submitting,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _addMaterial(),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              inputFormatters: [_decimalFormatter],
                              style: NexusTextStyles.monoCode(fontSize: 13.5),
                              decoration: const InputDecoration(
                                hintText: '0.00',
                                prefixText: '\$ ',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  NexusSecondaryButton(
                    label: 'Add Item',
                    compact: true,
                    foregroundColor: NexusColors.technicalAccent,
                    icon: CupertinoIcons.plus,
                    onPressed: _submitting ? null : _addMaterial,
                  ),
                ],
                const SizedBox(height: 16),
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
                        'Equipment',
                        formatUsd(equipFee),
                        valueColor: equipFee > 0
                            ? NexusColors.textPrimary
                            : NexusColors.textTertiary,
                      ),
                      const SizedBox(height: 4),
                      _SurveyPreviewRow(
                        'Installation',
                        formatUsd(installFee),
                        valueColor: installFee > 0
                            ? NexusColors.textPrimary
                            : NexusColors.textTertiary,
                      ),
                      const SizedBox(height: 4),
                      _SurveyPreviewRow(
                        'Extra Cable Pulling',
                        formatUsd(extraCableFee),
                        valueColor: extraCableFee > 0
                            ? NexusColors.textPrimary
                            : NexusColors.textTertiary,
                      ),
                      const SizedBox(height: 4),
                      _SurveyPreviewRow(
                        'Other Materials',
                        formatUsd(otherMaterialTotal),
                        valueColor: otherMaterialTotal > 0
                            ? NexusColors.textPrimary
                            : NexusColors.textTertiary,
                      ),
                      const SizedBox(height: 4),
                      _SurveyPreviewRow('Subtotal', formatUsd(subtotal)),
                      const SizedBox(height: 4),
                      _SurveyPreviewRow(
                        '12.24% Service Tax',
                        formatUsd(tax),
                      ),
                      const Divider(height: 16),
                      _SurveyPreviewRow(
                        'Total Proposed Extra',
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
          if (prev?.attachmentDocumentId != null && _attachmentBytes == null)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6),
              child: Text(
                'Previous site photo on file — attach a new photo to replace.',
                style: NexusTextStyles.caption(),
              ),
            ),
          EvidencePhotoPickerCard(
            title: 'Site Photo',
            requiredBadge: false,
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
                  textInputAction: TextInputAction.done,
                  maxLines: 3,
                  decoration: const InputDecoration(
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

class _MaterialDraftRow extends StatelessWidget {
  const _MaterialDraftRow({
    required this.item,
    required this.onRemove,
  });

  final SurveyMaterialDraft item;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final subtotal = roundUsd(item.quantity * item.unitPrice);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: NexusColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.itemName,
                  style: NexusTextStyles.bodyMedium(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${formatQuantity(item.quantity)} ${item.unit} × ${formatUsd(item.unitPrice)} = ${formatUsd(subtotal)}',
                  style: NexusTextStyles.monoCode(
                    fontSize: 11.5,
                    color: NexusColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onRemove,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            icon: const Icon(
              CupertinoIcons.xmark_circle_fill,
              size: 18,
              color: NexusColors.dangerText,
            ),
          ),
        ],
      ),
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
      children: [
        Expanded(
          child: Text(
            label,
            style: bold
                ? NexusTextStyles.cardTitle()
                : NexusTextStyles.caption(),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: NexusTextStyles.monoCode(
            fontSize: bold ? 16 : 12.5,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
