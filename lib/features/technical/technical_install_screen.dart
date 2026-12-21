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

/// Technical Field Installation Queue (`ReadyForInstallation` -> `InstallationSubmitted`).
class TechnicalInstallScreen extends StatefulWidget {
  const TechnicalInstallScreen({super.key});

  @override
  State<TechnicalInstallScreen> createState() => _TechnicalInstallScreenState();
}

class _TechnicalInstallScreenState extends State<TechnicalInstallScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  List<OrderWorkflowModel> _orders = const [];
  List<EquipmentModel> _equipment = const [];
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
          _query.isNotEmpty ||
          _loading ||
          _error != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _searchController.clear();
          setState(() {
            _orders = const [];
            _equipment = const [];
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
        repo.listTechnicalWorkflowQueue(stage: 'installation'),
        repo.listEquipmentStock().catchError((_) {
          equipmentLoadFailed = true;
          return const <EquipmentModel>[];
        }),
      ]);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _orders = results[0] as List<OrderWorkflowModel>;
        _equipment = results[1] as List<EquipmentModel>;
        _equipmentLoadFailed = equipmentLoadFailed;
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

  void _openOrderDetail(OrderWorkflowModel order) {
    showOrderDetailSheet(
      context,
      order.order,
      fetchLiveDetail: true,
      hidePricing: true,
    );
  }

  void _openInstallSheet(OrderWorkflowModel order) {
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Submit Installation',
      subtitle: '${order.code} · ${order.customerName}',
      child: _InstallationReportSheet(
        order: order,
        equipment: _equipment,
        equipmentLoadFailed: _equipmentLoadFailed,
        onSubmitted: (updated) {
          final ver = updated.latestInstallation?.version ?? 1;
          if (mounted) {
            showNexusToast(
              context,
              'Install v$ver submitted · Sent to Tech-Lead for activation',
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
          title: 'Install',
          subtitle: 'Equipment Setup & Handover',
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
            title: 'Unable to load installations',
            message: _error!,
            onRetry: _loadQueue,
          )
        else if (_orders.isEmpty)
          BentoEmptyCard(
            icon: CupertinoIcons.wrench,
            iconColor: NexusColors.technicalAccent,
            iconBackground: NexusColors.technicalAccent.withValues(alpha: 0.12),
            title: 'No orders queued for field installation.',
            subtitle:
                'Approved installations appear here for equipment setup and handover.',
          )
        else if (filtered.isEmpty)
          BentoEmptyCard(
            icon: CupertinoIcons.search,
            iconColor: NexusColors.technicalAccent,
            iconBackground: NexusColors.technicalAccent.withValues(alpha: 0.12),
            title: 'No matching installations',
            subtitle: 'No pending installations match "${_query.trim()}".',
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
            _InstallOrderCard(
              order: order,
              onSubmit: () => _openInstallSheet(order),
              onViewOrder: () => _openOrderDetail(order),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _InstallOrderCard extends StatelessWidget {
  const _InstallOrderCard({
    required this.order,
    required this.onSubmit,
    required this.onViewOrder,
  });

  final OrderWorkflowModel order;
  final VoidCallback onSubmit;
  final VoidCallback onViewOrder;

  @override
  Widget build(BuildContext context) {
    final latestInstall = order.latestInstallation;
    final needsRework = latestInstall?.decision == 'RejectedForRework';
    final approvedSurvey =
        order.surveyReports.where((r) => r.decision == 'Approved').lastOrNull;
    final approvedEquip = (order.requestedProductId != null
            ? (order.requestedProductName ??
                approvedSurvey?.recommendedProductName ??
                'Equipment #${order.requestedProductId}')
            : (approvedSurvey != null
                ? approvedSurvey.recommendedProductName
                : order.requestedProductName)) ??
        'No equipment required';

    return BentoCard(
      onTap: onSubmit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: order.serviceType),
              needsRework
                  ? StatusPill.forStatus('RejectedForRework')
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
          CopyableCodeBadge(rawCode: order.code, label: 'Order'),
          const SizedBox(height: 8),
          Text(
            order.planName,
            style: NexusTextStyles.caption(
              color: NexusColors.textSecondary,
            ).copyWith(fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                CupertinoIcons.wrench,
                size: 13,
                color: NexusColors.textSecondary,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  approvedEquip,
                  style: NexusTextStyles.caption(
                    color: NexusColors.textSecondary,
                  ).copyWith(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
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
          if (needsRework) ...[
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
                      CupertinoIcons.exclamationmark_triangle_fill,
                      size: 16,
                      color: NexusColors.warningText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (latestInstall?.reviewNote ?? '').isNotEmpty
                          ? 'Rework requested: ${latestInstall!.reviewNote}'
                          : 'Tech-Lead requested installation rework.',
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
            label: 'Submit Installation',
            compact: true,
            color: NexusColors.technicalAccent,
            icon: CupertinoIcons.wrench_fill,
            onPressed: onSubmit,
          ),
          const SizedBox(height: 8),
          NexusSecondaryButton(
            label: 'View Survey & Order',
            compact: true,
            foregroundColor: NexusColors.technicalAccent,
            icon: CupertinoIcons.doc_text,
            onPressed: onViewOrder,
          ),
        ],
      ),
    );
  }
}

class _InstallationReportSheet extends StatefulWidget {
  const _InstallationReportSheet({
    required this.order,
    required this.equipment,
    required this.equipmentLoadFailed,
    required this.onSubmitted,
  });

  final OrderWorkflowModel order;
  final List<EquipmentModel> equipment;
  final bool equipmentLoadFailed;
  final ValueChanged<OrderWorkflowModel> onSubmitted;

  @override
  State<_InstallationReportSheet> createState() =>
      _InstallationReportSheetState();
}

class _InstallationReportSheetState extends State<_InstallationReportSheet> {
  int? _assignedProductId;
  late final List<EquipmentModel> _activeEquipment;
  String? _inactiveEquipmentNotice;
  late final bool _fallbackIsInactive;
  final _serialController = TextEditingController();
  late final TextEditingController _qtyController;
  final _portController = TextEditingController();
  bool _signalPassed = true;
  final _speedController = TextEditingController();
  late final TextEditingController _repController;
  bool _customerAccepted = true;
  final _handoverNoteController = TextEditingController();

  late final List<InstallationMaterialDraft> _approvedMaterials;

  Uint8List? _attachmentBytes;
  String? _attachmentFileName;
  String? _attachmentContentType;
  bool _submitting = false;

  SurveyReportModel? get _approvedSurvey => widget.order.surveyReports
      .where((r) => r.decision == 'Approved')
      .lastOrNull;

  int? get _fallbackProductId {
    final approved = _approvedSurvey;
    return approved != null
        ? approved.recommendedProductId
        : widget.order.requestedProductId;
  }

  String? get _fallbackProductName {
    final approved = _approvedSurvey;
    return approved != null
        ? approved.recommendedProductName
        : widget.order.requestedProductName;
  }

  bool get _isEquipmentLocked => widget.order.requestedProductId != null;

  int get _lockedOrderQty =>
      widget.order.connectionCount < 1 ? 1 : widget.order.connectionCount;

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

  bool get _hasEffectiveProduct =>
      _isEquipmentLocked ||
      _assignedProductId != null ||
      (_fallbackProductId != null && !_fallbackIsInactive);

  @override
  void initState() {
    super.initState();
    _activeEquipment = widget.equipment.where((e) => e.active).toList();
    final prev = widget.order.latestInstallation;
    final isRework = prev?.decision == 'RejectedForRework';

    _approvedMaterials = (_approvedSurvey?.materials ??
            const <SurveyMaterialItemModel>[])
        .where((m) => m.approvedQuantity > 0)
        .map(
          (m) => InstallationMaterialDraft(
            itemName: m.itemName,
            unit: m.unit,
            quantity: m.approvedQuantity,
            note: m.note,
          ),
        )
        .toList();

    if (_isEquipmentLocked) {
      _fallbackIsInactive = false;
      _assignedProductId = widget.order.requestedProductId;
      _qtyController = TextEditingController(text: '$_lockedOrderQty')
        ..addListener(_onQtyChanged);
    } else if (widget.equipmentLoadFailed) {
      _fallbackIsInactive = false;
      final initialQty =
          isRework ? (prev?.equipmentQuantity ?? widget.order.connectionCount) : widget.order.connectionCount;
      _qtyController = TextEditingController(
        text: (_hasEffectiveProduct && initialQty >= 1) ? '$initialQty' : '',
      )..addListener(_onQtyChanged);
    } else {
      final fallbackId = _fallbackProductId;
      _fallbackIsInactive = fallbackId != null &&
          !_activeEquipment.any((e) => e.id == fallbackId);
      final candidateId =
          isRework && prev?.assignedProductId != null ? prev!.assignedProductId : fallbackId;
      if (candidateId != null) {
        if (_activeEquipment.any((e) => e.id == candidateId)) {
          _assignedProductId = candidateId;
        } else {
          final inactiveName = (isRework && prev?.assignedProductName != null)
              ? prev!.assignedProductName!
              : (_fallbackProductName ?? '#$candidateId');
          _inactiveEquipmentNotice = _fallbackIsInactive
              ? 'Assigned equipment "$inactiveName" is no longer active in inventory. Select an active replacement below before submitting.'
              : 'Previously selected equipment "$inactiveName" is no longer active and was cleared.';
        }
      } else if (_fallbackIsInactive) {
        final fallbackLabel = _fallbackProductName ?? '#$fallbackId';
        _inactiveEquipmentNotice =
            'Assigned equipment "$fallbackLabel" is no longer active in inventory. Select an active replacement below before submitting.';
      }

      final initialQty = (isRework && (prev?.equipmentQuantity ?? 0) >= 1)
          ? prev!.equipmentQuantity
          : widget.order.connectionCount;
      _qtyController = TextEditingController(
        text: (_hasEffectiveProduct && initialQty >= 1) ? '$initialQty' : '',
      )..addListener(_onQtyChanged);
    }
    _repController = TextEditingController(
      text: (isRework &&
              prev != null &&
              prev.customerRepresentative.trim().isNotEmpty)
          ? prev.customerRepresentative
          : widget.order.customerName,
    );

    if (isRework && prev != null) {
      if (prev.serialNumber != null) _serialController.text = prev.serialNumber!;
      if (prev.portOrLineCode != null) {
        _portController.text = prev.portOrLineCode!;
      }
      _signalPassed = prev.signalTestPassed;
      if (prev.measuredSpeedKbps != null) {
        _speedController.text = '${prev.measuredSpeedKbps}';
      }
      _customerAccepted = prev.customerAccepted;
      if (prev.handoverNote.isNotEmpty) {
        _handoverNoteController.text = prev.handoverNote;
      }
    }
  }

  void _onQtyChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _qtyController.removeListener(_onQtyChanged);
    _serialController.dispose();
    _qtyController.dispose();
    _portController.dispose();
    _speedController.dispose();
    _repController.dispose();
    _handoverNoteController.dispose();
    super.dispose();
  }

  EquipmentModel? get _effectiveEquipment {
    final effectiveId = _isEquipmentLocked
        ? widget.order.requestedProductId
        : (_assignedProductId ??
            (_fallbackIsInactive ? null : _fallbackProductId));
    if (effectiveId == null) return null;
    for (final e in _activeEquipment) {
      if (e.id == effectiveId) return e;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_signalPassed) {
      showNexusToast(
        context,
        'Signal test must pass before submitting installation.',
        isError: true,
      );
      return;
    }
    if (!_customerAccepted) {
      showNexusToast(
        context,
        'Customer handover acceptance is required.',
        isError: true,
      );
      return;
    }
    final rep = _repController.text.trim();
    if (rep.isEmpty) {
      showNexusToast(
        context,
        'Customer representative name is required.',
        isError: true,
      );
      return;
    }
    final int? submitProductId;
    final int? submitQty;
    if (_isEquipmentLocked) {
      submitProductId = widget.order.requestedProductId;
      submitQty = _lockedOrderQty;
    } else {
      if (_assignedProductId == null && _fallbackIsInactive) {
        showNexusToast(
          context,
          'Previously assigned equipment is inactive. Select an active replacement item.',
          isError: true,
        );
        return;
      }
      final hasEffectiveProduct = _hasEffectiveProduct;
      final rawQty = _qtyController.text.trim();
      final qty = rawQty.isEmpty ? null : int.tryParse(rawQty);
      if (hasEffectiveProduct && (qty == null || qty < 1 || qty > 10000)) {
        showNexusToast(
          context,
          'Enter a valid whole-number equipment quantity.',
          isError: true,
        );
        return;
      }
      submitProductId = _assignedProductId;
      submitQty = hasEffectiveProduct ? qty : null;
    }

    final speedRaw = _speedController.text.trim();
    final speedKbps = speedRaw.isEmpty ? null : int.tryParse(speedRaw);
    if (speedRaw.isNotEmpty &&
        (speedKbps == null || speedKbps < 1 || speedKbps > 100000000)) {
      showNexusToast(
        context,
        'Measured speed must be a positive whole number (at least 1 Kbps).',
        isError: true,
      );
      return;
    }

    if (_attachmentBytes == null || _attachmentBytes!.isEmpty) {
      showNexusToast(
        context,
        'Please attach an installation handover photo before submitting.',
        isError: true,
      );
      return;
    }

    final controller = NexusScope.read(context);
    setState(() => _submitting = true);
    try {
      final updated = await controller.repository.submitInstallationReport(
        widget.order.code,
        assignedProductId: submitProductId,
        serialNumber: _serialController.text.trim().isEmpty
            ? null
            : _serialController.text.trim(),
        equipmentQuantity: submitQty,
        portOrLineCode: _portController.text.trim().isEmpty
            ? null
            : _portController.text.trim(),
        signalTestPassed: _signalPassed,
        measuredSpeedKbps: speedKbps,
        signalNote: '',
        customerRepresentative: rep,
        customerAccepted: _customerAccepted,
        handoverNote: _handoverNoteController.text.trim(),
        materials: List.of(_approvedMaterials),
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

  @override
  Widget build(BuildContext context) {
    final prev = widget.order.latestInstallation;
    final needsRework = prev?.decision == 'RejectedForRework';
    final effectiveEquip = _effectiveEquipment;
    final parsedQty = _isEquipmentLocked
        ? _lockedOrderQty
        : (int.tryParse(_qtyController.text.trim()) ?? 0);
    final lowStockWarning =
        effectiveEquip != null &&
        parsedQty > 0 &&
        effectiveEquip.quantityInStock < parsedQty;
    final fallbackName = _fallbackProductName;
    final nullDropdownLabel = _fallbackIsInactive
        ? 'Select active replacement'
        : (_fallbackProductId != null && fallbackName != null
            ? 'Keep assigned: $fallbackName'
            : 'No equipment required');
    final needsActiveSelectionBorder =
        _fallbackIsInactive && _assignedProductId == null;

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WorkflowStepBanner(
            status: widget.order.status,
            accentColor: NexusColors.technicalAccent,
          ),
          const SizedBox(height: 10),
          NexusSecondaryButton(
            label: 'View Survey & Order',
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
          if (needsRework) ...[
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
                      CupertinoIcons.exclamationmark_triangle_fill,
                      size: 16,
                      color: NexusColors.warningText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (prev?.reviewNote ?? '').trim().isNotEmpty
                          ? 'Tech-Lead rework note: ${prev!.reviewNote!.trim()}'
                          : 'Tech-Lead requested installation rework.',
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
            child: Text('HARDWARE & PORT', style: NexusTextStyles.eyebrow()),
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
                                'Locked to order router',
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
                              'Unable to load active equipment catalog. Pull to refresh before changing assigned hardware.',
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
                  Text('Assigned Equipment', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<int?>(
                    initialValue: _assignedProductId,
                    isExpanded: true,
                    decoration: needsActiveSelectionBorder
                        ? const InputDecoration(
                            enabledBorder: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.all(Radius.circular(14)),
                              borderSide: BorderSide(
                                color: NexusColors.warningText,
                                width: 1.4,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.all(Radius.circular(14)),
                              borderSide: BorderSide(
                                color: NexusColors.warningText,
                                width: 1.6,
                              ),
                            ),
                          )
                        : null,
                    icon: const Icon(
                      CupertinoIcons.chevron_up_chevron_down,
                      size: 15,
                      color: NexusColors.textSecondary,
                    ),
                    dropdownColor: NexusColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    items: [
                      DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          nullDropdownLabel,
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
                        : (id) {
                            setState(() {
                              _assignedProductId = id;
                              if (!_hasEffectiveProduct) {
                                _qtyController.clear();
                              } else if (_qtyController.text.trim().isEmpty) {
                                final fallbackQty =
                                    widget.order.connectionCount >= 1
                                        ? widget.order.connectionCount
                                        : 1;
                                _qtyController.text = '$fallbackQty';
                              }
                            });
                          },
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
                            'Insufficient stock (${effectiveEquip.quantityInStock} available vs $parsedQty needed).',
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
                Text('Serial Number', style: NexusTextStyles.caption()),
                const SizedBox(height: 6),
                TextField(
                  controller: _serialController,
                  enabled: !_submitting,
                  maxLength: 80,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.next,
                  autocorrect: false,
                  style: NexusTextStyles.monoCode(fontSize: 14),
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText: 'e.g., ONT-X2-2026-014',
                  ),
                ),
                const SizedBox(height: 12),
                if (_isEquipmentLocked) ...[
                  Text('Equipment Qty', style: NexusTextStyles.caption()),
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
                        const Icon(
                          CupertinoIcons.lock_fill,
                          size: 14,
                          color: NexusColors.technicalAccent,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$_lockedOrderQty unit(s) · matches order lines',
                            style: NexusTextStyles.bodyMedium().copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('Port / Line Code', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _portController,
                    enabled: !_submitting,
                    maxLength: 80,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    style: NexusTextStyles.monoCode(fontSize: 14),
                    decoration: const InputDecoration(
                      counterText: '',
                      hintText: 'OLT-01-P04',
                    ),
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Equipment Qty',
                              style: NexusTextStyles.caption(),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _qtyController,
                              enabled: !_submitting && _hasEffectiveProduct,
                              textInputAction: TextInputAction.next,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              style: NexusTextStyles.monoCode(fontSize: 14),
                              decoration: InputDecoration(
                                hintText: _hasEffectiveProduct ? '1' : 'N/A',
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
                              'Port / Line Code',
                              style: NexusTextStyles.caption(),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _portController,
                              enabled: !_submitting,
                              maxLength: 80,
                              textCapitalization: TextCapitalization.characters,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              style: NexusTextStyles.monoCode(fontSize: 14),
                              decoration: const InputDecoration(
                                counterText: '',
                                hintText: 'OLT-01-P04',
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
            child: Text('SIGNAL TEST', style: NexusTextStyles.eyebrow()),
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WorkflowSwitchRow(
                  label: 'Signal Test Passed',
                  value: _signalPassed,
                  enabled: !_submitting,
                  onChanged: (v) => setState(() => _signalPassed = v),
                ),
                if (!_signalPassed) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Signal test must pass before submitting installation.',
                    style: NexusTextStyles.caption(
                      color: NexusColors.warningText,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  'Measured Speed (Kbps)',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _speedController,
                  enabled: !_submitting,
                  textInputAction: TextInputAction.next,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: NexusTextStyles.monoCode(fontSize: 14),
                  decoration: const InputDecoration(
                    hintText: 'e.g., 2048',
                    suffixText: 'Kbps',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text('HANDOVER', style: NexusTextStyles.eyebrow()),
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Customer Representative',
                        style: NexusTextStyles.caption(),
                      ),
                    ),
                    Text(
                      'Required',
                      style: NexusTextStyles.caption(
                        color: NexusColors.readableAccent(
                          NexusColors.technicalAccent,
                        ),
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _repController,
                  enabled: !_submitting,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText: 'Recipient signing handover',
                  ),
                ),
                const SizedBox(height: 10),
                WorkflowSwitchRow(
                  label: 'Customer Accepted Handover',
                  value: _customerAccepted,
                  enabled: !_submitting,
                  onChanged: (v) => setState(() => _customerAccepted = v),
                ),
                if (!_customerAccepted) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Customer acceptance is required before submitting.',
                    style: NexusTextStyles.caption(
                      color: NexusColors.warningText,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
                const SizedBox(height: 10),
                Text('Handover Note', style: NexusTextStyles.caption()),
                const SizedBox(height: 6),
                TextField(
                  controller: _handoverNoteController,
                  enabled: !_submitting,
                  maxLength: 1000,
                  textInputAction: TextInputAction.done,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    counterText: '',
                    hintText: 'Router location, credentials handed over...',
                  ),
                ),
              ],
            ),
          ),
          if (_approvedMaterials.isNotEmpty) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6),
              child: Text(
                'APPROVED SURVEY MATERIALS',
                style: NexusTextStyles.eyebrow(),
              ),
            ),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Automatically included from approved survey',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _approvedMaterials.length; i++) ...[
                    _ApprovedMaterialSummaryRow(item: _approvedMaterials[i]),
                    if (i != _approvedMaterials.length - 1)
                      const SizedBox(height: 6),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 6),
            child: Text('EVIDENCE', style: NexusTextStyles.eyebrow()),
          ),
          EvidencePhotoPickerCard(
            title: 'Handover Photo',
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
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label:
                needsRework ? 'Resubmit Installation' : 'Submit Installation',
            isLoading: _submitting,
            color: NexusColors.technicalAccent,
            icon: CupertinoIcons.checkmark_alt_circle_fill,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _ApprovedMaterialSummaryRow extends StatelessWidget {
  const _ApprovedMaterialSummaryRow({required this.item});

  final InstallationMaterialDraft item;

  @override
  Widget build(BuildContext context) {
    final sanitizedNote = stripPricingFromNote(item.note ?? '');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: NexusColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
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
                if (sanitizedNote.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    sanitizedNote,
                    style: NexusTextStyles.caption(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(
            label: '${formatQuantity(item.quantity)} ${item.unit}',
            textColor: NexusColors.textPrimary,
            backgroundColor: NexusColors.surface,
          ),
        ],
      ),
    );
  }
}
