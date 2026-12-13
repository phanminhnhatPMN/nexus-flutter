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

/// Shared payment recording sheet used by Customer (Online Payment), Retail (Store Counter),
/// and Billing (Billing Office).
Future<void> showRecordPaymentSheet(
  BuildContext context, {
  required BillingAccountModel account,
  required String channel,
  required Color accentColor,
  VoidCallback? onSuccess,
}) {
  final channelLabel = friendlyChannelLabel(channel);
  return showNexusBottomSheet<void>(
    context,
    title: 'Record Payment',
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
  late final TextEditingController _amountController;
  late final TextEditingController _referenceController;
  late final TextEditingController _noteController;

  bool _fullBalance = true;
  late String _method;
  bool _submitting = false;
  late String _operationId;

  @override
  void initState() {
    super.initState();
    _method = widget.channel == 'CustomerPortal' ? 'Card' : 'Cash';
    _amountController = TextEditingController(
      text: widget.account.currentDue.toStringAsFixed(2),
    );
    _referenceController = TextEditingController();
    _noteController = TextEditingController(
      text: widget.channel == 'CustomerPortal'
          ? 'Online payment'
          : 'Counter settlement',
    );
    _operationId = generateOperationId('PAY');
  }

  @override
  void dispose() {
    _amountController.dispose();
    _referenceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _refreshOperationId() {
    _operationId = generateOperationId('PAY');
  }

  bool _hasAtMostTwoDecimals(double value) =>
      value.isFinite && ((value * 100) - (value * 100).round()).abs() < 1e-6;

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated) {
      showNexusToast(context, 'Sign in to continue.', isError: true);
      return;
    }

    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || !amount.isFinite || amount <= 0) {
      showNexusToast(
        context,
        'Enter a valid positive payment amount.',
        isError: true,
      );
      return;
    }
    if (!_hasAtMostTwoDecimals(amount)) {
      showNexusToast(
        context,
        'Amount can have at most 2 decimal places.',
        isError: true,
      );
      return;
    }
    if (amount > widget.account.currentDue) {
      showNexusToast(
        context,
        'Amount exceeds due balance (${formatUsd(widget.account.currentDue)}).',
        isError: true,
      );
      return;
    }

    final channelLabel = friendlyChannelLabel(widget.channel);
    setState(() => _submitting = true);
    final note = _noteController.text.trim();
    final ref = _referenceController.text.trim();
    final existingReceipts =
        widget.account.payments.map((p) => p.receiptCode).toSet();

    try {
      final BillingAccountModel updated;
      if (widget.channel == 'CustomerPortal') {
        updated = await controller.repository.payCustomerInvoice(
          widget.account.accountId,
          invoiceId: widget.account.latestInvoiceId,
          amount: _fullBalance ? null : amount,
          note: note.isEmpty ? null : note,
          operationId: _operationId,
        );
      } else if (widget.channel == 'RetailOutlet') {
        updated = await controller.repository.recordRetailPayment(
          widget.account.accountId,
          invoiceId: widget.account.latestInvoiceId,
          amount: _fullBalance ? null : amount,
          method: _method,
          reference: ref.isEmpty ? null : ref,
          note: note.isEmpty ? null : note,
          operationId: _operationId,
        );
      } else {
        updated = await controller.repository.recordBillingPayment(
          widget.account.accountId,
          invoiceId: widget.account.latestInvoiceId,
          amount: _fullBalance ? null : amount,
          method: _method,
          reference: ref.isEmpty ? null : ref,
          note: note.isEmpty ? null : note,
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
            ? 'Recorded ${formatUsd(amount)} · $receipt'
            : 'Recorded ${formatUsd(amount)} via $channelLabel',
      );
    } on NexusApiException catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(context, 'Payment failed. Please retry.', isError: true);
    }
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
      ).copyWith(
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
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
    final parsedPreview = double.tryParse(_amountController.text.trim());
    final hasValidAmount =
        parsedPreview != null && parsedPreview.isFinite && parsedPreview > 0;
    final readableAccent = NexusColors.readableAccent(widget.accentColor);

    return PopScope(
      canPop: !_submitting,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NexusSegmentedPill<bool>(
              values: const [true, false],
              selected: _fullBalance,
              accentColor: widget.accentColor,
              labelBuilder: (isFull) =>
                  isFull ? 'Full Balance' : 'Partial Amount',
              onChanged: (val) {
                if (_submitting) return;
                setState(() {
                  _fullBalance = val;
                  if (val) {
                    _amountController.text =
                        widget.account.currentDue.toStringAsFixed(2);
                  }
                  _refreshOperationId();
                });
              },
            ),
            const SizedBox(height: 14),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Amount (USD)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _amountController,
                    enabled: !_fullBalance && !_submitting,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    textInputAction: widget.channel != 'CustomerPortal'
                        ? TextInputAction.next
                        : TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    style: NexusTextStyles.monoCode(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: NexusColors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      hintText: '0.00',
                      prefixText: '\$ ',
                      prefixStyle: NexusTextStyles.monoCode(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: NexusColors.textSecondary,
                      ),
                      suffixIcon: _fullBalance
                          ? const Icon(
                              CupertinoIcons.lock_fill,
                              size: 14,
                              color: NexusColors.textTertiary,
                            )
                          : null,
                    ),
                    validator: (v) {
                      final parsed = double.tryParse((v ?? '').trim());
                      if (parsed == null || !parsed.isFinite || parsed <= 0) {
                        return 'Enter a valid positive payment amount';
                      }
                      if (!_hasAtMostTwoDecimals(parsed)) {
                        return 'Use at most 2 decimal places';
                      }
                      if (parsed > widget.account.currentDue) {
                        return 'Exceeds due balance (${formatUsd(widget.account.currentDue)})';
                      }
                      return null;
                    },
                    onChanged: (_) {
                      setState(_refreshOperationId);
                    },
                  ),
                  if (widget.channel != 'CustomerPortal') ...[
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
                                  'BankTransfer', readableAccent),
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
                  ],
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
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting
                  ? 'Recording Payment...'
                  : hasValidAmount
                      ? 'Confirm ${formatUsd(parsedPreview)} Payment'
                      : 'Confirm Payment',
              color: widget.accentColor,
              icon: CupertinoIcons.checkmark_shield_fill,
              isLoading: _submitting,
              onPressed: (_submitting || !hasValidAmount) ? null : _submit,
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
  VoidCallback? onPaymentSuccess,
}) {
  final currentInv =
      account.invoices.isNotEmpty ? account.invoices.first : null;
  final canPay = paymentChannel != null && currentInv != null && account.isPayable;

  final isStaffChannel =
      paymentChannel == 'RetailOutlet' || paymentChannel == 'CityOffice';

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
            iconColor: NexusColors.readableAccent(accentColor),
            iconBackground: accentColor.withValues(alpha: 0.12),
            title: 'No Invoice Published',
            subtitle: 'No invoice has been published for this cycle yet.',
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
                const Divider(height: 20),
                _AmountRow('Rental', formatUsd(currentInv.rentalAmount)),
                _AmountRow('Call Usage', formatUsd(currentInv.callUsageAmount)),
                _AmountRow(
                  'Equipment Fee',
                  formatUsd(currentInv.equipmentFee),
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
                  showAccountHistorySheet(context, account);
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
  BillingAccountModel account,
) {
  final priorInvoices = account.invoices.length > 1
      ? account.invoices.sublist(1)
      : const <InvoiceModel>[];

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
                  _PaymentHistoryRow(pay: account.payments[i]),
                  if (i != account.payments.length - 1)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                ],
              ],
            ),
          ),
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

class _PaymentHistoryRow extends StatelessWidget {
  const _PaymentHistoryRow({required this.pay});

  final PaymentRecordModel pay;

  @override
  Widget build(BuildContext context) {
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
            '${friendlyChannelLabel(pay.channel)} · ${pay.invoiceNumber} · ${formatLocalTimestamp(pay.paidAt)}',
            style: NexusTextStyles.caption(),
          ),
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
              Text(
                inv.invoiceNumber,
                style: NexusTextStyles.monoCode(),
              ),
            ],
            trailing: StatusPill.forStatus(inv.status),
          ),
          const SizedBox(height: 4),
          Text(inv.periodLabel, style: NexusTextStyles.caption()),
          const Divider(height: 16),
          _AmountRow('Total Amount', formatUsd(inv.totalAmount)),
          _AmountRow('Paid', formatUsd(inv.paidAmount)),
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
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final isZero = !bold && value == r'$0.00';
    final valColor =
        isZero ? NexusColors.textTertiary : NexusColors.textPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style:
                  bold ? NexusTextStyles.bodyMedium() : NexusTextStyles.caption(),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: NexusTextStyles.monoCode(
              fontSize: bold ? 13.5 : 12.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: valColor,
            ),
          ),
        ],
      ),
    );
  }
}
