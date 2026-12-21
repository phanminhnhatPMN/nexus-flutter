import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';
import 'package:app_nexus_service/features/shared/workflow_evidence_widgets.dart';

/// Tech-Lead Installation Acceptance & Activation Queue (`InstallationSubmitted` -> `Connected`).
class TechLeadActivateScreen extends StatefulWidget {
  const TechLeadActivateScreen({super.key});

  @override
  State<TechLeadActivateScreen> createState() => _TechLeadActivateScreenState();
}

class _TechLeadActivateScreenState extends State<TechLeadActivateScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  List<OrderWorkflowModel> _orders = const [];
  Map<String, String> _cityNames = const {};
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

    if (!controller.isAuthenticated || controller.role != NexusRole.techLead) {
      _lastUsername = username;
      _lastDataVersion = version;
      _loadSeq++;
      if (_orders.isNotEmpty ||
          _cityNames.isNotEmpty ||
          _query.isNotEmpty ||
          _loading ||
          _error != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _searchController.clear();
          setState(() {
            _orders = const [];
            _cityNames = const {};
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
              _cityNames = const {};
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

  String _resolveCityName(String cityCode) {
    final liveName = _cityNames[cityCode];
    if (liveName != null && liveName.isNotEmpty) return '$liveName ($cityCode)';
    return 'City $cityCode';
  }

  Future<void> _loadQueue() async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.techLead) {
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
        repo.listTechLeadWorkflowQueue(stage: 'activations'),
        if (_cityNames.isEmpty)
          repo.listCities().catchError((_) => const <CityModel>[])
        else
          Future.value(const <CityModel>[]),
      ]);
      if (!mounted || seq != _loadSeq) return;
      final list = results[0] as List<OrderWorkflowModel>;
      final cities = results[1] as List<CityModel>;
      setState(() {
        _orders = list;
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

  void _openHistory(OrderWorkflowModel order) {
    showOrderDetailSheet(
      context,
      order.order,
      fetchLiveDetail: true,
      hidePricing: true,
    );
  }

  void _openReviewSheet(
    OrderWorkflowModel order, {
    required String initialDecision,
  }) {
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Review Installation',
      subtitle: '${order.code} · ${order.customerName}',
      child: _InstallationReviewSheet(
        order: order,
        cityName: _resolveCityName(order.cityCode),
        initialDecision: initialDecision,
        onReviewed: (decision, updated) {
          if (!mounted) return;
          if (decision == 'Approved') {
            final accountId = updated.accountId ?? '';
            showNexusToast(
              context,
              'Activated ${order.code} · Account ${accountId.isNotEmpty ? formatAccountId(accountId) : 'issued'}',
              rootOverlay: rootOverlay,
            );
          } else {
            showNexusToast(
              context,
              'Returned ${order.code} to Technical for rework',
              isError: true,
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
      accentColor: NexusColors.techLeadAccent,
      children: [
        const NexusPageHeader(
          title: 'Activate',
          subtitle: 'Inspect Handover & Issue Account ID',
          role: NexusRole.techLead,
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
            title: 'Unable to load activations',
            message: _error!,
            onRetry: _loadQueue,
          )
        else if (_orders.isEmpty)
          BentoEmptyCard(
            icon: CupertinoIcons.bolt_circle,
            iconColor: NexusColors.techLeadAccent,
            iconBackground: NexusColors.techLeadAccent.withValues(alpha: 0.12),
            title: 'No installations awaiting Tech-Lead activation.',
            subtitle:
                'Completed field handovers appear here for final verification.',
          )
        else if (filtered.isEmpty)
          BentoEmptyCard(
            icon: CupertinoIcons.search,
            iconColor: NexusColors.techLeadAccent,
            iconBackground: NexusColors.techLeadAccent.withValues(alpha: 0.12),
            title: 'No matching activations',
            subtitle: 'No pending activations match "${_query.trim()}".',
            action: NexusSecondaryButton(
              label: 'Clear Search',
              compact: true,
              foregroundColor: NexusColors.techLeadAccent,
              onPressed: () {
                _searchController.clear();
                setState(() => _query = '');
              },
            ),
          )
        else
          for (final order in filtered) ...[
            _ActivateOrderCard(
              order: order,
              cityName: _resolveCityName(order.cityCode),
              onApprove: () =>
                  _openReviewSheet(order, initialDecision: 'Approved'),
              onRework: () => _openReviewSheet(
                order,
                initialDecision: 'RejectedForRework',
              ),
              onViewHistory: () => _openHistory(order),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _ActivateOrderCard extends StatelessWidget {
  const _ActivateOrderCard({
    required this.order,
    required this.cityName,
    required this.onApprove,
    required this.onRework,
    required this.onViewHistory,
  });

  final OrderWorkflowModel order;
  final String cityName;
  final VoidCallback onApprove;
  final VoidCallback onRework;
  final VoidCallback onViewHistory;

  @override
  Widget build(BuildContext context) {
    final install = order.latestInstallation;
    final serial = (install?.serialNumber ?? '').trim();
    final equipSummary = install == null
        ? null
        : (install.assignedProductName != null
            ? '${install.assignedProductName} (×${install.equipmentQuantity})${serial.isNotEmpty ? ' · S/N $serial' : ''}'
            : (serial.isNotEmpty ? 'S/N $serial' : null));

    return BentoCard(
      onTap: onApprove,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: order.serviceType),
              StatusPill(
                label: install != null
                    ? 'Install Review · v${install.version}'
                    : friendlyOrderStatusLabel(order.status),
                textColor: NexusColors.techLeadAccent,
                backgroundColor:
                    NexusColors.techLeadAccent.withValues(alpha: 0.12),
                showDot: true,
              ),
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
            children: [
              CopyableCodeBadge(rawCode: order.code, label: 'Order'),
              if (install != null)
                StatusPill(
                  label: install.customerAccepted
                      ? 'Customer Accepted'
                      : 'Pending Acceptance',
                  textColor: install.customerAccepted
                      ? NexusColors.successText
                      : NexusColors.warningText,
                  backgroundColor: install.customerAccepted
                      ? NexusColors.successBg
                      : NexusColors.warningBg,
                  showDot: true,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${order.planName} · $cityName',
            style: NexusTextStyles.caption(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (install != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: NexusColors.surfaceMuted,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'HANDOVER SNAPSHOT',
                    style: NexusTextStyles.eyebrow(),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        install.signalTestPassed
                            ? CupertinoIcons.checkmark_seal_fill
                            : CupertinoIcons.exclamationmark_triangle_fill,
                        size: 14,
                        color: install.signalTestPassed
                            ? NexusColors.successText
                            : NexusColors.dangerText,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Signal ${install.signalTestPassed ? 'Pass' : 'Fail'}${install.measuredSpeedKbps != null ? ' · ${install.measuredSpeedKbps} Kbps' : ''}${install.attachmentDocumentId != null ? ' · Photo attached' : ''}',
                          style: NexusTextStyles.caption(
                            color: install.signalTestPassed
                                ? NexusColors.textPrimary
                                : NexusColors.dangerText,
                          ).copyWith(fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (equipSummary != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          CupertinoIcons.wrench,
                          size: 13,
                          color: NexusColors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            equipSummary,
                            style: NexusTextStyles.caption(
                              color: NexusColors.textPrimary,
                            ).copyWith(fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: NexusPrimaryButton(
                  label: 'Activate',
                  compact: true,
                  color: NexusColors.techLeadAccent,
                  icon: CupertinoIcons.bolt_fill,
                  onPressed: onApprove,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: NexusSecondaryButton(
                  label: 'Rework',
                  compact: true,
                  foregroundColor: NexusColors.dangerText,
                  icon: CupertinoIcons.arrow_uturn_left,
                  onPressed: onRework,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          NexusSecondaryButton(
            label: 'View History',
            compact: true,
            foregroundColor: NexusColors.techLeadAccent,
            icon: CupertinoIcons.clock,
            onPressed: onViewHistory,
          ),
        ],
      ),
    );
  }
}

class _InstallationReviewSheet extends StatefulWidget {
  const _InstallationReviewSheet({
    required this.order,
    required this.cityName,
    required this.initialDecision,
    required this.onReviewed,
  });

  final OrderWorkflowModel order;
  final String cityName;
  final String initialDecision; // Approved | RejectedForRework
  final void Function(String decision, OrderWorkflowModel updated) onReviewed;

  @override
  State<_InstallationReviewSheet> createState() =>
      _InstallationReviewSheetState();
}

class _InstallationReviewSheetState extends State<_InstallationReviewSheet> {
  late String _decision;
  final _noteController = TextEditingController();
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _decision = widget.initialDecision == 'RejectedForRework'
        ? 'RejectedForRework'
        : 'Approved';
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final note = _noteController.text.trim();
    if (_decision == 'RejectedForRework' && note.isEmpty) {
      showNexusToast(
        context,
        'Enter rework instructions before returning this installation.',
        isError: true,
      );
      return;
    }

    final controller = NexusScope.read(context);
    setState(() => _submitting = true);
    try {
      final updated = await controller.repository.reviewInstallationReport(
        widget.order.code,
        decision: _decision,
        reviewNote: note.isEmpty ? null : note,
      );
      controller.notifyDataChanged();
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onReviewed(_decision, updated);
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
    final install = widget.order.latestInstallation;
    final hasEquipment = install?.assignedProductName != null;
    final serial = (install?.serialNumber ?? '').trim();
    final portCode = (install?.portOrLineCode ?? '').trim();
    final customerLabel = widget.order.customerPhone.trim().isNotEmpty
        ? '${widget.order.customerName} (${widget.order.customerPhone.trim()})'
        : widget.order.customerName;
    final handoverPassed =
        install != null && install.signalTestPassed && install.customerAccepted;

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WorkflowStepBanner(
            status: widget.order.status,
            accentColor: NexusColors.techLeadAccent,
          ),
          const SizedBox(height: 12),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'SUBSCRIBER & ORDER CONTEXT',
                        style: NexusTextStyles.eyebrow(),
                      ),
                    ),
                    if (install != null) ...[
                      const SizedBox(width: 8),
                      StatusPill(
                        label: install.customerAccepted
                            ? 'Customer Accepted'
                            : 'Pending Acceptance',
                        textColor: install.customerAccepted
                            ? NexusColors.successText
                            : NexusColors.warningText,
                        backgroundColor: install.customerAccepted
                            ? NexusColors.successBg
                            : NexusColors.warningBg,
                        showDot: true,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                _DetailLine('Customer', customerLabel),
                const SizedBox(height: 6),
                _DetailLine(
                  'Plan',
                  '${widget.order.planName} × ${formatLineCount(widget.order.connectionCount)}',
                ),
                const SizedBox(height: 6),
                _DetailLine(
                  'Address',
                  '${widget.order.address} · ${widget.cityName}',
                ),
                if (install != null) ...[
                  const SizedBox(height: 6),
                  _DetailLine(
                    'Installed By',
                    install.installedBy.trim().isNotEmpty
                        ? install.installedBy.trim()
                        : 'Technical',
                  ),
                  const SizedBox(height: 6),
                  _DetailLine(
                    'Installed At',
                    formatLocalTimestamp(install.installedAt),
                  ),
                  const SizedBox(height: 6),
                  _DetailLine(
                    'Representative',
                    install.customerRepresentative.trim().isNotEmpty
                        ? install.customerRepresentative.trim()
                        : '—',
                  ),
                ],
                const SizedBox(height: 10),
                NexusSecondaryButton(
                  label: 'View History',
                  compact: true,
                  foregroundColor: NexusColors.techLeadAccent,
                  icon: CupertinoIcons.clock,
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
          if (install != null) ...[
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Equipment & Handover',
                          style: NexusTextStyles.cardTitle(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusPill(
                        label: handoverPassed ? 'Handover Passed' : 'Check Failed',
                        textColor: handoverPassed
                            ? NexusColors.successText
                            : NexusColors.dangerText,
                        backgroundColor: handoverPassed
                            ? NexusColors.successBg
                            : NexusColors.dangerBg,
                        showDot: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _DetailLine(
                    'Stock Deduction',
                    hasEquipment
                        ? '${install.assignedProductName} (−${install.equipmentQuantity})'
                        : 'No hardware deduction',
                  ),
                  const SizedBox(height: 6),
                  _DetailLine(
                    'S/N',
                    serial.isNotEmpty ? serial : '—',
                    isMono: serial.isNotEmpty,
                  ),
                  const SizedBox(height: 6),
                  _DetailLine(
                    'Port / Line',
                    portCode.isNotEmpty ? portCode : '—',
                    isMono: portCode.isNotEmpty,
                  ),
                  const SizedBox(height: 6),
                  _DetailLine(
                    'Signal Test',
                    '${install.signalTestPassed ? 'Pass' : 'Fail'}${install.measuredSpeedKbps != null ? ' · ${install.measuredSpeedKbps} Kbps' : ''}',
                  ),
                  if (install.signalNote.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _DetailLine('Signal Note', install.signalNote.trim()),
                  ],
                  if (install.handoverNote.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _DetailLine('Handover Note', install.handoverNote.trim()),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Delivered Materials',
                    style: NexusTextStyles.cardTitle(),
                  ),
                  const SizedBox(height: 8),
                  if (install.materials.isNotEmpty) ...[
                    for (var i = 0; i < install.materials.length; i++) ...[
                      _DeliveredMaterialRow(item: install.materials[i]),
                      if (i != install.materials.length - 1)
                        const SizedBox(height: 6),
                    ],
                  ] else
                    Text(
                      'No extra materials delivered.',
                      style: NexusTextStyles.caption(),
                    ),
                  const Divider(height: 20),
                  Text('Handover Evidence', style: NexusTextStyles.cardTitle()),
                  const SizedBox(height: 8),
                  if (install.attachmentDocumentId != null)
                    AuthenticatedEvidenceImage(
                      documentId: install.attachmentDocumentId!,
                      fileName: install.attachmentFileName,
                      height: 150,
                      label: 'Handover Photo',
                    )
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: NexusColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            CupertinoIcons.photo,
                            size: 16,
                            color: NexusColors.textTertiary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'No handover photo or attachment uploaded.',
                              style: NexusTextStyles.caption(),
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
          NexusSegmentedPill<String>(
            values: const ['Approved', 'RejectedForRework'],
            selected: _decision,
            accentColor: _decision == 'Approved'
                ? NexusColors.techLeadAccent
                : NexusColors.dangerText,
            labelBuilder: (v) =>
                v == 'Approved' ? 'Approve & Activate' : 'Return for Rework',
            onChanged: (v) {
              if (_submitting || v == _decision) return;
              setState(() => _decision = v);
            },
          ),
          const SizedBox(height: 12),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _decision == 'Approved'
                      ? 'Activation Note (Optional)'
                      : 'Rework Instructions (Required)',
                  style: NexusTextStyles.caption(
                    color: _decision == 'Approved'
                        ? NexusColors.textSecondary
                        : NexusColors.dangerText,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _noteController,
                  enabled: !_submitting,
                  maxLength: 1000,
                  textInputAction: TextInputAction.done,
                  maxLines: _decision == 'Approved' ? 2 : 3,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: _decision == 'Approved'
                        ? 'Activation remarks or handover confirmation...'
                        : 'Explain what needs rework (signal level, cabling, serial mismatch)...',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: _decision == 'Approved'
                ? 'Confirm & Issue Account ID'
                : 'Send Back for Rework',
            isLoading: _submitting,
            color: _decision == 'Approved'
                ? NexusColors.techLeadAccent
                : NexusColors.dangerText,
            icon: _decision == 'Approved'
                ? CupertinoIcons.bolt_fill
                : CupertinoIcons.arrow_uturn_left_circle_fill,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _DeliveredMaterialRow extends StatelessWidget {
  const _DeliveredMaterialRow({required this.item});

  final InstallationMaterialItemModel item;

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

class _DetailLine extends StatelessWidget {
  const _DetailLine(
    this.label,
    this.value, {
    this.isMono = false,
  });

  final String label;
  final String value;
  final bool isMono;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(label, style: NexusTextStyles.caption()),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: isMono
                ? NexusTextStyles.monoCode(fontSize: 12.5)
                : NexusTextStyles.bodyMedium(),
          ),
        ),
      ],
    );
  }
}
