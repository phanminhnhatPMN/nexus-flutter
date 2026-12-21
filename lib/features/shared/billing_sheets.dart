import 'dart:async';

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
import 'package:app_nexus_service/features/customer/paypal_checkout_sheet.dart';

/// Shared payment recording sheet used by Customer (PayPal / Online Payment),
/// Retail (Store Counter), and Billing (Billing Office).
/// Invoices are always settled for the full remaining balance.
Future<void> showRecordPaymentSheet(
  BuildContext context, {
  required BillingAccountModel account,
  required String channel,
  required Color accentColor,
  VoidCallback? onSuccess,
}) {
  final isCustomerPortal = channel == 'CustomerPortal';
  final channelLabel = isCustomerPortal
      ? 'PayPal / Online Payment'
      : friendlyChannelLabel(channel);
  return showNexusBottomSheet<void>(
    context,
    title: isCustomerPortal ? 'Pay with PayPal' : 'Record Payment',
    subtitle:
        '${formatAccountId(account.accountId)} · $channelLabel · Due ${formatUsd(account.currentDue)}',
    child: _RecordPaymentForm(
      account: account,
      channel: channel,
      accentColor: accentColor,
      onSuccess: onSuccess,
    ),
  );
}

class _RecordPaymentForm extends StatefulWidget {
  const _RecordPaymentForm({
    required this.account,
    required this.channel,
    required this.accentColor,
    this.onSuccess,
  });

  final BillingAccountModel account;
  final String channel;
  final Color accentColor;
  final VoidCallback? onSuccess;

  @override
  State<_RecordPaymentForm> createState() => _RecordPaymentFormState();
}

class _RecordPaymentFormState extends State<_RecordPaymentForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _referenceController;
  late final TextEditingController _noteController;

  late String _method;
  bool _submitting = false;
  String? _submittingLabel;
  late String _operationId;

  bool get _isCustomerPortal => widget.channel == 'CustomerPortal';
  double get _dueAmount => roundUsd(widget.account.currentDue);

  @override
  void initState() {
    super.initState();
    _method = _isCustomerPortal ? 'PayPal' : 'Cash';
    _referenceController = TextEditingController();
    _noteController = TextEditingController(
      text: _isCustomerPortal
          ? 'PayPal online payment'
          : (widget.channel == 'RetailOutlet' ? '' : 'Counter settlement'),
    );
    _operationId = generateOperationId('PAY');
  }

  @override
  void dispose() {
    unawaited(_browser?.close());
    _referenceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _refreshOperationId() {
    _operationId = generateOperationId('PAY');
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

    final dueAmount = _dueAmount;
    if (!dueAmount.isFinite || dueAmount <= 0) {
      showNexusToast(
        context,
        'No remaining balance due on this invoice.',
        isError: true,
      );
      return;
    }

    if (_isCustomerPortal) {
      await _submitCustomerPayPal(controller);
      return;
    }
    final channelLabel = friendlyChannelLabel(widget.channel);
    final existingReceipts = widget.account.payments
        .map((p) => p.receiptCode)
        .toSet();

    setState(() {
      _submitting = true;
      _submittingLabel = 'Recording Payment...';
    });
    final note = _noteController.text.trim();
    final ref = _referenceController.text.trim();
    final effectiveNote = note.isEmpty && widget.channel == 'RetailOutlet'
        ? 'Counter settlement'
        : (note.isEmpty ? null : note);

    try {
      final BillingAccountModel updated;
      if (widget.channel == 'RetailOutlet') {
        updated = await controller.repository.recordRetailPayment(
          widget.account.accountId,
          invoiceId: widget.account.latestInvoiceId,
          amount: dueAmount,
          method: _method,
          reference: ref.isEmpty ? null : ref,
          note: effectiveNote,
          operationId: _operationId,
        );
      } else {
        updated = await controller.repository.recordBillingPayment(
          widget.account.accountId,
          invoiceId: widget.account.latestInvoiceId,
          amount: dueAmount,
          method: _method,
          reference: ref.isEmpty ? null : ref,
          note: effectiveNote,
          operationId: _operationId,
        );
      }

      final newReceipts = updated.payments
          .where((p) => !existingReceipts.contains(p.receiptCode))
          .toList();
      final receipt = newReceipts.isNotEmpty
          ? newReceipts.first.receiptCode
          : (updated.payments.isNotEmpty
                ? updated.payments.first.receiptCode
                : null);

      if (widget.onSuccess != null) {
        widget.onSuccess!.call();
      } else {
        controller.notifyDataChanged();
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      showNexusToast(
        context,
        receipt != null
            ? 'Recorded ${formatUsd(dueAmount)} · $receipt'
            : 'Recorded ${formatUsd(dueAmount)} via $channelLabel',
      );
    } on NexusApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submittingLabel = null;
      });
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _submittingLabel = null;
      });
      showNexusToast(context, 'Payment failed. Please retry.', isError: true);
    }
  }

  bool _waitingForBrowser = false;
  bool _loadingPending = false;
  String? _pendingOrderId;
  String? _pendingInvoiceNumber;
  String? _paymentKey;
  PayPalBrowserSession? _browser;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isCustomerPortal || _paymentKey != null) return;
    final controller = NexusScope.read(context);
    final user = controller.session;
    final bill = widget.account;
    final key =
        '${user.customerId}_${user.username}_${bill.accountId}_${bill.latestInvoiceId}';
    _paymentKey = key;
    _loadingPending = true;
    controller.pendingPayPal.read(key).then((id) {
      if (!mounted) return;
      setState(() {
        _pendingOrderId = id;
        _loadingPending = false;
      });
    });
  }

  Future<void> _submitCustomerPayPal(NexusSessionController controller) async {
    if (_loadingPending || _paymentKey == null) return;
    final key = _paymentKey!;
    final bill = widget.account;
    final session = controller.session;
    bool stillSignedIn() =>
        controller.session.username == session.username &&
        controller.session.customerId == session.customerId &&
        controller.role == NexusRole.customer;
    Future<void> forgetOrder() async {
      await controller.pendingPayPal.delete(key);
      _pendingOrderId = null;
      _pendingInvoiceNumber = null;
    }

    setState(() {
      _submitting = true;
      _submittingLabel = _pendingOrderId == null
          ? 'Opening PayPal...'
          : 'Checking payment...';
    });
    var confirming = false;
    try {
      if (_pendingOrderId == null) {
        final browser = PayPalBrowserSession();
        _browser = browser;
        try {
          await browser.bind();
          if (!mounted || !stillSignedIn()) return;
          final payPalOrder = await controller.repository.createPayPalOrder(
            bill.accountId,
            invoiceId: bill.latestInvoiceId,
            returnPort: browser.port,
          );
          if (!mounted || !stillSignedIn()) return;
          if (!validPayPalOrder(payPalOrder, bill)) {
            throw const NexusApiException(
              409,
              'The checkout details changed. Refresh your bills.',
            );
          }
          // Persist before leaving Nexus, including Android process recreation.
          await controller.pendingPayPal.write(key, payPalOrder.payPalOrderId);
          _pendingOrderId = payPalOrder.payPalOrderId;
          if (payPalOrder.invoiceNumber.trim().isNotEmpty) {
            _pendingInvoiceNumber = payPalOrder.invoiceNumber.trim();
          }
          if (!mounted || !stillSignedIn()) return;
          setState(() => _waitingForBrowser = true);
          final decision = await browser.launchCheckout(context, payPalOrder);
          if (decision == PayPalCallbackStatus.cancelled) {
            await forgetOrder();
            if (mounted) showNexusToast(context, 'PayPal checkout cancelled.');
            return;
          }
          if (decision != PayPalCallbackStatus.approved) {
            if (mounted) {
              showNexusToast(
                context,
                'Check the payment before starting another checkout.',
              );
            }
            return;
          }
        } finally {
          await browser.close();
          _browser = null;
          if (mounted) setState(() => _waitingForBrowser = false);
        }
      }
      if (!mounted || !stillSignedIn()) return;
      setState(() => _submittingLabel = 'Confirming payment...');
      confirming = true;
      final orderId = _pendingOrderId!;
      final capture = await controller.repository.capturePayPalOrder(
        bill.accountId,
        payPalOrderId: orderId,
        invoiceId: bill.latestInvoiceId,
      );
      if (capture.payPalOrderId != orderId ||
          capture.captureId.isEmpty ||
          capture.currency != 'USD' ||
          capture.amountPaid != roundUsd(bill.currentDue) ||
          capture.billing.accountId != bill.accountId ||
          (capture.billing.latestInvoiceId == bill.latestInvoiceId &&
              capture.billing.invoiceStatus != 'Paid')) {
        throw const NexusApiException(502, 'Unable to confirm your receipt.');
      }
      final receipt = capture.billing.payments
          .where((p) => !p.isReversed && p.reference == capture.captureId)
          .firstOrNull;
      final receiptInvoiceNumber =
          (_pendingInvoiceNumber != null && _pendingInvoiceNumber!.isNotEmpty)
              ? _pendingInvoiceNumber
              : (receipt != null && receipt.invoiceNumber.trim().isNotEmpty
                  ? receipt.invoiceNumber.trim()
                  : capture.billing.latestInvoiceNumber ??
                      bill.latestInvoiceNumber);
      await forgetOrder();
      if (!stillSignedIn()) return;
      controller.notifyDataChanged();
      if (!mounted) return;
      widget.onSuccess?.call();
      final root = Navigator.of(context, rootNavigator: true).context;
      Navigator.of(context).pop();
      if (root.mounted) {
        showPayPalReceiptSheet(
          root,
          capture: capture,
          accountId: bill.accountId,
          planName: bill.planName,
          receiptCode: receipt?.receiptCode,
          invoiceNumber: receiptInvoiceNumber,
        );
      }
    } catch (error) {
      if (!stillSignedIn()) return;
      final status = error is NexusApiException ? error.statusCode : 0;
      // The API rejects an unapproved or missing order before capture.
      // Keep the same ID for timeouts and ambiguous gateway/ledger errors.
      final reversed =
          error is NexusApiException &&
          status == 409 &&
          error.message.contains('was reversed');
      if (confirming && (status == 400 || status == 404 || reversed)) {
        await forgetOrder();
      }
      controller.notifyDataChanged();
      if (!mounted) return;
      if (confirming || status == 409) {
        try {
          final accounts = await controller.repository.listCustomerBilling();
          final latest = accounts
              .where((a) => a.accountId == bill.accountId)
              .firstOrNull;
          if (latest != null &&
              (latest.latestInvoiceId != bill.latestInvoiceId ||
                  !latest.isPayable)) {
            if (latest.latestInvoiceId == bill.latestInvoiceId &&
                latest.invoiceStatus == 'Paid') {
              await forgetOrder();
            }
            if (!mounted || !stillSignedIn()) return;
            Navigator.of(context).pop();
            showNexusToast(
              context,
              'Bill updated. Check payment history for your receipt.',
            );
            return;
          }
        } catch (_) {
          // Leave the confirmation available when refresh is also offline.
        }
      }
      if (!mounted || !stillSignedIn()) return;
      final message = status == 503 && !confirming
          ? 'PayPal is unavailable. No payment was submitted. Try again later.'
          : _pendingOrderId != null
          ? 'Payment not confirmed yet. Retry confirmation for this order.'
          : error is NexusApiException
          ? error.message
          : 'Unable to open PayPal. Please try again.';
      showNexusToast(context, message, isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
          _submittingLabel = null;
        });
      }
    }
  }

  String _paymentButtonLabel(bool hasValidAmount) {
    if (_submitting) return _submittingLabel ?? 'Processing payment...';
    if (!hasValidAmount) return 'Confirm Payment';
    if (!_isCustomerPortal) return 'Confirm ${formatUsd(_dueAmount)} Payment';
    if (_loadingPending) return 'Checking payment...';
    if (_pendingOrderId != null) return 'Retry Confirmation';
    return 'Continue to PayPal (${formatUsd(_dueAmount)})';
  }

  Widget _buildMethodChip(String method, Color readableAccent) {
    final selected = _method == method;
    return ChoiceChip(
      label: SizedBox(
        width: double.infinity,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(friendlyMethodLabel(method)),
          ),
        ),
      ),
      selected: selected,
      showCheckmark: false,
      backgroundColor: NexusColors.surface,
      selectedColor: widget.accentColor.withValues(alpha: 0.14),
      shape: const StadiumBorder(),
      side: BorderSide(
        color: selected
            ? widget.accentColor.withValues(alpha: 0.45)
            : NexusColors.borderSubtle,
        width: selected ? 1.2 : 0.8,
      ),
      labelStyle: NexusTextStyles.caption(
        color: selected ? readableAccent : NexusColors.textPrimary,
      ).copyWith(fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
      onSelected: _submitting
          ? null
          : (_) {
              HapticFeedback.selectionClick();
              setState(() {
                _method = method;
                _refreshOperationId();
              });
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dueAmount = _dueAmount;
    final hasValidAmount = dueAmount.isFinite && dueAmount > 0;
    final readableAccent = NexusColors.readableAccent(widget.accentColor);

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
                  if (_isCustomerPortal) ...[
                    if (widget.account.latestInvoiceNumber != null &&
                        widget.account.latestInvoiceNumber!.trim().isNotEmpty)
                      _AmountRow(
                        'Invoice #',
                        widget.account.latestInvoiceNumber!.trim(),
                      ),
                    _AmountRow(
                      'Service Plan',
                      widget.account.planName,
                      mono: false,
                    ),
                    const Divider(height: 16),
                  ],
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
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
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    CupertinoIcons.lock_fill,
                                    size: 12,
                                    color: NexusColors.textTertiary,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      'Amount Due (Full Balance)',
                                      style: NexusTextStyles.caption(
                                        color: NexusColors.textSecondary,
                                      ).copyWith(fontWeight: FontWeight.w600),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Invoices are settled in full',
                                style: NexusTextStyles.caption(
                                  color: NexusColors.textTertiary,
                                ).copyWith(fontSize: 11.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          formatUsd(dueAmount),
                          style: NexusTextStyles.monoCode(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: NexusColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_isCustomerPortal) ...[
                    const SizedBox(height: 12),
                    Text('Payment Method', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: widget.accentColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: widget.accentColor.withValues(alpha: 0.25),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            CupertinoIcons.creditcard_fill,
                            size: 16,
                            color: readableAccent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'PayPal / Online Payment',
                                  style: NexusTextStyles.bodyMedium(
                                    color: readableAccent,
                                  ).copyWith(fontWeight: FontWeight.w600),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _waitingForBrowser
                                      ? 'Approve in your browser, then return to Nexus.'
                                      : _pendingOrderId != null
                                      ? 'Check your previous payment without starting a new order.'
                                      : 'Approve securely in PayPal Sandbox checkout',
                                  style: NexusTextStyles.caption(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    Text('Payment Method', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _buildMethodChip('Cash', readableAccent),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildMethodChip(
                                'BankTransfer',
                                readableAccent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: _buildMethodChip('Card', readableAccent),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildMethodChip('Cheque', readableAccent),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Reference (Optional)',
                      style: NexusTextStyles.caption(),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _referenceController,
                      enabled: !_submitting,
                      maxLength: 100,
                      textInputAction: TextInputAction.next,
                      style: NexusTextStyles.monoCode(fontSize: 13.5),
                      decoration: const InputDecoration(
                        hintText: 'POS / Bank slip reference',
                        counterText: '',
                      ),
                      onChanged: (_) => _refreshOperationId(),
                    ),
                    const SizedBox(height: 12),
                    Text('Payment Note', style: NexusTextStyles.caption()),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _noteController,
                      enabled: !_submitting,
                      maxLength: 250,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        hintText: 'Reference or note',
                        counterText: '',
                      ),
                      onChanged: (_) => _refreshOperationId(),
                      onFieldSubmitted: (_) => _submit(),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_waitingForBrowser) ...[
              NexusPrimaryButton(
                label: 'Check payment',
                color: widget.accentColor,
                onPressed: () =>
                    _browser?.finish(PayPalCallbackStatus.approved),
              ),
              TextButton(
                onPressed: () =>
                    _browser?.finish(PayPalCallbackStatus.cancelled),
                child: const Text('Cancel checkout'),
              ),
            ] else
              NexusPrimaryButton(
                label: _paymentButtonLabel(hasValidAmount),
                color: widget.accentColor,
                icon: _isCustomerPortal
                    ? CupertinoIcons.creditcard_fill
                    : CupertinoIcons.checkmark_shield_fill,
                isLoading: _submitting,
                onPressed: (_submitting || _loadingPending || !hasValidAmount)
                    ? null
                    : _submit,
              ),
          ],
        ),
      ),
    );
  }
}

/// Shows ONLY the Current Cycle Invoice breakdown when tapping an account card.
Future<void> showCurrentInvoiceSheet(
  BuildContext context,
  BillingAccountModel account, {
  String? paymentChannel,
  Color accentColor = NexusColors.publicAccent,
  bool canReverse = false,
  VoidCallback? onPaymentSuccess,
  VoidCallback? onReversed,
}) {
  final currentInv = account.invoices.isNotEmpty
      ? account.invoices.first
      : null;
  final canPay =
      paymentChannel != null && currentInv != null && account.isPayable;

  final isStaffChannel =
      paymentChannel == 'RetailOutlet' || paymentChannel == 'CityOffice';

  final effectiveDiscountAmount = currentInv != null &&
          currentInv.discountAmount > 0
      ? currentInv.discountAmount
      : account.discountAmount;
  final effectiveDiscountPercent = currentInv != null &&
          currentInv.discountPercent > 0
      ? currentInv.discountPercent
      : account.discountPercent;
  final showDiscount =
      effectiveDiscountAmount > 0 || effectiveDiscountPercent > 0;

  final localMins = currentInv != null && currentInv.localMinutes > 0
      ? currentInv.localMinutes
      : account.localMinutes;
  final stdMins = currentInv != null && currentInv.stdMinutes > 0
      ? currentInv.stdMinutes
      : account.stdMinutes;
  final mobileMins = currentInv != null && currentInv.mobileMinutes > 0
      ? currentInv.mobileMinutes
      : account.mobileMinutes;
  final hasCallMinutes = account.type == ServiceType.landline &&
      (localMins > 0 || stdMins > 0 || mobileMins > 0);

  return showNexusBottomSheet<void>(
    context,
    title: currentInv != null ? 'Current Invoice' : account.customerName,
    subtitle:
        '${account.customerName} · ${formatAccountId(account.accountId)} · ${account.planName}',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (currentInv == null)
          BentoEmptyCard(
            icon: CupertinoIcons.doc_plaintext,
            iconColor: account.connectionStatus == 'PermanentlyInactive'
                ? NexusColors.dangerText
                : NexusColors.readableAccent(accentColor),
            iconBackground: account.connectionStatus == 'PermanentlyInactive'
                ? NexusColors.dangerBg
                : accentColor.withValues(alpha: 0.12),
            title: account.connectionStatus == 'PermanentlyInactive'
                ? 'Service Terminated'
                : 'No Invoice Published',
            subtitle: account.connectionStatus == 'PermanentlyInactive'
                ? 'This connection has been permanently closed with no pending invoice.'
                : 'No invoice has been published for this cycle yet.',
          )
        else
          BentoCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BentoHeaderRow(
                  badges: [
                    Text(
                      currentInv.invoiceNumber,
                      style: NexusTextStyles.monoCode(),
                    ),
                  ],
                  trailing: StatusPill.forStatus(currentInv.status),
                ),
                const SizedBox(height: 4),
                Text(currentInv.periodLabel, style: NexusTextStyles.caption()),
                if ((currentInv.dueDate ?? account.dueDate) != null &&
                    (currentInv.dueDate ?? account.dueDate)!
                        .trim()
                        .isNotEmpty &&
                    (currentInv.dueDate ?? account.dueDate)!.trim() != '—') ...[
                  const SizedBox(height: 4),
                  _AmountRow(
                    'Due Date',
                    formatShortDate(currentInv.dueDate ?? account.dueDate),
                    bold: currentInv.dueAmount > 0,
                  ),
                ],
                if (currentInv.status == 'Paid' &&
                    (currentInv.paidAt ?? account.lastPaymentTimestamp) !=
                        null) ...[
                  const SizedBox(height: 4),
                  _AmountRow(
                    'Paid On',
                    formatShortDate(
                      currentInv.paidAt ?? account.lastPaymentTimestamp,
                    ),
                  ),
                ],
                if (currentInv.status == 'Paid' &&
                    account.connectionStatus == 'Active' &&
                    currentInv.billingPeriodEndIso != null &&
                    currentInv.billingPeriodEndIso!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  _AmountRow(
                    'Next Billing Cycle',
                    formatShortDate(currentInv.billingPeriodEndIso),
                  ),
                ],
                const Divider(height: 20),
                _AmountRow('Rental', formatUsd(currentInv.rentalAmount)),
                _AmountRow('Call Usage', formatUsd(currentInv.callUsageAmount)),
                if (hasCallMinutes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      [
                        if (localMins > 0) 'Local: ${localMins}m',
                        if (stdMins > 0) 'STD: ${stdMins}m',
                        if (mobileMins > 0) 'Mobile: ${mobileMins}m',
                      ].join(' · '),
                      style: NexusTextStyles.caption(
                        color: NexusColors.textTertiary,
                      ),
                    ),
                  ),
                _AmountRow('Equipment Fee', formatUsd(currentInv.equipmentFee)),
                if (showDiscount)
                  _AmountRow(
                    'Recorded Discount',
                    effectiveDiscountPercent > 0
                        ? '$effectiveDiscountPercent% (-${formatUsd(effectiveDiscountAmount)})'
                        : '-${formatUsd(effectiveDiscountAmount)}',
                  ),
                _AmountRow(
                  'Service Tax (12.24%)',
                  formatUsd(currentInv.taxAmount),
                ),
                _AmountRow(
                  'Previous Due',
                  formatUsd(currentInv.previousDueBalance),
                ),
                const Divider(height: 18),
                _AmountRow(
                  'Total Amount',
                  formatUsd(currentInv.totalAmount),
                  bold: true,
                ),
                _AmountRow('Paid', formatUsd(currentInv.paidAmount)),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: currentInv.dueAmount > 0
                        ? NexusColors.dangerBg.withValues(alpha: 0.65)
                        : NexusColors.successBg.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Due Balance',
                          style: NexusTextStyles.bodyMedium(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatUsd(currentInv.dueAmount),
                        style: NexusTextStyles.monoCode(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: currentInv.dueAmount > 0
                              ? NexusColors.dangerText
                              : NexusColors.successText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        _AccountDepositSummaryCard(account: account),
        const SizedBox(height: 14),
        Row(
          children: [
            if (canPay) ...[
              Expanded(
                child: NexusPrimaryButton(
                  label: isStaffChannel
                      ? 'Record ${formatUsd(account.currentDue)}'
                      : 'Pay ${formatUsd(account.currentDue)}',
                  compact: true,
                  color: accentColor,
                  icon: CupertinoIcons.creditcard_fill,
                  onPressed: () {
                    Navigator.of(context, rootNavigator: true).pop();
                    showRecordPaymentSheet(
                      context,
                      account: account,
                      channel: paymentChannel,
                      accentColor: accentColor,
                      onSuccess: onPaymentSuccess,
                    );
                  },
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: NexusSecondaryButton(
                label: 'View History',
                compact: true,
                icon: CupertinoIcons.clock,
                onPressed: () {
                  Navigator.of(context, rootNavigator: true).pop();
                  showAccountHistorySheet(
                    context,
                    account,
                    canReverse: canReverse,
                    onReversed: onReversed,
                  );
                },
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Shows Prior Cycles & All Payment Transactions separately from the current bill breakdown.
Future<void> showAccountHistorySheet(
  BuildContext context,
  BillingAccountModel account, {
  bool canReverse = false,
  VoidCallback? onReversed,
}) {
  final priorInvoices = account.invoices.length > 1
      ? account.invoices.sublist(1)
      : const <InvoiceModel>[];
  final latestInvoiceNotRolledOver = account.invoices.isEmpty ||
      account.invoices.first.status != 'RolledOver';

  return showNexusBottomSheet<void>(
    context,
    title: 'Billing History',
    subtitle: '${formatAccountId(account.accountId)} · ${account.customerName}',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'PAYMENT TRANSACTIONS (${account.payments.length})',
            style: NexusTextStyles.eyebrow(),
          ),
        ),
        if (account.payments.isEmpty)
          const BentoEmptyCard(
            icon: CupertinoIcons.creditcard,
            iconColor: NexusColors.billingAccent,
            iconBackground: NexusColors.neutralPurpleBg,
            title: 'No Payments Yet',
            subtitle: 'No payments recorded for this account yet.',
          )
        else
          BentoCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < account.payments.length; i++) ...[
                  Builder(
                    builder: (rowCtx) {
                      final pay = account.payments[i];
                      final isEligibleForReversal = canReverse &&
                          !pay.isReversed &&
                          pay.id != null &&
                          pay.channel != 'LegacyBilling' &&
                          pay.invoiceNumber == account.latestInvoiceNumber &&
                          latestInvoiceNotRolledOver;
                      return _PaymentHistoryRow(
                        pay: pay,
                        onReverse: isEligibleForReversal
                            ? () {
                                final rootContext = Navigator.of(
                                  rowCtx,
                                  rootNavigator: true,
                                ).context;
                                Navigator.of(
                                  rowCtx,
                                  rootNavigator: true,
                                ).pop();
                                _showReversePaymentSheet(
                                  rootContext,
                                  pay: pay,
                                  onReversed: onReversed,
                                );
                              }
                            : null,
                      );
                    },
                  ),
                  if (i != account.payments.length - 1)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                ],
              ],
            ),
          ),
        const SizedBox(height: 12),
        _AccountDepositSummaryCard(account: account),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'PAST INVOICE CYCLES (${priorInvoices.length})',
            style: NexusTextStyles.eyebrow(),
          ),
        ),
        if (priorInvoices.isEmpty)
          const BentoEmptyCard(
            icon: CupertinoIcons.doc_text,
            iconColor: NexusColors.publicAccent,
            iconBackground: NexusColors.broadbandBg,
            title: 'No Prior Cycles',
            subtitle: 'No prior closed or rolled-over cycles yet.',
          )
        else
          BentoCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < priorInvoices.length; i++) ...[
                  _PriorInvoiceRow(inv: priorInvoices[i]),
                  if (i != priorInvoices.length - 1)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                ],
              ],
            ),
          ),
      ],
    ),
  );
}

Future<void> _showReversePaymentSheet(
  BuildContext context, {
  required PaymentRecordModel pay,
  VoidCallback? onReversed,
}) {
  return showNexusBottomSheet<void>(
    context,
    title: 'Reverse Payment',
    subtitle: '${pay.receiptCode} · ${formatUsd(pay.amount)}',
    child: _ReversePaymentForm(pay: pay, onReversed: onReversed),
  );
}

class _ReversePaymentForm extends StatefulWidget {
  const _ReversePaymentForm({required this.pay, this.onReversed});

  final PaymentRecordModel pay;
  final VoidCallback? onReversed;

  @override
  State<_ReversePaymentForm> createState() => _ReversePaymentFormState();
}

class _ReversePaymentFormState extends State<_ReversePaymentForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _reasonController;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _reasonController = TextEditingController();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final paymentId = widget.pay.id;
    if (paymentId == null) return;
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated) {
      showNexusToast(context, 'Sign in to continue.', isError: true);
      return;
    }

    final reason = _reasonController.text.trim();
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    setState(() => _submitting = true);
    try {
      await controller.repository.reversePayment(paymentId, reason: reason);
      controller.notifyDataChanged();
      widget.onReversed?.call();
      if (!mounted) return;
      Navigator.of(context).pop();
      showNexusToast(
        context,
        'Reversed ${widget.pay.receiptCode} (${formatUsd(widget.pay.amount)}).',
        rootOverlay: rootOverlay,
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
        'Unable to reverse payment. Please retry.',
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
              backgroundColor: NexusColors.dangerBg.withValues(alpha: 0.65),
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
                    child: Text(
                      'Reversing this payment keeps the original record for audit and restores ${formatUsd(widget.pay.amount)} back to invoice balance due.',
                      style: NexusTextStyles.caption(
                        color: NexusColors.dangerText,
                      ).copyWith(fontWeight: FontWeight.w500),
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
                    'Reversal Reason (Required)',
                    style: NexusTextStyles.caption(),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _reasonController,
                    enabled: !_submitting,
                    maxLines: 3,
                    maxLength: 250,
                    textInputAction: TextInputAction.done,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter a reason for reversing this payment.';
                      }
                      return null;
                    },
                    decoration: const InputDecoration(
                      hintText:
                          'e.g., Duplicate entry, bounced cheque, incorrect amount...',
                      counterText: '',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting ? 'Reversing...' : 'Confirm Reversal',
              icon: CupertinoIcons.arrow_uturn_left_circle_fill,
              color: NexusColors.dangerText,
              isLoading: _submitting,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountDepositSummaryCard extends StatelessWidget {
  const _AccountDepositSummaryCard({required this.account});

  final BillingAccountModel account;

  @override
  Widget build(BuildContext context) {
    final useRefundAmount =
        account.refundStatus != 'None' && account.refundAmount > 0;
    final displayedDepositAmount =
        useRefundAmount ? account.refundAmount : account.depositHeld;
    final showDepositRow = account.depositHeld > 0 ||
        account.refundAmount > 0 ||
        account.refundStatus != 'None';
    final hasRefundedAt = useRefundAmount &&
        account.refundedAt != null &&
        account.refundedAt!.trim().isNotEmpty &&
        account.refundedAt!.trim() != '—';

    return BentoCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CopyableCodeBadge(
                rawCode: account.accountId,
                displayCode: formatAccountId(account.accountId),
                label: 'Account',
              ),
              if (account.orderCode.trim().isNotEmpty)
                CopyableCodeBadge(
                  rawCode: account.orderCode.trim(),
                  label: 'Order',
                ),
              StatusPill.forStatus(account.connectionStatus),
            ],
          ),
          if (showDepositRow) ...[
            const SizedBox(height: 8),
            _AmountRow(
              'Security Deposit (${friendlyRefundStatusLabel(account.refundStatus)})',
              formatUsd(displayedDepositAmount),
            ),
            if (hasRefundedAt)
              _AmountRow(
                'Refunded On',
                formatLocalTimestamp(account.refundedAt),
              ),
          ],
        ],
      ),
    );
  }
}

class _PaymentHistoryRow extends StatelessWidget {
  const _PaymentHistoryRow({required this.pay, this.onReverse});

  final PaymentRecordModel pay;
  final VoidCallback? onReverse;

  @override
  Widget build(BuildContext context) {
    final ref = pay.reference?.trim() ?? '';
    final isPayPalRef = pay.method == 'PayPal' ||
        pay.channel == 'CustomerPortal' ||
        ref.startsWith('PP-');
    final refText =
        ref.isEmpty ? null : (isPayPalRef ? 'Txn: $ref' : 'Ref: $ref');
    final actor = pay.actor.trim();

    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  pay.receiptCode,
                  style: NexusTextStyles.monoCode(),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatUsd(pay.amount),
                style: NexusTextStyles.monoCode(
                  fontWeight: FontWeight.w600,
                  color: pay.isReversed
                      ? NexusColors.dangerText
                      : NexusColors.successText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${friendlyChannelLabel(pay.channel)}'
            '${pay.method.trim().isNotEmpty ? ' · ${friendlyMethodLabel(pay.method)}' : ''}'
            ' · ${pay.invoiceNumber} · ${formatLocalTimestamp(pay.paidAt)}',
            style: NexusTextStyles.caption(),
          ),
          if (refText != null || actor.isNotEmpty) ...[
            const SizedBox(height: 3),
            Wrap(
              spacing: 8,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (refText != null)
                  Text(
                    refText,
                    style: NexusTextStyles.monoCode(
                      fontSize: 11.5,
                      color: NexusColors.textSecondary,
                    ),
                  ),
                if (actor.isNotEmpty)
                  Text(
                    'By $actor',
                    style: NexusTextStyles.caption(
                      color: NexusColors.textTertiary,
                    ),
                  ),
              ],
            ),
          ],
          if (pay.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(pay.note, style: NexusTextStyles.body()),
          ],
          if (pay.isReversed) ...[
            const SizedBox(height: 6),
            StatusPill.forStatus('Reversed'),
            if (pay.reversalReason != null &&
                pay.reversalReason!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                pay.reversalReason!,
                style: NexusTextStyles.caption(
                  color: NexusColors.textSecondary,
                ),
              ),
            ],
          ] else if (onReverse != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onReverse,
                style: TextButton.styleFrom(
                  foregroundColor: NexusColors.dangerText,
                  backgroundColor: NexusColors.dangerBg.withValues(alpha: 0.6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: const Size(48, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(
                  CupertinoIcons.arrow_uturn_left_circle,
                  size: 14,
                ),
                label: Text(
                  'Reverse',
                  style: NexusTextStyles.caption(color: NexusColors.dangerText)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PriorInvoiceRow extends StatelessWidget {
  const _PriorInvoiceRow({required this.inv});

  final InvoiceModel inv;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              Text(inv.invoiceNumber, style: NexusTextStyles.monoCode()),
            ],
            trailing: StatusPill.forStatus(inv.status),
          ),
          const SizedBox(height: 4),
          Text(inv.periodLabel, style: NexusTextStyles.caption()),
          const Divider(height: 16),
          _AmountRow('Total Amount', formatUsd(inv.totalAmount)),
          _AmountRow('Paid', formatUsd(inv.paidAmount)),
          _AmountRow('Due', formatUsd(inv.dueAmount), bold: inv.dueAmount > 0),
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow(
    this.label,
    this.value, {
    this.bold = false,
    this.mono = true,
  });

  final String label;
  final String value;
  final bool bold;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final isZero = !bold && value == r'$0.00';
    final valColor = isZero
        ? NexusColors.textTertiary
        : NexusColors.textPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.5),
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
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: mono
                  ? NexusTextStyles.monoCode(
                      fontSize: bold ? 13.5 : 12.5,
                      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                      color: valColor,
                    )
                  : NexusTextStyles.bodyMedium(color: valColor).copyWith(
                      fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
