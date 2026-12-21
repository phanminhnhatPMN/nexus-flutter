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
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';

/// Billing Confirmations screen for Stage 1 Deposits and Stage 2 Extra Fees.
class BillingConfirmationsScreen extends StatefulWidget {
  const BillingConfirmationsScreen({super.key});

  @override
  State<BillingConfirmationsScreen> createState() =>
      _BillingConfirmationsScreenState();
}

class _BillingConfirmationsScreenState
    extends State<BillingConfirmationsScreen> {
  String? _stage; // null (All) | 'initial' | 'final'
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;
  String? _busyOrderCode;

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;

  List<OrderWorkflowModel> _items = const [];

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

      if (!controller.isAuthenticated || controller.role != NexusRole.billing) {
        Future.microtask(() {
          if (!mounted) return;
          _loadSeq++;
          setState(() {
            _items = const [];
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
          }
          _load();
        });
      }
    }
  }

  Future<void> _load() async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.billing) {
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
      final list = await repo.listBillingConfirmations(stage: _stage);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _items = list;
        _loading = false;
        _hasLoaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      final msg = e is NexusApiException
          ? e.message
          : 'Could not load confirmations. Please try again.';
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

  Future<void> _confirmInitial(OrderWorkflowModel wf) async {
    final repo = NexusScope.read(context).repository;
    setState(() => _busyOrderCode = wf.code);
    try {
      await repo.confirmInitialPayment(wf.code);
      if (!mounted) return;
      showNexusToast(
        context,
        'Confirmed deposit for ${wf.code} · Moved to Ready for Survey',
      );
      await _onMutated();
    } catch (e) {
      if (mounted) {
        showNexusToast(
          context,
          e is NexusApiException
              ? e.message
              : 'Unable to confirm deposit. Please try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busyOrderCode = null);
    }
  }

  Future<void> _confirmFinal(OrderWorkflowModel wf) async {
    final repo = NexusScope.read(context).repository;
    setState(() => _busyOrderCode = wf.code);
    try {
      await repo.confirmFinalPayment(wf.code);
      if (!mounted) return;
      showNexusToast(
        context,
        'Confirmed ${wf.code} · Moved to Ready to Install',
      );
      await _onMutated();
    } catch (e) {
      if (mounted) {
        showNexusToast(
          context,
          e is NexusApiException
              ? e.message
              : 'Unable to confirm extra fee. Please try again.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _busyOrderCode = null);
    }
  }

  void _showConfirmActionSheet(
    OrderWorkflowModel wf, {
    required bool isFinal,
    bool isZeroCase = false,
  }) {
    if (_busyOrderCode != null) return;
    showNexusBottomSheet<void>(
      context,
      title: isZeroCase
          ? 'Confirm \$0 & Dispatch'
          : isFinal
              ? 'Confirm Extra Fee'
              : 'Confirm Security Deposit',
      subtitle: 'Order ${wf.code} · ${wf.customerName}',
      child: _ConfirmWorkflowActionSheet(
        wf: wf,
        isFinal: isFinal,
        isZeroCase: isZeroCase,
        onConfirm: () => isFinal ? _confirmFinal(wf) : _confirmInitial(wf),
      ),
    );
  }

  void _showRejectSheet(OrderWorkflowModel wf, {required bool isFinal}) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: isFinal ? 'Reject Extra Fee' : 'Reject Deposit Receipt',
      subtitle: 'Order ${wf.code} · ${wf.customerName}',
      child: _RejectPaymentSheet(
        wf: wf,
        isFinal: isFinal,
        onRejected: () async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(context, 'Rejected submission for ${wf.code}');
          await _onMutated();
        },
      ),
    );
  }

  void _showCollectAndConfirmSheet(OrderWorkflowModel wf) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Collect & Confirm Extra Fee',
      subtitle:
          'Order ${wf.code} · Due ${formatUsd(wf.additionalChargeRemaining)}',
      child: _CollectAndConfirmSheet(
        wf: wf,
        onSubmittedOnly: () async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          await _onMutated();
        },
        onConfirmed: (amount) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(
            context,
            'Collected & confirmed ${formatUsd(amount)} for ${wf.code}',
          );
          await _onMutated();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: NexusColors.billingAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Confirm',
            subtitle: 'Approve Deposits & Extra Fees',
            role: NexusRole.billing,
          ),
          NexusSegmentedPill<String?>(
            values: const [null, 'initial', 'final'],
            selected: _stage,
            accentColor: NexusColors.billingAccent,
            labelBuilder: (s) => switch (s) {
              'initial' => 'Deposits',
              'final' => 'Extra Fees',
              _ => 'All',
            },
            onChanged: (s) {
              if (s == _stage) return;
              setState(() {
                _stage = s;
                _loading = true;
              });
              _load();
            },
          ),
          if (_loading && _hasLoaded) ...[
            const SizedBox(height: 10),
            const ClipRRect(
              borderRadius: BorderRadius.all(Radius.circular(999)),
              child: LinearProgressIndicator(
                minHeight: 2,
                color: NexusColors.billingAccent,
                backgroundColor: NexusColors.surfaceMuted,
              ),
            ),
            const SizedBox(height: 8),
          ] else
            const SizedBox(height: 14),
          if (_loading && !_hasLoaded)
            const BentoLoadingCard()
          else if (_error != null && !_hasLoaded)
            BentoErrorCard(
              title: 'Could not load confirmations',
              message: _error!,
              onRetry: _load,
            )
          else if (_items.isEmpty)
            const BentoEmptyCard(
              icon: CupertinoIcons.checkmark_seal,
              iconColor: NexusColors.neutralPurpleText,
              iconBackground: NexusColors.neutralPurpleBg,
              title: 'Queue is clear',
              subtitle:
                  'No orders waiting for billing confirmation right now.',
            )
          else
            for (final wf in _items) ...[
              if (wf.status == 'PendingInitialBilling')
                _InitialDepositCard(
                  wf: wf,
                  busy: _busyOrderCode == wf.code,
                  onTap: () => showOrderDetailSheet(
                    context,
                    wf.order,
                    detail: null,
                    fetchLiveDetail: false,
                    hideEmptyTimeline: true,
                    onUpdated: _onMutated,
                  ),
                  onConfirm: () =>
                      _showConfirmActionSheet(wf, isFinal: false),
                  onReject: () => _showRejectSheet(wf, isFinal: false),
                )
              else if (wf.status == 'PendingFinalBilling')
                _FinalChargeCard(
                  wf: wf,
                  busy: _busyOrderCode == wf.code,
                  onTap: () => showOrderDetailSheet(
                    context,
                    wf.order,
                    detail: null,
                    fetchLiveDetail: false,
                    hideEmptyTimeline: true,
                    onUpdated: _onMutated,
                  ),
                  onConfirmZeroOrSubmitted: () => _showConfirmActionSheet(
                    wf,
                    isFinal: true,
                    isZeroCase: wf.additionalChargeRemaining <= 0 &&
                        wf.pendingStage2Payment == null,
                  ),
                  onReject: () => _showRejectSheet(wf, isFinal: true),
                  onCollectAndConfirm: () => _showCollectAndConfirmSheet(wf),
                ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }
}

class _ConfirmWorkflowActionSheet extends StatefulWidget {
  const _ConfirmWorkflowActionSheet({
    required this.wf,
    required this.isFinal,
    required this.isZeroCase,
    required this.onConfirm,
  });

  final OrderWorkflowModel wf;
  final bool isFinal;
  final bool isZeroCase;
  final Future<void> Function() onConfirm;

  @override
  State<_ConfirmWorkflowActionSheet> createState() =>
      _ConfirmWorkflowActionSheetState();
}

class _ConfirmWorkflowActionSheetState
    extends State<_ConfirmWorkflowActionSheet> {
  bool _submitting = false;

  Future<void> _handleConfirm() async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.onConfirm();
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wf = widget.wf;
    final pending = widget.isFinal
        ? wf.pendingStage2Payment
        : wf.pendingStage1Payment;
    final amount = widget.isZeroCase
        ? 0.0
        : pending?.amount ??
            (widget.isFinal
                ? wf.additionalChargeRemaining
                : wf.depositRequired);
    final transitionText = widget.isFinal
        ? 'Order will move to Ready to Install'
        : 'Order will move to Ready for Survey';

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
                Text(
                  widget.isFinal
                      ? 'EXTRA FEE CONFIRMATION'
                      : 'DEPOSIT CONFIRMATION',
                  style: NexusTextStyles.eyebrow(),
                ),
                const SizedBox(height: 8),
                Text(
                  formatUsd(amount),
                  style: NexusTextStyles.metricHero(
                    fontSize: 22,
                    color: widget.isZeroCase
                        ? NexusColors.successText
                        : NexusColors.billingAccent,
                  ),
                ),
                const Divider(height: 18),
                _BreakdownLine('Order Code', wf.code),
                _BreakdownLine('Customer', wf.customerName),
                _BreakdownLine(
                  'Plan',
                  '${wf.planName} · ${formatLineCount(wf.connectionCount)}',
                ),
                if (widget.isFinal) ...[
                  _BreakdownLine(
                    'Subtotal',
                    formatUsd(wf.additionalChargeSubtotal),
                  ),
                  _BreakdownLine(
                    'Service Tax (12.24%)',
                    formatUsd(wf.additionalChargeTax),
                  ),
                ],
                if (pending != null) ...[
                  _BreakdownLine('Method', friendlyMethodLabel(pending.method)),
                  _BreakdownLine('Reference', pending.reference),
                  _BreakdownLine('Submitted By', pending.submittedBy),
                  _BreakdownLine(
                    'Submitted At',
                    formatLocalTimestamp(pending.submittedAt),
                  ),
                  if (pending.note.trim().isNotEmpty)
                    _BreakdownLine('Note', pending.note.trim()),
                ],
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: NexusColors.infoBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        CupertinoIcons.arrow_right_circle_fill,
                        size: 14,
                        color: NexusColors.infoText,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          transitionText,
                          style: NexusTextStyles.caption(
                            color: NexusColors.infoText,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: NexusSecondaryButton(
                  label: 'Cancel',
                  compact: true,
                  onPressed:
                      _submitting ? null : () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: NexusPrimaryButton(
                  label: _submitting ? 'Confirming...' : 'Confirm & Post',
                  compact: true,
                  color: widget.isZeroCase
                      ? NexusColors.successText
                      : NexusColors.billingAccent,
                  icon: CupertinoIcons.checkmark_alt,
                  isLoading: _submitting,
                  onPressed: _submitting ? null : _handleConfirm,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RejectPaymentSheet extends StatefulWidget {
  const _RejectPaymentSheet({
    required this.wf,
    required this.isFinal,
    required this.onRejected,
  });

  final OrderWorkflowModel wf;
  final bool isFinal;
  final Future<void> Function() onRejected;

  @override
  State<_RejectPaymentSheet> createState() => _RejectPaymentSheetState();
}

class _RejectPaymentSheetState extends State<_RejectPaymentSheet> {
  static const _quickReasons = [
    'Amount mismatch',
    'Invalid reference',
    'Unclear receipt',
  ];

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
    FocusManager.instance.primaryFocus?.unfocus();
    final repo = NexusScope.read(context).repository;
    setState(() => _submitting = true);
    try {
      if (widget.isFinal) {
        await repo.rejectFinalPayment(
          widget.wf.code,
          reason: _reasonCtrl.text.trim(),
        );
      } else {
        await repo.rejectInitialPayment(
          widget.wf.code,
          reason: _reasonCtrl.text.trim(),
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onRejected();
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to reject submission. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = widget.isFinal
        ? widget.wf.pendingStage2Payment
        : widget.wf.pendingStage1Payment;
    final amount = pending?.amount ??
        (widget.isFinal
            ? widget.wf.additionalChargeRemaining
            : widget.wf.depositRequired);

    return PopScope(
      canPop: !_submitting,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BentoCard(
              padding: const EdgeInsets.all(14),
              backgroundColor: NexusColors.surfaceMuted,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('RECEIPT RECAP', style: NexusTextStyles.eyebrow()),
                  const SizedBox(height: 6),
                  _BreakdownLine('Order Code', widget.wf.code),
                  _BreakdownLine('Amount', formatUsd(amount), bold: true),
                  if (pending != null) ...[
                    _BreakdownLine(
                      'Method',
                      friendlyMethodLabel(pending.method),
                    ),
                    _BreakdownLine('Reference', pending.reference),
                  ],
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: NexusColors.warningBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Returns to Retail for resubmission',
                      style: NexusTextStyles.caption(
                        color: NexusColors.warningText,
                      ).copyWith(fontWeight: FontWeight.w600),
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
                  Text('Rejection Reason', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _reasonCtrl,
                    enabled: !_submitting,
                    maxLength: 500,
                    maxLines: 3,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      hintText: 'Explain why the payment receipt was rejected',
                      counterText: '',
                    ),
                    onFieldSubmitted: (_) => _submit(),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.length < 3) {
                        return 'Please provide a rejection reason';
                      }
                      if (trimmed.length > 500) {
                        return 'Max 500 characters';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting ? 'Rejecting...' : 'Confirm Rejection',
              color: NexusColors.dangerText,
              icon: CupertinoIcons.xmark_circle_fill,
              isLoading: _submitting,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _CollectAndConfirmSheet extends StatefulWidget {
  const _CollectAndConfirmSheet({
    required this.wf,
    required this.onSubmittedOnly,
    required this.onConfirmed,
  });

  final OrderWorkflowModel wf;
  final Future<void> Function() onSubmittedOnly;
  final Future<void> Function(double amount) onConfirmed;

  @override
  State<_CollectAndConfirmSheet> createState() =>
      _CollectAndConfirmSheetState();
}

class _CollectAndConfirmSheetState extends State<_CollectAndConfirmSheet> {
  static const _methods = [
    ('Cash', 'Cash'),
    ('BankTransfer', 'Bank Transfer'),
    ('Cheque', 'Cheque'),
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _refCtrl;
  final _noteCtrl =
      TextEditingController(text: 'Collected and confirmed at Billing Office');
  String _operationId = generateOperationId('ADJ');

  late final double _amount;
  String _method = 'Cash';
  bool _stage2Submitted = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _amount = roundUsd(widget.wf.additionalChargeRemaining);
    _refCtrl = TextEditingController(text: 'ADJ-${widget.wf.code}');
  }

  void _refreshOperationId() {
    if (!_stage2Submitted) {
      _operationId = generateOperationId('ADJ');
    }
  }

  @override
  void dispose() {
    _refCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!_stage2Submitted && !(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final repo = NexusScope.read(context).repository;
    setState(() => _submitting = true);
    try {
      final note = _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim();
      if (!_stage2Submitted) {
        await repo.submitFinalPayment(
          widget.wf.code,
          amount: _amount,
          method: _method,
          reference: _refCtrl.text.trim(),
          note: note,
          operationId: _operationId,
        );
        _stage2Submitted = true;
      }
      try {
        await repo.confirmFinalPayment(
          widget.wf.code,
          note: note,
        );
      } catch (confirmError) {
        // Payment is already recorded; refresh parent so state stays consistent and allow retry of confirmation only.
        await widget.onSubmittedOnly();
        if (!mounted) return;
        setState(() => _submitting = false);
        showNexusToast(
          context,
          confirmError is NexusApiException
              ? confirmError.message
              : 'Payment saved, but confirmation failed. Tap Retry Confirmation.',
          isError: true,
        );
        return;
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onConfirmed(_amount);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to submit payment. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final wf = widget.wf;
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
                  _BreakdownLine(
                    'Subtotal',
                    formatUsd(wf.additionalChargeSubtotal),
                  ),
                  _BreakdownLine(
                    'Service Tax (12.24%)',
                    formatUsd(wf.additionalChargeTax),
                  ),
                  const Divider(height: 16),
                  _BreakdownLine(
                    'Remaining Due',
                    formatUsd(_amount),
                    bold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_stage2Submitted) ...[
              BentoCard(
                padding: const EdgeInsets.all(12),
                backgroundColor: NexusColors.warningBg,
                child: Text(
                  'Payment receipt recorded. Tap Retry Confirmation to dispatch installation.',
                  style: NexusTextStyles.caption(color: NexusColors.warningText),
                ),
              ),
            ] else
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
                        hintText: 'ADJ-${wf.code}',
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
                        hintText: 'Billing office receipt note',
                        counterText: '',
                      ),
                      onFieldSubmitted: (_) => _submit(),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting
                  ? 'Confirming...'
                  : _stage2Submitted
                      ? 'Retry Confirmation'
                      : 'Collect & Confirm (${formatUsd(_amount)})',
              color: NexusColors.billingAccent,
              icon: CupertinoIcons.checkmark_shield_fill,
              isLoading: _submitting,
              onPressed: _submitting ? null : _submit,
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
      selectedColor: NexusColors.neutralPurpleBg,
      side: BorderSide(
        color: selected
            ? NexusColors.billingAccent.withValues(alpha: 0.45)
            : NexusColors.borderSubtle,
        width: selected ? 1.2 : 0.8,
      ),
      labelStyle: NexusTextStyles.caption(
        color: selected ? NexusColors.billingAccent : NexusColors.textPrimary,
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

class _InitialDepositCard extends StatelessWidget {
  const _InitialDepositCard({
    required this.wf,
    required this.busy,
    required this.onTap,
    required this.onConfirm,
    required this.onReject,
  });

  final OrderWorkflowModel wf;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onConfirm;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final pending = wf.pendingStage1Payment;
    final displayAmount = pending?.amount ?? wf.depositRequired;

    return BentoCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: wf.serviceType),
              StatusPill.forOrderStatus(wf.status),
            ],
            trailing: Text(
              formatUsd(displayAmount),
              style: NexusTextStyles.metricHero(
                fontSize: 20,
                color: NexusColors.billingAccent,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(wf.customerName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 4),
          Text(
            '${wf.planName} · ${formatLineCount(wf.connectionCount)}',
            style: NexusTextStyles.caption(),
          ),
          const SizedBox(height: 8),
          CopyableCodeBadge(rawCode: wf.code, label: 'Order'),
          if (pending != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: NexusColors.surfaceMuted,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: NexusColors.borderSubtle,
                  width: 0.75,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SUBMITTED RECEIPT', style: NexusTextStyles.eyebrow()),
                  const SizedBox(height: 6),
                  _BreakdownLine('Method', friendlyMethodLabel(pending.method)),
                  _BreakdownLine('Reference', pending.reference),
                  _BreakdownLine(
                    'Submitted By',
                    '${pending.submittedBy} · ${formatLocalTimestamp(pending.submittedAt)}',
                  ),
                  if (pending.note.isNotEmpty)
                    _BreakdownLine('Note', pending.note),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: NexusPrimaryButton(
                    label: busy ? 'Working...' : 'Confirm Deposit',
                    compact: true,
                    color: NexusColors.billingAccent,
                    icon: CupertinoIcons.checkmark_alt,
                    onPressed: busy ? null : onConfirm,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: NexusSecondaryButton(
                    label: 'Reject',
                    compact: true,
                    icon: CupertinoIcons.xmark,
                    foregroundColor: NexusColors.dangerText,
                    onPressed: busy ? null : onReject,
                  ),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: NexusColors.warningBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Awaiting deposit receipt submission from Retail.',
                style: NexusTextStyles.caption(color: NexusColors.warningText)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 10),
            const NexusPrimaryButton(
              label: 'Confirm Deposit',
              compact: true,
              color: NexusColors.billingAccent,
              icon: CupertinoIcons.checkmark_alt,
              onPressed: null,
            ),
          ],
        ],
      ),
    );
  }
}

class _FinalChargeCard extends StatelessWidget {
  const _FinalChargeCard({
    required this.wf,
    required this.busy,
    required this.onTap,
    required this.onConfirmZeroOrSubmitted,
    required this.onReject,
    required this.onCollectAndConfirm,
  });

  final OrderWorkflowModel wf;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onConfirmZeroOrSubmitted;
  final VoidCallback onReject;
  final VoidCallback onCollectAndConfirm;

  @override
  Widget build(BuildContext context) {
    final pending = wf.pendingStage2Payment;
    final remaining = wf.additionalChargeRemaining;
    final isZeroCase = remaining <= 0 && pending == null;

    return BentoCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: wf.serviceType),
              StatusPill.forOrderStatus(wf.status),
            ],
            trailing: Text(
              formatUsd(remaining),
              style: NexusTextStyles.metricHero(
                fontSize: 20,
                color: isZeroCase
                    ? NexusColors.successText
                    : NexusColors.billingAccent,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(wf.customerName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 4),
          Text(
            '${wf.planName} · ${formatLineCount(wf.connectionCount)}',
            style: NexusTextStyles.caption(),
          ),
          const SizedBox(height: 8),
          CopyableCodeBadge(rawCode: wf.code, label: 'Order'),
          const Divider(height: 20),
          _BreakdownLine('Subtotal', formatUsd(wf.additionalChargeSubtotal)),
          _BreakdownLine(
              'Service Tax (12.24%)', formatUsd(wf.additionalChargeTax)),
          _BreakdownLine('Total', formatUsd(wf.additionalChargeTotal),
              bold: true),
          _BreakdownLine('Remaining', formatUsd(remaining), bold: true),
          if (pending != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: NexusColors.surfaceMuted,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: NexusColors.borderSubtle,
                  width: 0.75,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SUBMITTED RECEIPT', style: NexusTextStyles.eyebrow()),
                  const SizedBox(height: 6),
                  _BreakdownLine(
                    'Amount & Method',
                    '${formatUsd(pending.amount)} · ${friendlyMethodLabel(pending.method)}',
                  ),
                  _BreakdownLine('Reference', pending.reference),
                  _BreakdownLine(
                    'Submitted By',
                    '${pending.submittedBy} · ${formatLocalTimestamp(pending.submittedAt)}',
                  ),
                  if (pending.note.isNotEmpty)
                    _BreakdownLine('Note', pending.note),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (isZeroCase)
            NexusPrimaryButton(
              label: busy ? 'Dispatching...' : 'Confirm \$0 & Dispatch',
              compact: true,
              color: NexusColors.successText,
              icon: CupertinoIcons.checkmark_seal_fill,
              onPressed: busy ? null : onConfirmZeroOrSubmitted,
            )
          else if (pending != null)
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: NexusPrimaryButton(
                    label: busy ? 'Confirming...' : 'Confirm Payment',
                    compact: true,
                    color: NexusColors.billingAccent,
                    icon: CupertinoIcons.checkmark_alt,
                    onPressed: busy ? null : onConfirmZeroOrSubmitted,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: NexusSecondaryButton(
                    label: 'Reject',
                    compact: true,
                    icon: CupertinoIcons.xmark,
                    foregroundColor: NexusColors.dangerText,
                    onPressed: busy ? null : onReject,
                  ),
                ),
              ],
            )
          else
            NexusPrimaryButton(
              label: busy
                  ? 'Processing...'
                  : 'Collect & Confirm (${formatUsd(remaining)})',
              compact: true,
              color: NexusColors.billingAccent,
              icon: CupertinoIcons.money_dollar_circle_fill,
              onPressed: busy ? null : onCollectAndConfirm,
            ),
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
      padding: const EdgeInsets.symmetric(vertical: 2.5),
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
                fontSize: bold ? 13.5 : 12.5,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
