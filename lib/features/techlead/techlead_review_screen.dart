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

/// Tech-Lead Survey Review Queue (`SurveySubmitted` -> `PendingFinalBilling`, re-survey, or closed).
class TechLeadReviewScreen extends StatefulWidget {
  const TechLeadReviewScreen({super.key});

  @override
  State<TechLeadReviewScreen> createState() => _TechLeadReviewScreenState();
}

class _TechLeadReviewScreenState extends State<TechLeadReviewScreen> {
  List<OrderWorkflowModel> _orders = const [];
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

    if (!controller.isAuthenticated || controller.role != NexusRole.techLead) {
      _lastUsername = username;
      _lastDataVersion = version;
      _loadSeq++;
      if (_orders.isNotEmpty || _loading || _error != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _orders = const [];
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
      final list = await repo.listTechLeadWorkflowQueue(stage: 'surveys');
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _orders = list;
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

  void _openReviewSheet(OrderWorkflowModel order) {
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Review & Price',
      subtitle: '${order.code} · ${order.customerName}',
      child: _SurveyReviewSheet(
        order: order,
        onReviewed: (decision, updated) {
          final msg = switch (decision) {
            'Approved' => updated.additionalChargeTotal > 0
                ? 'Approved · Moved to Final Payment'
                : 'Approved (\$0 extra) · Ready for Installation',
            'RejectedForResurvey' => 'Sent ${updated.code} back for re-survey',
            _ => 'Marked ${updated.code} as not feasible',
          };
          if (mounted) {
            showNexusToast(
              context,
              msg,
              isError: decision != 'Approved',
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
      accentColor: NexusColors.techLeadAccent,
      children: [
        const NexusPageHeader(
          title: 'Review',
          subtitle: 'Survey Pricing & Feasibility',
          role: NexusRole.techLead,
        ),
        if (_loading)
          const BentoLoadingCard()
        else if (_error != null)
          BentoErrorCard(
            title: 'Unable to load reviews',
            message: _error!,
            onRetry: _loadQueue,
          )
        else if (_orders.isEmpty)
          BentoEmptyCard(
            icon: CupertinoIcons.checkmark_shield,
            iconColor: NexusColors.techLeadAccent,
            iconBackground: NexusColors.techLeadAccent.withValues(alpha: 0.12),
            title: 'No submitted surveys waiting for Tech-Lead review.',
            subtitle:
                'Field surveys appear here once submitted for pricing and approval.',
          )
        else
          for (final order in _orders) ...[
            _ReviewQueueCard(
              order: order,
              onTap: () => _openReviewSheet(order),
            ),
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

class _ReviewQueueCard extends StatelessWidget {
  const _ReviewQueueCard({
    required this.order,
    required this.onTap,
  });

  final OrderWorkflowModel order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final survey = order.latestSurvey;
    final proposedMatTotal = survey?.materials.fold<double>(
          0,
          (sum, m) => sum + roundUsd(m.quantity * m.unitPrice),
        ) ??
        0.0;
    final proposedSubtotal = roundUsd(
      (survey?.proposedEquipmentFee ?? 0) +
          (survey?.proposedInstallationFee ?? 0) +
          proposedMatTotal,
    );
    final proposedTax = computeNexusServiceTax(proposedSubtotal);
    final proposedTotal = roundUsd(proposedSubtotal + proposedTax);
    final matCount = survey?.materials.length ?? 0;

    return BentoCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: order.serviceType),
              StatusPill.forOrderStatus(order.status),
              if (survey != null)
                StatusPill(
                  label: 'Survey v${survey.version}',
                  textColor: NexusColors.techLeadAccent,
                  backgroundColor:
                      NexusColors.techLeadAccent.withValues(alpha: 0.12),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.customerName,
                      style: NexusTextStyles.sectionTitle(),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        CopyableCodeBadge(rawCode: order.code, label: 'Order'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Est. Total', style: NexusTextStyles.caption()),
                  const SizedBox(height: 2),
                  Text(
                    formatUsd(proposedTotal),
                    style: NexusTextStyles.metricHero(
                      fontSize: 18,
                      color: NexusColors.techLeadAccent,
                    ),
                  ),
                  Text(
                    'incl. 12.24% tax',
                    style: NexusTextStyles.caption(
                      color: NexusColors.textTertiary,
                    ).copyWith(fontSize: 10.5),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${order.planName} · ${matCount == 1 ? '1 material' : '$matCount materials'}',
            style: NexusTextStyles.caption(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          NexusPrimaryButton(
            label: 'Review & Price',
            compact: true,
            color: NexusColors.techLeadAccent,
            icon: CupertinoIcons.doc_checkmark_fill,
            onPressed: onTap,
          ),
        ],
      ),
    );
  }
}

class _SurveyReviewSheet extends StatefulWidget {
  const _SurveyReviewSheet({
    required this.order,
    required this.onReviewed,
  });

  final OrderWorkflowModel order;
  final void Function(String decision, OrderWorkflowModel updated) onReviewed;

  @override
  State<_SurveyReviewSheet> createState() => _SurveyReviewSheetState();
}

class _SurveyReviewSheetState extends State<_SurveyReviewSheet> {
  late String _decision; // Approved | RejectedForResurvey | NotFeasible
  late final bool _canApprove;
  late final TextEditingController _equipFeeController;
  late final TextEditingController _installFeeController;
  final _reviewNoteController = TextEditingController();
  final List<_MaterialEditControllers> _materialControllers = [];
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final survey = widget.order.latestSurvey;
    final needsLandline = widget.order.serviceType == ServiceType.dialUp &&
        !widget.order.hasNexusLandline;
    _canApprove = survey != null &&
        survey.distanceOk &&
        survey.serverAvailable &&
        (!needsLandline || survey.landlineFeasible == true);
    _decision = _canApprove ? 'Approved' : 'NotFeasible';

    _equipFeeController = TextEditingController(
      text: (survey?.proposedEquipmentFee ?? 0).toStringAsFixed(2),
    )..addListener(_refreshTotals);
    _installFeeController = TextEditingController(
      text: (survey?.proposedInstallationFee ?? 0).toStringAsFixed(2),
    )..addListener(_refreshTotals);

    if (survey != null) {
      for (final m in survey.materials) {
        final qtyCtrl = TextEditingController(
          text: _formatQty(m.quantity),
        )..addListener(_refreshTotals);
        final priceCtrl = TextEditingController(
          text: m.unitPrice.toStringAsFixed(2),
        )..addListener(_refreshTotals);
        _materialControllers.add(
          _MaterialEditControllers(
            item: m,
            qtyController: qtyCtrl,
            priceController: priceCtrl,
          ),
        );
      }
    }
  }

  String _formatQty(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  void _refreshTotals() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _equipFeeController.removeListener(_refreshTotals);
    _installFeeController.removeListener(_refreshTotals);
    _equipFeeController.dispose();
    _installFeeController.dispose();
    _reviewNoteController.dispose();
    for (final c in _materialControllers) {
      c.qtyController.removeListener(_refreshTotals);
      c.priceController.removeListener(_refreshTotals);
      c.dispose();
    }
    super.dispose();
  }

  double _parseNonNeg(TextEditingController ctrl) {
    final val = double.tryParse(ctrl.text.trim());
    if (val == null || !val.isFinite || val < 0) return 0;
    return val;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_decision == 'Approved' && !_canApprove) {
      showNexusToast(
        context,
        'Approval requires passing distance, server, and landline checks.',
        isError: true,
      );
      return;
    }

    final note = _reviewNoteController.text.trim();
    if (_decision != 'Approved' && note.isEmpty) {
      showNexusToast(
        context,
        _decision == 'RejectedForResurvey'
            ? 'Enter instructions explaining why a re-survey is required.'
            : 'Enter the reason this order is not feasible.',
        isError: true,
      );
      return;
    }

    var approvedEquip = 0.0;
    var approvedInstall = 0.0;
    final overrides = <ReviewSurveyMaterialOverride>[];

    if (_decision == 'Approved') {
      final rawEq = _equipFeeController.text.trim();
      final eq = rawEq.isEmpty ? 0.0 : double.tryParse(rawEq);
      if (eq == null ||
          !hasAtMostTwoDecimals(eq) ||
          eq < 0 ||
          eq > 9999999999.99) {
        showNexusToast(
          context,
          'Enter a valid equipment fee (up to 2 decimals).',
          isError: true,
        );
        return;
      }
      final rawInst = _installFeeController.text.trim();
      final inst = rawInst.isEmpty ? 0.0 : double.tryParse(rawInst);
      if (inst == null ||
          !hasAtMostTwoDecimals(inst) ||
          inst < 0 ||
          inst > 9999999999.99) {
        showNexusToast(
          context,
          'Enter a valid installation fee (up to 2 decimals).',
          isError: true,
        );
        return;
      }
      approvedEquip = roundUsd(eq);
      approvedInstall = roundUsd(inst);

      for (final entry in _materialControllers) {
        final q = double.tryParse(entry.qtyController.text.trim());
        final p = double.tryParse(entry.priceController.text.trim());
        if (q == null ||
            !hasAtMostTwoDecimals(q) ||
            q < 0 ||
            q > 99999999.99 ||
            p == null ||
            !hasAtMostTwoDecimals(p) ||
            p < 0 ||
            p > 9999999999.99) {
          showNexusToast(
            context,
            'Enter valid quantity and price (up to 2 decimals) for ${entry.item.itemName}.',
            isError: true,
          );
          return;
        }
        overrides.add(
          ReviewSurveyMaterialOverride(
            id: entry.item.id,
            approvedQuantity: roundUsd(q),
            approvedUnitPrice: roundUsd(p),
          ),
        );
      }
    }

    final controller = NexusScope.read(context);
    setState(() => _submitting = true);
    try {
      final updated = await controller.repository.reviewSurveyReport(
        widget.order.code,
        decision: _decision,
        approvedEquipmentFee: approvedEquip,
        approvedInstallationFee: approvedInstall,
        reviewNote: note.isEmpty ? null : note,
        materials: overrides,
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
    final survey = widget.order.latestSurvey;
    final equipFee = roundUsd(_parseNonNeg(_equipFeeController));
    final installFee = roundUsd(_parseNonNeg(_installFeeController));
    final materialTotal = roundUsd(
      _materialControllers.fold<double>(0.0, (sum, entry) {
        final q = _parseNonNeg(entry.qtyController);
        final p = _parseNonNeg(entry.priceController);
        return sum + roundUsd(q * p);
      }),
    );
    final subtotal = roundUsd(equipFee + installFee + materialTotal);
    final tax = computeNexusServiceTax(subtotal);
    final totalCharge = roundUsd(subtotal + tax);

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          WorkflowStepBanner(
            status: widget.order.status,
            accentColor: NexusColors.techLeadAccent,
          ),
          if (survey != null && survey.attachmentDocumentId != null) ...[
            const SizedBox(height: 12),
            AuthenticatedEvidenceImage(
              documentId: survey.attachmentDocumentId!,
              fileName: survey.attachmentFileName,
              label: 'Survey Photo',
            ),
          ],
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
                        survey != null ? 'Survey v${survey.version}' : 'Survey',
                        style: NexusTextStyles.cardTitle(),
                      ),
                    ),
                    if (survey?.distanceMeters != null)
                      Text(
                        '${survey!.distanceMeters!.toStringAsFixed(0)}m',
                        style: NexusTextStyles.monoCode(
                          fontSize: 13,
                          color: NexusColors.techLeadAccent,
                        ),
                      ),
                  ],
                ),
                if (survey != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'By ${survey.surveyedBy} · ${formatLocalTimestamp(survey.surveyedAt)}',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Recommended: ${survey.recommendedProductName ?? 'No equipment required'}',
                    style: NexusTextStyles.bodyMedium(),
                  ),
                  const Divider(height: 18),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _CheckBadge('Distance', survey.distanceOk),
                      _CheckBadge('Server', survey.serverAvailable),
                      if (survey.landlineFeasible != null)
                        _CheckBadge('Landline', survey.landlineFeasible!),
                    ],
                  ),
                  if (survey.siteNotes.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(survey.siteNotes, style: NexusTextStyles.body()),
                  ],
                ],
              ],
            ),
          ),
          if (!_canApprove) ...[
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
                      'Approval requires passing distance, server, and landline checks. Choose Re-Survey or Not Feasible.',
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
          _ReviewDecisionSegmentedPill(
            selected: _decision,
            canApprove: _canApprove,
            onChanged: (v) {
              if (_submitting) return;
              if (v == 'Approved' && !_canApprove) {
                showNexusToast(
                  context,
                  'Approval requires passing distance, server, and landline checks.',
                  isError: true,
                );
                return;
              }
              setState(() => _decision = v);
            },
          ),
          const SizedBox(height: 12),
          if (_decision == 'Approved') ...[
            BentoCard(
              padding: const EdgeInsets.all(14),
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
                              'Equipment Fee (\$)',
                              style: NexusTextStyles.caption(),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _equipFeeController,
                              enabled: !_submitting,
                              textInputAction: TextInputAction.next,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'^\d*\.?\d{0,2}'),
                                ),
                              ],
                              style: NexusTextStyles.monoCode(fontSize: 14),
                              decoration:
                                  const InputDecoration(prefixText: '\$ '),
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
                              textInputAction:
                                  _materialControllers.isEmpty
                                      ? TextInputAction.next
                                      : TextInputAction.next,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                decimal: true,
                              ),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'^\d*\.?\d{0,2}'),
                                ),
                              ],
                              style: NexusTextStyles.monoCode(fontSize: 14),
                              decoration:
                                  const InputDecoration(prefixText: '\$ '),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (_materialControllers.isNotEmpty) ...[
                    const Divider(height: 22),
                    Text(
                      'Approved Materials',
                      style: NexusTextStyles.cardTitle(),
                    ),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _materialControllers.length; i++) ...[
                      _MaterialOverrideRow(
                        entry: _materialControllers[i],
                        enabled: !_submitting,
                      ),
                      if (i != _materialControllers.length - 1)
                        const SizedBox(height: 10),
                    ],
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: NexusColors.techLeadAccent.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        _FeeRow('Subtotal', formatUsd(subtotal)),
                        const SizedBox(height: 4),
                        _FeeRow('12.24% Tax', formatUsd(tax)),
                        const Divider(height: 16),
                        _FeeRow(
                          'Total Extra Charge',
                          formatUsd(totalCharge),
                          bold: true,
                          valueColor: NexusColors.techLeadAccent,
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
                  Text(
                    'Review Note (Optional)',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _reviewNoteController,
                    enabled: !_submitting,
                    textInputAction: TextInputAction.done,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      hintText: 'Pricing or installation remarks...',
                    ),
                  ),
                ],
              ),
            ),
          ] else
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _decision == 'RejectedForResurvey'
                        ? 'Re-Survey Instructions (Required)'
                        : 'Infeasibility Reason (Required)',
                    style: NexusTextStyles.caption(
                      color: _decision == 'RejectedForResurvey'
                          ? NexusColors.warningText
                          : NexusColors.dangerText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _reviewNoteController,
                    enabled: !_submitting,
                    textInputAction: TextInputAction.done,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: _decision == 'RejectedForResurvey'
                          ? 'Specify missing photos, measurements, or checks...'
                          : 'Explain why this site cannot be provisioned...',
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: switch (_decision) {
              'Approved' => 'Approve & Lock Price',
              'RejectedForResurvey' => 'Send Back for Re-Survey',
              _ => 'Mark Not Feasible',
            },
            isLoading: _submitting,
            color: _decision == 'Approved'
                ? NexusColors.techLeadAccent
                : (_decision == 'RejectedForResurvey'
                    ? NexusColors.warningText
                    : NexusColors.dangerText),
            icon: switch (_decision) {
              'Approved' => CupertinoIcons.checkmark_shield_fill,
              'RejectedForResurvey' => CupertinoIcons.arrow_uturn_left_circle_fill,
              _ => CupertinoIcons.xmark_octagon_fill,
            },
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _MaterialEditControllers {
  _MaterialEditControllers({
    required this.item,
    required this.qtyController,
    required this.priceController,
  });

  final SurveyMaterialItemModel item;
  final TextEditingController qtyController;
  final TextEditingController priceController;

  void dispose() {
    qtyController.dispose();
    priceController.dispose();
  }
}

class _ReviewDecisionSegmentedPill extends StatelessWidget {
  const _ReviewDecisionSegmentedPill({
    required this.selected,
    required this.canApprove,
    required this.onChanged,
  });

  final String selected;
  final bool canApprove;
  final ValueChanged<String> onChanged;

  static const _options = ['Approved', 'RejectedForResurvey', 'NotFeasible'];

  @override
  Widget build(BuildContext context) {
    final safeIdx = _options.indexOf(selected).clamp(0, _options.length - 1);
    final alignX = -1.0 + (2.0 * safeIdx / (_options.length - 1));
    final accentColor = selected == 'Approved'
        ? NexusColors.techLeadAccent
        : (selected == 'RejectedForResurvey'
            ? NexusColors.warningText
            : NexusColors.dangerText);
    final selectedFg = NexusColors.readableAccent(accentColor);

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: NexusColors.segmentedTrack,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0x0A000000), width: 0.5),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: Alignment(alignX, 0),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / _options.length,
                heightFactor: 1.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: NexusColors.surface,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: const Color(0x0F000000),
                      width: 0.5,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14000000),
                        blurRadius: 8,
                        offset: Offset(0, 3),
                      ),
                      BoxShadow(
                        color: Color(0x0A000000),
                        blurRadius: 1,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final item in _options)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (item != selected && (item != 'Approved' || canApprove)) {
                        HapticFeedback.selectionClick();
                      }
                      onChanged(item);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 6,
                      ),
                      child: Opacity(
                        opacity: (item == 'Approved' && !canApprove) ? 0.45 : 1.0,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (item == 'Approved' && !canApprove) ...[
                                const Icon(
                                  CupertinoIcons.lock_fill,
                                  size: 11,
                                  color: NexusColors.textSecondary,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Text(
                                switch (item) {
                                  'Approved' => 'Approve',
                                  'RejectedForResurvey' => 'Re-Survey',
                                  _ => 'Not Feasible',
                                },
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                style: NexusTextStyles.caption(
                                  color: item == selected
                                      ? selectedFg
                                      : NexusColors.textSecondary,
                                ).copyWith(
                                  fontWeight: item == selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MaterialOverrideRow extends StatelessWidget {
  const _MaterialOverrideRow({
    required this.entry,
    required this.enabled,
  });

  final _MaterialEditControllers entry;
  final bool enabled;

  static final TextInputFormatter _decimalFormatter =
      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'));

  double _parse(TextEditingController ctrl) {
    final v = double.tryParse(ctrl.text.trim());
    if (v == null || !v.isFinite || v < 0) return 0;
    return v;
  }

  @override
  Widget build(BuildContext context) {
    final lineTotal =
        roundUsd(_parse(entry.qtyController) * _parse(entry.priceController));
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: NexusColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${entry.item.itemName} (${entry.item.unit})',
                  style: NexusTextStyles.bodyMedium(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatUsd(lineTotal),
                style: NexusTextStyles.monoCode(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: NexusColors.techLeadAccent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Qty', style: NexusTextStyles.caption()),
                    const SizedBox(height: 4),
                    TextField(
                      controller: entry.qtyController,
                      enabled: enabled,
                      textInputAction: TextInputAction.next,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [_decimalFormatter],
                      style: NexusTextStyles.monoCode(fontSize: 13.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Unit Price (\$)', style: NexusTextStyles.caption()),
                    const SizedBox(height: 4),
                    TextField(
                      controller: entry.priceController,
                      enabled: enabled,
                      textInputAction: TextInputAction.next,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [_decimalFormatter],
                      style: NexusTextStyles.monoCode(fontSize: 13.5),
                      decoration: const InputDecoration(prefixText: '\$ '),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CheckBadge extends StatelessWidget {
  const _CheckBadge(this.label, this.ok);

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return StatusPill(
      label: '${ok ? '✓' : '✕'} $label',
      textColor: ok ? NexusColors.successText : NexusColors.dangerText,
      backgroundColor: ok ? NexusColors.successBg : NexusColors.dangerBg,
    );
  }
}

class _FeeRow extends StatelessWidget {
  const _FeeRow(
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
        Text(
          value,
          style: NexusTextStyles.monoCode(
            fontSize: bold ? 14 : 12.5,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
