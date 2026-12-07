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

/// Shows full order details, 8-step progress, deposit & extra charges,
/// latest survey/installation reports, timeline, and optional rating CTA.
Future<void> showOrderDetailSheet(
  BuildContext context,
  OrderModel order, {
  OrderDetailModel? detail,
  bool allowRating = false,
  bool fetchLiveDetail = false,
  VoidCallback? onUpdated,
}) {
  return showNexusBottomSheet<void>(
    context,
    title: 'Order ${order.code}',
    subtitle: '${order.planName} · ${order.connectionCount} line(s)',
    child: _OrderDetailSheetBody(
      initialOrder: detail?.order ?? order,
      initialDetail: detail,
      allowRating: allowRating,
      fetchLiveDetail: fetchLiveDetail,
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
    this.onUpdated,
  });

  final OrderModel initialOrder;
  final OrderDetailModel? initialDetail;
  final bool allowRating;
  final bool fetchLiveDetail;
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

  int _resolveStepIndex(String status) {
    final idx = orderWorkflowStepIndex(status);
    if (idx >= 0) return idx;
    if (status.trim() == 'Feasible') return 3;
    return -1;
  }

  Widget _buildProgressSegment({
    required int index,
    required int activeIndex,
    required bool isHalted,
    required bool isConnected,
  }) {
    final isCompleted = !isHalted && (isConnected || index < activeIndex);
    final isCurrent =
        isHalted ? index == activeIndex : (!isConnected && index == activeIndex);
    final Color segmentColor;
    if (isHalted && isCurrent) {
      segmentColor = NexusColors.dangerText;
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
    final activeFeedback = _feedback.isNotEmpty ? _feedback.first : null;
    final rating = activeFeedback?.rating ?? _order.feedbackRating;
    final comment = activeFeedback?.comment ?? _order.feedbackComment;

    final stepIndex = _resolveStepIndex(_order.status);
    final isHalted =
        _order.status == 'NotFeasible' || _order.status == 'Cancelled';
    final isConnected = stepIndex == 7;
    final activeSegment =
        isHalted ? (_order.status == 'NotFeasible' ? 3 : 0) : (stepIndex >= 0 ? stepIndex : 0);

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

    final survey = _workflow?.latestSurvey;
    final installation = _workflow?.latestInstallation;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_loading) ...[
          const BentoLoadingCard(),
          const SizedBox(height: 10),
        ],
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
                          ? 'Order Status'
                          : 'Step ${stepIndex >= 0 ? stepIndex + 1 : 1} of 8',
                      style: NexusTextStyles.cardTitle(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: StatusPill.forOrderStatus(_order.status)),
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
                      ),
                    ),
                    if (i != 7) const SizedBox(width: 4),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ServiceTypeBadge(type: _order.type),
                ],
              ),
              const SizedBox(height: 10),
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
              _DetailLine(
                label: 'Snapshot Tariff',
                value:
                    '${formatUsd(_order.snapshotPrice)} × ${_order.connectionCount} lines',
              ),
              if (_order.accountId != null) ...[
                const SizedBox(height: 10),
                CopyableCodeBadge(
                  rawCode: _order.accountId!,
                  displayCode: formatAccountId(_order.accountId!),
                  label: 'Account',
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Deposit & Extra Charges Summary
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
                  StatusPill.forStatus(depositStatus),
                ],
              ),
              const SizedBox(height: 10),
              _DetailLine(
                label: 'Security Deposit',
                value:
                    '${formatUsd(depositCollected)} / ${formatUsd(depositRequired)} (${_order.bulkDiscountPercent}% waiver)',
              ),
              if (extraTotal > 0) ...[
                const SizedBox(height: 6),
                _DetailLine(
                  label: 'Extra Charges',
                  value:
                      '${formatUsd(extraPaid)} / ${formatUsd(extraTotal)} paid (incl. 12.24% tax)',
                ),
              ],
              if (requestedEquipment != null) ...[
                const SizedBox(height: 6),
                _DetailLine(
                  label: 'Requested Gear',
                  value: requestedEquipment,
                ),
              ],
            ],
          ),
        ),

        // 3. Latest Survey Report (if available)
        if (survey != null) ...[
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
                        'SURVEY REPORT (v${survey.version})',
                        style: NexusTextStyles.eyebrow(),
                      ),
                    ),
                    StatusPill.forStatus(survey.decision),
                  ],
                ),
                const SizedBox(height: 10),
                _DetailLine(
                  label: 'Feasibility',
                  value:
                      '${survey.distanceOk ? 'Distance OK' : 'Distance Issue'} · ${survey.serverAvailable ? 'Server Ready' : 'No Port'}',
                ),
                if (_order.type == ServiceType.dialUp &&
                    survey.landlineFeasible != null) ...[
                  const SizedBox(height: 6),
                  _DetailLine(
                    label: 'Landline Check',
                    value: survey.landlineFeasible!
                        ? 'Feasible'
                        : 'Not Feasible',
                  ),
                ],
                if (survey.recommendedProductName != null) ...[
                  const SizedBox(height: 6),
                  _DetailLine(
                    label: 'Hardware',
                    value: survey.recommendedProductName!,
                  ),
                ],
                if (survey.approvedAdditionalTotal > 0) ...[
                  const SizedBox(height: 6),
                  _DetailLine(
                    label: 'Approved Extra',
                    value: formatUsd(survey.approvedAdditionalTotal),
                  ),
                ],
                if (survey.siteNotes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _DetailLine(label: 'Field Notes', value: survey.siteNotes),
                ],
                if (survey.reviewNote != null &&
                    survey.reviewNote!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _DetailLine(label: 'Review Note', value: survey.reviewNote!),
                ],
              ],
            ),
          ),
        ],

        // 4. Latest Installation Report (if available)
        if (installation != null) ...[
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
                        'INSTALLATION REPORT (v${installation.version})',
                        style: NexusTextStyles.eyebrow(),
                      ),
                    ),
                    StatusPill.forStatus(installation.decision),
                  ],
                ),
                const SizedBox(height: 10),
                if (installation.assignedProductName != null) ...[
                  _DetailLine(
                    label: 'Hardware',
                    value: installation.serialNumber != null
                        ? '${installation.assignedProductName} (${installation.serialNumber})'
                        : installation.assignedProductName!,
                  ),
                  const SizedBox(height: 6),
                ],
                _DetailLine(
                  label: 'Signal Test',
                  value: [
                    installation.signalTestPassed ? 'Passed' : 'Attention Needed',
                    if (installation.measuredSpeedKbps != null)
                      '${installation.measuredSpeedKbps} Kbps',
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
                if (installation.handoverNote.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _DetailLine(
                    label: 'Handover Note',
                    value: installation.handoverNote,
                  ),
                ],
              ],
            ),
          ),
        ],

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
        ] else if (widget.allowRating && _order.status == 'Connected') ...[
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'Rate This Connection (1–5 Stars)',
            color: NexusColors.customerAccent,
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
      ],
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
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated) {
      showNexusToast(context, 'Sign in to continue.', isError: true);
      return;
    }

    final comment = _commentController.text.trim();
    setState(() => _submitting = true);
    try {
      await controller.repository.submitCustomerOrderFeedback(
        widget.order.code,
        rating: _selectedStars,
        comment: comment.isEmpty ? 'Rated $_selectedStars/5' : comment,
      );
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
    return PopScope(
      canPop: !_submitting,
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
                TextField(
                  controller: _commentController,
                  enabled: !_submitting,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Share installation speed or line quality...',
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
            color: NexusColors.customerAccent,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});

  final String label;
  final String value;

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
          child: Text(value, style: NexusTextStyles.bodyMedium()),
        ),
      ],
    );
  }
}

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({required this.entry, required this.isLast});

  final OrderTimelineEntry entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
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
                      color: NexusColors.successText.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: NexusColors.successText,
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
                    decoration: const BoxDecoration(
                      color: NexusColors.publicAccent,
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
                    entry.at,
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
