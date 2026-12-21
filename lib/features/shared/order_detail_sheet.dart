import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/workflow_evidence_widgets.dart';

/// Shows full order details, 8-step progress, deposit & extra charges,
/// latest survey/installation reports, timeline, and optional rating CTA.
Future<void> showOrderDetailSheet(
  BuildContext context,
  OrderModel order, {
  OrderDetailModel? detail,
  ConnectionModel? connection,
  String? connectionStatus,
  PlanChangeRequestModel? pendingPlanChange,
  List<ServicePlanModel> availablePlans = const [],
  bool allowPlanChange = false,
  bool allowRating = false,
  bool fetchLiveDetail = false,
  bool? hidePricing,
  bool hideEmptyTimeline = false,
  VoidCallback? onCancelOrder,
  VoidCallback? onUpdated,
}) {
  return showNexusBottomSheet<void>(
    context,
    title: 'Order ${order.code}',
    subtitle: '${order.planName} · ${formatLineCount(order.connectionCount)}',
    child: _OrderDetailSheetBody(
      initialOrder: detail?.order ?? order,
      initialDetail: detail,
      connection: connection,
      connectionStatus: connectionStatus ?? connection?.status,
      pendingPlanChange: pendingPlanChange,
      availablePlans: availablePlans,
      allowPlanChange: allowPlanChange,
      allowRating: allowRating,
      fetchLiveDetail: fetchLiveDetail,
      hidePricing: hidePricing,
      hideEmptyTimeline: hideEmptyTimeline,
      onCancelOrder: onCancelOrder,
      onUpdated: onUpdated,
    ),
  );
}

class _OrderDetailSheetBody extends StatefulWidget {
  const _OrderDetailSheetBody({
    required this.initialOrder,
    required this.allowRating,
    required this.fetchLiveDetail,
    this.initialDetail,
    this.connection,
    this.connectionStatus,
    this.pendingPlanChange,
    this.availablePlans = const [],
    this.allowPlanChange = false,
    this.hidePricing,
    this.hideEmptyTimeline = false,
    this.onCancelOrder,
    this.onUpdated,
  });

  final OrderModel initialOrder;
  final OrderDetailModel? initialDetail;
  final ConnectionModel? connection;
  final String? connectionStatus;
  final PlanChangeRequestModel? pendingPlanChange;
  final List<ServicePlanModel> availablePlans;
  final bool allowPlanChange;
  final bool allowRating;
  final bool fetchLiveDetail;
  final bool? hidePricing;
  final bool hideEmptyTimeline;
  final VoidCallback? onCancelOrder;
  final VoidCallback? onUpdated;

  @override
  State<_OrderDetailSheetBody> createState() => _OrderDetailSheetBodyState();
}

class _OrderDetailSheetBodyState extends State<_OrderDetailSheetBody> {
  late OrderModel _order;
  late List<OrderTimelineEntry> _history;
  late List<OrderFeedbackItem> _feedback;
  List<CityModel> _cities = const [];
  OrderWorkflowModel? _workflow;
  bool _loading = false;
  String? _error;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _order = widget.initialOrder;
    _history = widget.initialDetail?.history ?? _order.timeline;
    _feedback = widget.initialDetail?.feedback ??
        (_order.feedbackRating != null
            ? [
                OrderFeedbackItem(
                  rating: _order.feedbackRating!,
                  comment: _order.feedbackComment ?? '',
                  createdAt: '',
                ),
              ]
            : const []);
    _workflow = widget.initialDetail?.workflow;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadLiveData();
    });
  }

  String _cityLabel(String code) {
    for (final city in _cities) {
      if (city.code == code) return '${city.name} ($code)';
    }
    return code;
  }

  Future<void> _loadLiveData() async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated) return;

    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });

    final role = controller.role;
    final isCustomer = role == NexusRole.customer;
    final canReadOperationsDetail = role == NexusRole.retail ||
        role == NexusRole.technical ||
        role == NexusRole.techLead;

    OrderDetailModel? fetchedDetail = widget.initialDetail;
    OrderWorkflowModel? fetchedWorkflow = widget.initialDetail?.workflow;
    List<CityModel> fetchedCities = _cities;
    String? errorMsg;

    final needDetail = widget.fetchLiveDetail &&
        fetchedDetail == null &&
        (isCustomer || canReadOperationsDetail);
    final needWorkflow = fetchedWorkflow == null;
    final needCities = fetchedCities.isEmpty;

    final futures = <Future<void>>[];

    if (needDetail) {
      futures.add(() async {
        try {
          fetchedDetail = isCustomer
              ? await controller.repository.getCustomerOrderDetail(_order.code)
              : await controller.repository.getOrderDetail(_order.code);
        } on NexusApiException catch (e) {
          errorMsg ??= e.message;
        } catch (_) {
          errorMsg ??= 'Unable to refresh order details.';
        }
      }());
    }

    if (needWorkflow) {
      futures.add(() async {
        try {
          fetchedWorkflow = isCustomer
              ? await controller.repository.getCustomerOrderWorkflow(_order.code)
              : await controller.repository.getOrderWorkflow(_order.code);
        } on NexusApiException catch (e) {
          errorMsg ??= e.message;
        } catch (_) {
          errorMsg ??= 'Unable to load latest workflow details.';
        }
      }());
    }

    if (needCities) {
      futures.add(() async {
        try {
          final cities = await controller.repository.listCities();
          if (cities.isNotEmpty) {
            fetchedCities = cities;
          }
        } catch (_) {
          // Non-fatal fallback to city code.
        }
      }());
    }

    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }

    if (!mounted || seq != _loadSeq) return;
    setState(() {
      if (fetchedDetail != null) {
        _order = fetchedDetail!.order;
        _history = fetchedDetail!.history;
        _feedback = fetchedDetail!.feedback;
      } else if (fetchedWorkflow != null) {
        _order = fetchedWorkflow!.order;
      }
      if (fetchedWorkflow != null) {
        _workflow = fetchedWorkflow;
      }
      _cities = fetchedCities;
      _error = errorMsg;
      _loading = false;
    });
  }

  Widget _buildProgressSegment({
    required int index,
    required int activeIndex,
    required bool isHalted,
    required bool isConnected,
    Color? inactiveColor,
  }) {
    final isCompleted = !isHalted && (isConnected || index < activeIndex);
    final isCurrent =
        isHalted ? index == activeIndex : (!isConnected && index == activeIndex);
    final Color segmentColor;
    if (isHalted && isCurrent) {
      segmentColor = NexusColors.dangerText;
    } else if (inactiveColor != null && isCurrent) {
      segmentColor = inactiveColor;
    } else if (isConnected) {
      segmentColor = NexusColors.successText;
    } else if (isCompleted || isCurrent) {
      segmentColor = NexusColors.customerAccent;
    } else {
      segmentColor = const Color(0x18767680);
    }

    return Container(
      height: 6,
      decoration: BoxDecoration(
        color: segmentColor,
        borderRadius: BorderRadius.circular(999),
        boxShadow: isCurrent
            ? [
                BoxShadow(
                  color: segmentColor.withValues(alpha: 0.35),
                  blurRadius: 6,
                ),
              ]
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final role = NexusScope.read(context).role;
    final isCustomer = role == NexusRole.customer;
    final effectiveHidePricing = widget.hidePricing ??
        (role == NexusRole.technical || role == NexusRole.techLead);

    final activeFeedback = _feedback.isNotEmpty ? _feedback.first : null;
    final rating = activeFeedback?.rating ?? _order.feedbackRating;
    final comment = activeFeedback?.comment ?? _order.feedbackComment;

    // Preserve live connection lifecycle state (Suspended/Terminated) even after
    // OrderDetail refreshes, because ServiceOrder.Status remains 'Connected'.
    final effectiveStatus = (_order.status == 'Connected' &&
            (widget.connectionStatus == 'TemporarilyInactive' ||
                widget.connectionStatus == 'PermanentlyInactive'))
        ? widget.connectionStatus!
        : _order.status;

    final stepIndex = resolveOrderWorkflowStepIndex(effectiveStatus);
    final isHalted =
        effectiveStatus == 'NotFeasible' || effectiveStatus == 'Cancelled';
    final isTempSuspended = effectiveStatus == 'TemporarilyInactive';
    final isPermClosed = effectiveStatus == 'PermanentlyInactive';
    final isConnected =
        stepIndex == 7 && !isTempSuspended && !isPermClosed && !isHalted;
    final Color? closedHighlight = isTempSuspended
        ? NexusColors.warningText
        : (isPermClosed ? NexusColors.dangerText : null);
    final activeSegment = isHalted
        ? (effectiveStatus == 'NotFeasible' ? 3 : 0)
        : (stepIndex >= 0 ? stepIndex : 0);

    final depositRequired =
        _workflow?.depositRequired ?? _order.depositRequired;
    final depositCollected =
        _workflow?.depositCollected ?? _order.depositCollected;
    final depositStatus = _workflow?.depositStatus ?? _order.depositStatus;
    final extraTotal =
        _workflow?.additionalChargeTotal ?? _order.additionalChargeTotal;
    final extraPaid =
        _workflow?.additionalChargePaid ?? _order.additionalChargePaid;
    final requestedEquipment =
        _workflow?.requestedProductName ?? _order.requestedProductName;

    final stagePayments = List<OrderStagePaymentModel>.of(
      _workflow?.stagePayments ?? const [],
    )..sort((a, b) => b.id.compareTo(a.id));

    final surveyReports = List<SurveyReportModel>.of(
      _workflow?.surveyReports ?? const [],
    )..sort((a, b) => b.version.compareTo(a.version));

    final installationReports = List<InstallationReportModel>.of(
      _workflow?.installationReports ?? const [],
    )..sort((a, b) => b.version.compareTo(a.version));

    final showTimeline = !(widget.hideEmptyTimeline && _history.isEmpty);
    final ratingAccent = role == NexusRole.retail
        ? NexusColors.retailAccent
        : NexusColors.customerAccent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_error != null) ...[
          BentoErrorCard(
            title: 'Order Refresh Issue',
            message: _error!,
            onRetry: _loadLiveData,
          ),
          const SizedBox(height: 10),
        ],

        // 1. Order Progress Strip (8-Segment Discrete Capsule Stepper)
        BentoCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isHalted
                          ? orderWorkflowStageLabel(effectiveStatus)
                          : 'Step ${activeSegment + 1} of 8 · ${orderWorkflowStageLabel(effectiveStatus)}',
                      style: NexusTextStyles.cardTitle(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_loading) ...[
                    const SizedBox(width: 8),
                    const CupertinoActivityIndicator(radius: 7.5),
                  ],
                  const SizedBox(width: 8),
                  Flexible(child: StatusPill.forOrderStatus(effectiveStatus)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (var i = 0; i < 8; i++) ...[
                    Expanded(
                      child: _buildProgressSegment(
                        index: i,
                        activeIndex: activeSegment,
                        isHalted: isHalted,
                        isConnected: isConnected,
                        inactiveColor: closedHighlight,
                      ),
                    ),
                    if (i != 7) const SizedBox(width: 4),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                orderWorkflowNextCue(effectiveStatus),
                style: NexusTextStyles.caption(
                  color: (isHalted || isPermClosed)
                      ? NexusColors.dangerText
                      : (isTempSuspended
                          ? NexusColors.warningText
                          : NexusColors.textSecondary),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ServiceTypeBadge(type: _order.type),
                  CopyableCodeBadge(rawCode: _order.code, label: 'Order'),
                  if (_order.accountId != null)
                    CopyableCodeBadge(
                      rawCode: _order.accountId!,
                      displayCode: formatAccountId(_order.accountId!),
                      label: 'Account',
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _DetailLine(
                label: 'Customer',
                value: '${_order.customerName} (${_order.customerCode})',
              ),
              const SizedBox(height: 6),
              _DetailLine(
                label: 'Territory',
                value: _cityLabel(_order.cityCode),
              ),
              if (_order.address.isNotEmpty) ...[
                const SizedBox(height: 6),
                _DetailLine(label: 'Address', value: _order.address),
              ],
              const SizedBox(height: 6),
              if (!effectiveHidePricing)
                _DetailLine(
                  label: 'Plan Rate',
                  value:
                      '${formatUsd(_order.snapshotPrice)} · ${formatLineCount(_order.connectionCount)}',
                  mono: true,
                )
              else
                _DetailLine(
                  label: 'Lines',
                  value: formatLineCount(_order.connectionCount),
                ),
              if (requestedEquipment != null) ...[
                const SizedBox(height: 6),
                _DetailLine(
                  label: 'Requested Equipment',
                  value: requestedEquipment,
                ),
              ],
            ],
          ),
        ),

        // 1b. Connection & Plan Change (for linked installed connections)
        if (widget.connection != null) ...[
          const SizedBox(height: 12),
          _buildConnectionPlanCard(context, widget.connection!),
        ],

        // 2. Deposit & Extra Charges Summary (hidden in price-free roles)
        if (!effectiveHidePricing) ...[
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
                        'DEPOSIT & EXTRA CHARGES',
                        style: NexusTextStyles.eyebrow(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(child: StatusPill.forStatus(depositStatus)),
                  ],
                ),
                const SizedBox(height: 10),
                _DetailLine(
                  label: 'Security Deposit',
                  value:
                      '${formatUsd(depositCollected)} / ${formatUsd(depositRequired)}${_order.bulkDiscountPercent > 0 ? ' (${_order.bulkDiscountPercent}% waiver)' : ''}',
                  mono: true,
                ),
                if (extraTotal > 0) ...[
                  const SizedBox(height: 6),
                  _DetailLine(
                    label: 'Extra Charges',
                    value:
                        '${formatUsd(extraPaid)} / ${formatUsd(extraTotal)} paid (incl. 12.24% tax)',
                    mono: true,
                  ),
                ],
              ],
            ),
          ),
        ],

        // 2b. Stage Payments (hidden in price-free roles)
        if (!effectiveHidePricing && stagePayments.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildStagePaymentsCard(stagePayments),
        ],

        // 3. All Survey Reports (newest first)
        for (final survey in surveyReports) ...[
          const SizedBox(height: 12),
          _buildSurveyReportCard(
            survey,
            isCustomer: isCustomer,
            hidePricing: effectiveHidePricing,
          ),
        ],

        // 4. All Installation Reports (newest first)
        for (final installation in installationReports) ...[
          const SizedBox(height: 12),
          _buildInstallationReportCard(
            installation,
            isCustomer: isCustomer,
            hidePricing: effectiveHidePricing,
          ),
        ],

        // 5. Provisioning Timeline
        if (showTimeline) ...[
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text('PROVISIONING TIMELINE', style: NexusTextStyles.eyebrow()),
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: _history.isEmpty
                ? Text(
                    'Timeline events will appear as provisioning progresses.',
                    style: NexusTextStyles.caption(),
                  )
                : Column(
                    children: [
                      for (var i = 0; i < _history.length; i++) ...[
                        _TimelineItem(
                          entry: _history[i],
                          isLast: i == _history.length - 1,
                        ),
                      ],
                    ],
                  ),
          ),
        ],

        // 6. Service Rating
        if (rating != null) ...[
          const SizedBox(height: 14),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Service Rating',
                        style: NexusTextStyles.cardTitle(),
                      ),
                    ),
                    for (var s = 0; s < 5; s++)
                      Icon(
                        s < rating
                            ? CupertinoIcons.star_fill
                            : CupertinoIcons.star,
                        size: 16,
                        color: NexusColors.retailAccent,
                      ),
                  ],
                ),
                if (comment != null && comment.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(comment, style: NexusTextStyles.caption()),
                ],
              ],
            ),
          ),
        ] else if (widget.allowRating &&
            _order.status == 'Connected' &&
            !_order.hasFeedback) ...[
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'Rate This Connection (1–5 Stars)',
            color: ratingAccent,
            icon: CupertinoIcons.star_fill,
            onPressed: () {
              final rootContext =
                  Navigator.of(context, rootNavigator: true).context;
              Navigator.of(context).pop();
              showFeedbackRatingSheet(
                rootContext,
                _order,
                onSubmitted: widget.onUpdated,
              );
            },
          ),
        ],

        // 7. Optional Cancel Order Action
        if (widget.onCancelOrder != null) ...[
          const SizedBox(height: 14),
          NexusSecondaryButton(
            label: 'Cancel Order',
            icon: CupertinoIcons.xmark_circle,
            foregroundColor: NexusColors.dangerText,
            onPressed: () {
              Navigator.of(context).pop();
              widget.onCancelOrder!();
            },
          ),
        ],
      ],
    );
  }

  Widget _buildStagePaymentsCard(List<OrderStagePaymentModel> payments) {
    return BentoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'STAGE PAYMENTS (${payments.length})',
            style: NexusTextStyles.eyebrow(),
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < payments.length; i++) ...[
            _buildStagePaymentRow(payments[i]),
            if (i != payments.length - 1) const Divider(height: 18),
          ],
        ],
      ),
    );
  }

  Widget _buildStagePaymentRow(OrderStagePaymentModel p) {
    final stageLabel = switch (p.stage) {
      'InitialDeposit' => 'Stage 1 · Deposit',
      'InstallationAdjustment' => 'Stage 2 · Post-Survey',
      _ => p.stage,
    };
    final metaParts = <String>[
      friendlyMethodLabel(p.method),
      if (p.reference.trim().isNotEmpty) 'Ref ${p.reference.trim()}',
    ];
    final actorParts = <String>[
      if (p.submittedBy.trim().isNotEmpty) 'Submitted by ${p.submittedBy.trim()}',
      if (p.submittedAt.trim().isNotEmpty && p.submittedAt.trim() != '—')
        formatLocalTimestamp(p.submittedAt),
      if (p.confirmedBy != null && p.confirmedBy!.trim().isNotEmpty)
        'Reviewed by ${p.confirmedBy!.trim()}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                stageLabel,
                style: NexusTextStyles.bodyMedium().copyWith(
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(child: StatusPill.forStatus(p.status)),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              formatUsd(p.amount),
              style: NexusTextStyles.monoCode(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: NexusColors.textPrimary,
              ),
            ),
            if (metaParts.isNotEmpty)
              Text(
                metaParts.join(' · '),
                style: NexusTextStyles.caption(),
              ),
          ],
        ),
        if (actorParts.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            actorParts.join(' · '),
            style: NexusTextStyles.caption(color: NexusColors.textTertiary),
          ),
        ],
        if (p.note.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(p.note.trim(), style: NexusTextStyles.caption()),
        ],
        if (p.refundedAmount > 0) ...[
          const SizedBox(height: 4),
          Text(
            'Refunded ${formatUsd(p.refundedAmount)}${p.refundReference != null && p.refundReference!.trim().isNotEmpty ? ' · Ref ${p.refundReference!.trim()}' : ''}',
            style: NexusTextStyles.caption(color: NexusColors.neutralPurpleText),
          ),
        ],
        if (p.rejectionReason != null && p.rejectionReason!.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: NexusColors.dangerBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: NexusColors.dangerText.withValues(alpha: 0.24),
                width: 0.75,
              ),
            ),
            child: Text(
              'Rejection reason: ${p.rejectionReason!.trim()}',
              style: NexusTextStyles.caption(color: NexusColors.dangerText)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSurveyReportCard(
    SurveyReportModel survey, {
    required bool isCustomer,
    required bool hidePricing,
  }) {
    final proposedMatTotal = roundUsd(
      survey.materials.fold<double>(
        0.0,
        (sum, m) => sum + roundUsd(m.quantity * m.unitPrice),
      ),
    );
    final proposedSubtotal = roundUsd(
      survey.proposedEquipmentFee +
          proposedMatTotal +
          survey.proposedInstallationFee,
    );
    final hasApprovedFees = survey.decision == 'Approved' &&
        (survey.approvedAdditionalTotal > 0 ||
            survey.approvedEquipmentFee > 0 ||
            survey.approvedMaterialFee > 0 ||
            survey.approvedInstallationFee > 0);
    final hasProposedFees =
        survey.decision != 'Approved' && proposedSubtotal > 0;

    final metaParts = <String>[
      if (survey.surveyedBy.trim().isNotEmpty)
        'Surveyed by ${survey.surveyedBy.trim()}',
      if (survey.surveyedAt.trim().isNotEmpty &&
          survey.surveyedAt.trim() != '—')
        formatLocalTimestamp(survey.surveyedAt),
      if (survey.reviewedBy != null && survey.reviewedBy!.trim().isNotEmpty)
        'Reviewed by ${survey.reviewedBy!.trim()}',
    ];

    return BentoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'SURVEY REPORT (v${survey.version})',
                  style: NexusTextStyles.eyebrow(),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(child: StatusPill.forStatus(survey.decision)),
            ],
          ),
          if (metaParts.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              metaParts.join(' · '),
              style: NexusTextStyles.caption(color: NexusColors.textTertiary),
            ),
          ],
          const SizedBox(height: 10),
          _DetailLine(
            label: 'Feasibility',
            value:
                '${survey.distanceOk ? 'Distance OK' : 'Distance Issue'}${survey.distanceMeters != null ? ' (${formatQuantity(survey.distanceMeters!)} m)' : ''} · ${survey.serverAvailable ? 'Server Ready' : 'No Port'}',
          ),
          if (_order.type == ServiceType.dialUp &&
              survey.landlineFeasible != null) ...[
            const SizedBox(height: 6),
            _DetailLine(
              label: 'Landline Check',
              value: survey.landlineFeasible! ? 'Feasible' : 'Not Feasible',
            ),
          ],
          if (survey.recommendedProductName != null) ...[
            const SizedBox(height: 6),
            _DetailLine(
              label: 'Hardware',
              value: survey.recommendedProductName!,
            ),
          ],
          if (!hidePricing && hasApprovedFees) ...[
            const SizedBox(height: 6),
            _DetailLine(
              label: 'Approved Extra',
              value: formatUsd(survey.approvedAdditionalTotal),
              mono: true,
            ),
            const SizedBox(height: 3),
            Text(
              'Equip ${formatUsd(survey.approvedEquipmentFee)} + Materials ${formatUsd(survey.approvedMaterialFee)} + Install ${formatUsd(survey.approvedInstallationFee)} + Tax (12.24%) ${formatUsd(survey.taxAmount)}',
              style: NexusTextStyles.caption(color: NexusColors.textTertiary),
            ),
          ] else if (!hidePricing && hasProposedFees) ...[
            const SizedBox(height: 6),
            _DetailLine(
              label: 'Proposed Extra',
              value: formatUsd(proposedSubtotal),
              mono: true,
            ),
            const SizedBox(height: 3),
            Text(
              'Equip ${formatUsd(survey.proposedEquipmentFee)} + Materials ${formatUsd(proposedMatTotal)} + Install ${formatUsd(survey.proposedInstallationFee)} (excl. tax)',
              style: NexusTextStyles.caption(color: NexusColors.textTertiary),
            ),
          ],
          if (survey.materials.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: NexusColors.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: NexusColors.borderSubtle,
                  width: 0.75,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MATERIALS (${survey.materials.length})',
                    style: NexusTextStyles.eyebrow(),
                  ),
                  const SizedBox(height: 6),
                  for (final m in survey.materials) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        _formatSurveyMaterialLine(
                          m,
                          approved: survey.decision == 'Approved',
                          hidePricing: hidePricing,
                        ),
                        style: NexusTextStyles.caption(
                          color: NexusColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (survey.siteNotes.isNotEmpty) ...[
            const SizedBox(height: 6),
            _DetailLine(label: 'Field Notes', value: survey.siteNotes),
          ],
          if (survey.reviewNote != null && survey.reviewNote!.isNotEmpty) ...[
            const SizedBox(height: 6),
            _DetailLine(label: 'Review Note', value: survey.reviewNote!),
          ],
          if (!isCustomer && survey.attachmentDocumentId != null) ...[
            const SizedBox(height: 10),
            AuthenticatedEvidenceImage(
              documentId: survey.attachmentDocumentId!,
              fileName: survey.attachmentFileName,
              height: 140,
              label: 'Site Survey Attachment',
            ),
          ],
        ],
      ),
    );
  }

  String _formatSurveyMaterialLine(
    SurveyMaterialItemModel m, {
    required bool approved,
    required bool hidePricing,
  }) {
    final rawNote = m.note?.trim() ?? '';
    final cleanNote = hidePricing ? stripPricingFromNote(rawNote) : rawNote;
    final noteSuffix = cleanNote.isNotEmpty ? ' ($cleanNote)' : '';

    if (hidePricing) {
      final qty = approved ? m.approvedQuantity : m.quantity;
      return '• ${m.itemName}: ${formatQuantity(qty)} ${m.unit}$noteSuffix';
    }
    if (approved) {
      return '• ${m.itemName} (${m.unit}): Proposed ${formatQuantity(m.quantity)} × ${formatUsd(m.unitPrice)} → Approved ${formatQuantity(m.approvedQuantity)} × ${formatUsd(m.approvedUnitPrice)} = ${formatUsd(m.approvedTotal)}$noteSuffix';
    }
    final proposedTotal = roundUsd(m.quantity * m.unitPrice);
    return '• ${m.itemName} (${m.unit}): Proposed ${formatQuantity(m.quantity)} × ${formatUsd(m.unitPrice)} = ${formatUsd(proposedTotal)}$noteSuffix';
  }

  Widget _buildInstallationReportCard(
    InstallationReportModel installation, {
    required bool isCustomer,
    required bool hidePricing,
  }) {
    final metaParts = <String>[
      if (installation.installedBy.trim().isNotEmpty)
        'Installed by ${installation.installedBy.trim()}',
      if (installation.installedAt.trim().isNotEmpty &&
          installation.installedAt.trim() != '—')
        formatLocalTimestamp(installation.installedAt),
      if (installation.reviewedBy != null &&
          installation.reviewedBy!.trim().isNotEmpty)
        'Reviewed by ${installation.reviewedBy!.trim()}',
    ];

    return BentoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'INSTALLATION REPORT (v${installation.version})',
                  style: NexusTextStyles.eyebrow(),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(child: StatusPill.forStatus(installation.decision)),
            ],
          ),
          if (metaParts.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              metaParts.join(' · '),
              style: NexusTextStyles.caption(color: NexusColors.textTertiary),
            ),
          ],
          const SizedBox(height: 10),
          if (installation.assignedProductName != null) ...[
            _DetailLine(
              label: 'Hardware',
              value:
                  '${installation.assignedProductName!} × ${installation.equipmentQuantity}${installation.serialNumber != null && installation.serialNumber!.trim().isNotEmpty ? ' (S/N: ${installation.serialNumber!.trim()})' : ''}',
            ),
            const SizedBox(height: 6),
          ],
          _DetailLine(
            label: 'Signal Test',
            value: [
              installation.signalTestPassed ? 'Passed' : 'Attention Needed',
              if (installation.measuredSpeedKbps != null)
                '${installation.measuredSpeedKbps} Kbps',
              if (installation.portOrLineCode != null &&
                  installation.portOrLineCode!.trim().isNotEmpty)
                'Port ${installation.portOrLineCode!.trim()}',
            ].join(' · '),
          ),
          if (installation.customerRepresentative.isNotEmpty) ...[
            const SizedBox(height: 6),
            _DetailLine(
              label: 'Handover To',
              value: installation.customerAccepted
                  ? '${installation.customerRepresentative} (Accepted)'
                  : installation.customerRepresentative,
            ),
          ],
          if (installation.materials.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: NexusColors.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: NexusColors.borderSubtle,
                  width: 0.75,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MATERIALS DELIVERED (${installation.materials.length})',
                    style: NexusTextStyles.eyebrow(),
                  ),
                  const SizedBox(height: 6),
                  for (final m in installation.materials) ...[
                    Builder(
                      builder: (_) {
                        final rawNote = m.note?.trim() ?? '';
                        final displayNote = hidePricing
                            ? stripPricingFromNote(rawNote)
                            : rawNote;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• ${m.itemName}: ${formatQuantity(m.quantity)} ${m.unit}${displayNote.isNotEmpty ? ' ($displayNote)' : ''}',
                            style: NexusTextStyles.caption(
                              color: NexusColors.textPrimary,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (installation.handoverNote.isNotEmpty) ...[
            const SizedBox(height: 6),
            _DetailLine(
              label: 'Handover Note',
              value: installation.handoverNote,
            ),
          ],
          if (installation.reviewNote != null &&
              installation.reviewNote!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            _DetailLine(
              label: 'Review Note',
              value: installation.reviewNote!.trim(),
            ),
          ],
          if (!isCustomer && installation.attachmentDocumentId != null) ...[
            const SizedBox(height: 10),
            AuthenticatedEvidenceImage(
              documentId: installation.attachmentDocumentId!,
              fileName: installation.attachmentFileName,
              height: 140,
              label: 'Installation Handover Attachment',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildConnectionPlanCard(BuildContext context, ConnectionModel conn) {
    final pendingChange = widget.pendingPlanChange;
    final normalizedCurrentPlan = conn.planName.trim().toLowerCase();
    final currentPlanId = pendingChange?.currentPlanId ??
        widget.availablePlans
            .where(
              (p) =>
                  p.type == conn.type &&
                  p.name.trim().toLowerCase() == normalizedCurrentPlan,
            )
            .firstOrNull
            ?.id;
    final seenPlanIds = <int>{};
    final eligiblePlans = widget.availablePlans
        .where(
          (p) =>
              p.active &&
              p.type == conn.type &&
              (currentPlanId == null || p.id != currentPlanId) &&
              p.name.trim().toLowerCase() != normalizedCurrentPlan &&
              seenPlanIds.add(p.id),
        )
        .toList();
    final canRequestChange = widget.allowPlanChange &&
        conn.status == 'Active' &&
        conn.id != null &&
        pendingChange == null;

    return BentoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'CONNECTION & PLAN',
                  style: NexusTextStyles.eyebrow(),
                ),
              ),
              StatusPill.forStatus(conn.status),
            ],
          ),
          if (conn.equipmentName.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            _DetailLine(label: 'Equipment', value: conn.equipmentName),
          ],
          if (conn.activatedAt.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            _DetailLine(
              label: 'Activated',
              value: formatLocalTimestamp(conn.activatedAt),
            ),
          ],
          if (conn.suspendReason != null &&
              conn.suspendReason!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            _DetailLine(label: 'Suspension Note', value: conn.suspendReason!),
          ],
          if (widget.allowPlanChange) ...[
            const SizedBox(height: 12),
            if (pendingChange != null)
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: NexusColors.warningBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: NexusColors.warningText.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        CupertinoIcons.clock_fill,
                        size: 16,
                        color: NexusColors.warningText,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Plan change to ${pendingChange.targetPlanName} is pending review.',
                        style: NexusTextStyles.caption(
                          color: NexusColors.warningText,
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              )
            else if (canRequestChange)
              NexusPrimaryButton(
                label: 'Request Plan Change',
                icon: CupertinoIcons.arrow_2_circlepath,
                color: NexusColors.customerAccent,
                onPressed: () {
                  final rootContext =
                      Navigator.of(context, rootNavigator: true).context;
                  Navigator.of(context).pop();
                  showRequestPlanChangeSheet(
                    rootContext,
                    conn,
                    eligiblePlans: eligiblePlans,
                  );
                },
              )
            else if (conn.status != 'Active')
              Text(
                'Plan changes are available only for active connections.',
                style: NexusTextStyles.caption(),
              ),
          ],
        ],
      ),
    );
  }
}

/// Bottom sheet allowing subscribers to submit a Plan Change request for an active connection.
Future<void> showRequestPlanChangeSheet(
  BuildContext context,
  ConnectionModel connection, {
  required List<ServicePlanModel> eligiblePlans,
  ValueChanged<PlanChangeRequestModel>? onSubmitted,
}) {
  final hostContext = context;
  return showNexusBottomSheet<void>(
    hostContext,
    title: 'Request Plan Change',
    subtitle: '${connection.planName} · ${formatAccountId(connection.accountId)}',
    child: _RequestPlanChangeForm(
      connection: connection,
      eligiblePlans: eligiblePlans,
      onSubmitted: (created) {
        if (hostContext.mounted) {
          showNexusToast(
            hostContext,
            'Plan change to ${created.targetPlanName} submitted.',
          );
        }
        onSubmitted?.call(created);
      },
    ),
  );
}

class _RequestPlanChangeForm extends StatefulWidget {
  const _RequestPlanChangeForm({
    required this.connection,
    required this.eligiblePlans,
    required this.onSubmitted,
  });

  final ConnectionModel connection;
  final List<ServicePlanModel> eligiblePlans;
  final ValueChanged<PlanChangeRequestModel> onSubmitted;

  @override
  State<_RequestPlanChangeForm> createState() => _RequestPlanChangeFormState();
}

class _RequestPlanChangeFormState extends State<_RequestPlanChangeForm> {
  final TextEditingController _noteCtrl = TextEditingController();
  int? _selectedPlanId;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.eligiblePlans.isNotEmpty) {
      _selectedPlanId = widget.eligiblePlans.first.id;
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final targetPlanId = _selectedPlanId;
    final connectionId = widget.connection.id;
    if (_submitting || targetPlanId == null || connectionId == null) return;
    FocusManager.instance.primaryFocus?.unfocus();

    setState(() => _submitting = true);
    try {
      final controller = NexusScope.read(context);
      final note = _noteCtrl.text.trim();
      final created = await controller.repository.submitCustomerPlanChange(
        connectionId: connectionId,
        targetPlanId: targetPlanId,
        note: note.isEmpty ? null : note,
      );
      controller.notifyDataChanged();
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      widget.onSubmitted(created);
    } on NexusApiException catch (e) {
      if (!mounted) return;
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      showNexusToast(
        context,
        'Unable to submit plan change request.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.eligiblePlans.isEmpty) {
      return const BentoEmptyCard(
        icon: CupertinoIcons.arrow_2_circlepath,
        iconColor: NexusColors.publicAccent,
        iconBackground: NexusColors.infoBg,
        title: 'No Alternative Plans Available',
        subtitle:
            'There are no other active plans in this service category right now.',
      );
    }

    return PopScope(
      canPop: !_submitting,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('New Plan', style: NexusTextStyles.caption()),
                const SizedBox(height: 6),
                DropdownButtonFormField<int>(
                  initialValue: _selectedPlanId,
                  isExpanded: true,
                  borderRadius: BorderRadius.circular(14),
                  dropdownColor: NexusColors.surface,
                  icon: const Icon(
                    CupertinoIcons.chevron_up_chevron_down,
                    size: 15,
                    color: NexusColors.textSecondary,
                  ),
                  items: [
                    for (final plan in widget.eligiblePlans)
                      DropdownMenuItem(
                        value: plan.id,
                        child: Text(
                          '${plan.name} · ${formatUsd(plan.price)}${formatPlanCycleSuffix(plan.validityMonths)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (val) => setState(() => _selectedPlanId = val),
                ),
                const SizedBox(height: 12),
                Text('Note (Optional)', style: NexusTextStyles.caption()),
                const SizedBox(height: 6),
                TextField(
                  controller: _noteCtrl,
                  enabled: !_submitting,
                  maxLines: 2,
                  maxLength: 500,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    hintText: 'Reason for switching plan',
                    counterText: '',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: _submitting ? 'Submitting...' : 'Submit Plan Change',
            icon: CupertinoIcons.checkmark_alt,
            color: NexusColors.customerAccent,
            isLoading: _submitting,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

/// Interactive 1–5 star rating bottom sheet for Connected orders.
Future<void> showFeedbackRatingSheet(
  BuildContext context,
  OrderModel order, {
  VoidCallback? onSubmitted,
}) {
  return showNexusBottomSheet<void>(
    context,
    title: 'Rate Service',
    subtitle: 'Order ${order.code} · ${order.planName}',
    child: _FeedbackRatingForm(
      order: order,
      onSubmitted: onSubmitted,
    ),
  );
}

class _FeedbackRatingForm extends StatefulWidget {
  const _FeedbackRatingForm({
    required this.order,
    this.onSubmitted,
  });

  final OrderModel order;
  final VoidCallback? onSubmitted;

  @override
  State<_FeedbackRatingForm> createState() => _FeedbackRatingFormState();
}

class _FeedbackRatingFormState extends State<_FeedbackRatingForm> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _commentController = TextEditingController();
  int _selectedStars = 5;
  bool _submitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated) {
      showNexusToast(context, 'Sign in to continue.', isError: true);
      return;
    }

    final comment = _commentController.text.trim();
    if (comment.isEmpty) {
      showNexusToast(
        context,
        'Please enter a brief feedback comment.',
        isError: true,
      );
      return;
    }

    setState(() => _submitting = true);
    try {
      if (controller.role == NexusRole.customer) {
        await controller.repository.submitCustomerOrderFeedback(
          widget.order.code,
          rating: _selectedStars,
          comment: comment,
        );
      } else if (controller.role == NexusRole.retail) {
        await controller.repository.submitOrderFeedback(
          widget.order.code,
          rating: _selectedStars,
          comment: comment,
        );
      } else {
        throw const NexusApiException(
          403,
          'Only customers and retail staff can submit order feedback.',
        );
      }
      controller.notifyDataChanged();
      widget.onSubmitted?.call();
      if (!mounted) return;
      Navigator.of(context).pop();
      showNexusToast(
        context,
        'Submitted $_selectedStars/5 rating for ${widget.order.code}',
      );
    } on NexusApiException catch (e) {
      if (e.statusCode == 409) {
        controller.notifyDataChanged();
        widget.onSubmitted?.call();
        if (!mounted) return;
        Navigator.of(context).pop();
        showNexusToast(
          context,
          'Feedback already recorded for ${widget.order.code}.',
        );
        return;
      }
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        'Unable to submit feedback right now.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = NexusScope.read(context).role;
    final accentColor = role == NexusRole.retail
        ? NexusColors.retailAccent
        : NexusColors.customerAccent;

    return PopScope(
      canPop: !_submitting,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BentoCard(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text('Tap a rating (1–5)', style: NexusTextStyles.cardTitle()),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 1; i <= 5; i++)
                        IconButton(
                          onPressed: _submitting
                              ? null
                              : () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _selectedStars = i);
                                },
                          icon: AnimatedScale(
                            scale: i <= _selectedStars ? 1.15 : 1.0,
                            duration: const Duration(milliseconds: 140),
                            curve: Curves.easeOutCubic,
                            child: Icon(
                              i <= _selectedStars
                                  ? CupertinoIcons.star_fill
                                  : CupertinoIcons.star,
                              size: 30,
                              color: i <= _selectedStars
                                  ? NexusColors.retailAccent
                                  : NexusColors.textTertiary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _commentController,
                    enabled: !_submitting,
                    maxLines: 3,
                    maxLength: 600,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter a brief feedback comment.';
                      }
                      return null;
                    },
                    decoration: const InputDecoration(
                      hintText: 'Share installation speed or line quality...',
                      counterText: '',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting
                  ? 'Submitting...'
                  : 'Submit $_selectedStars-Star Feedback',
              color: accentColor,
              isLoading: _submitting,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({
    required this.label,
    required this.value,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(label, style: NexusTextStyles.caption()),
        ),
        Expanded(
          child: Text(
            value,
            style: mono
                ? NexusTextStyles.monoCode(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  )
                : NexusTextStyles.bodyMedium(),
          ),
        ),
      ],
    );
  }
}

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({required this.entry, required this.isLast});

  final OrderTimelineEntry entry;
  final bool isLast;

  Color _dotColorForStatus(String status) {
    final s = status.trim();
    if (s == 'Cancelled' ||
        s == 'NotFeasible' ||
        s == 'PermanentlyInactive' ||
        s.startsWith('Rejected')) {
      return NexusColors.dangerText;
    }
    if (s == 'Pending' ||
        s == 'PendingInitialBilling' ||
        s == 'PendingFinalBilling' ||
        s == 'TemporarilyInactive' ||
        s == 'SurveyPending' ||
        s == 'ReadyForInstallation') {
      return NexusColors.warningText;
    }
    if (s == 'Connected' ||
        s == 'Active' ||
        s == 'Approved' ||
        s == 'Confirmed' ||
        s == 'Paid') {
      return NexusColors.successText;
    }
    return NexusColors.publicAccent;
  }

  @override
  Widget build(BuildContext context) {
    final activeDotColor = _dotColorForStatus(entry.status);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 16,
            child: Column(
              children: [
                if (isLast)
                  Container(
                    width: 16,
                    height: 16,
                    margin: const EdgeInsets.only(top: 3),
                    decoration: BoxDecoration(
                      color: activeDotColor.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: activeDotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  )
                else ...[
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(top: 5),
                    decoration: BoxDecoration(
                      color: activeDotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: NexusColors.hairline,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(child: StatusPill.forOrderStatus(entry.status)),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          entry.actor,
                          overflow: TextOverflow.ellipsis,
                          style: NexusTextStyles.monoCode(
                            fontSize: 11,
                            color: NexusColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(entry.note, style: NexusTextStyles.body()),
                  const SizedBox(height: 3),
                  Text(
                    formatLocalTimestamp(entry.at),
                    style: NexusTextStyles.monoCode(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: NexusColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
