import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/activity_ring.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/billing_sheets.dart';

/// Billing Department Accounts, Cycle Invoice Generator (12.24% tax), & Billing Office Payments.
class BillingAccountsScreen extends StatefulWidget {
  const BillingAccountsScreen({super.key});

  @override
  State<BillingAccountsScreen> createState() => _BillingAccountsScreenState();
}

class _BillingAccountsScreenState extends State<BillingAccountsScreen> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  String _statusFilter = 'ALL';
  String _query = '';
  bool _loading = false;
  bool _hasLoaded = false;
  String? _error;
  int _loadSeq = 0;

  bool _initialized = false;
  int _lastDataVersion = -1;
  String? _lastUsername;

  List<BillingAccountModel> _accounts = const [];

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
            _accounts = const [];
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

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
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
      final list = await repo.listBillingAccounts(
        query: _query.trim().isEmpty ? null : _query.trim(),
        status: _statusFilter == 'ALL' ? null : _statusFilter,
      );
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _accounts = list;
        _loading = false;
        _hasLoaded = true;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      final msg = e is NexusApiException
          ? e.message
          : 'Could not load billing accounts. Please try again.';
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

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), _load);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: NexusColors.billingAccent,
      onRefresh: _load,
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Accounts',
            subtitle: 'Cycle Invoices & Payments',
            role: NexusRole.billing,
          ),
          BentoCard(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: TextField(
              controller: _searchCtrl,
              maxLength: 120,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              onSubmitted: (_) {
                _debounce?.cancel();
                _load();
              },
              decoration: InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: 'Search account ID or customer...',
                prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(CupertinoIcons.clear_circled_solid,
                            size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                          _debounce?.cancel();
                          _load();
                        },
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 10),
          NexusSegmentedPill<String>(
            values: const [
              'ALL',
              'Unpaid',
              'NotBilled',
              'Paid',
            ],
            selected: _statusFilter,
            accentColor: NexusColors.billingAccent,
            labelBuilder: (s) => switch (s) {
              'NotBilled' => 'Not Billed',
              'ALL' => 'All',
              _ => s,
            },
            onChanged: (s) {
              if (s == _statusFilter) return;
              setState(() {
                _statusFilter = s;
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
              title: 'Could not load billing accounts',
              message: _error!,
              onRetry: _load,
            )
          else if (_accounts.isEmpty)
            BentoEmptyCard(
              icon: CupertinoIcons.doc_text_search,
              iconColor: NexusColors.neutralPurpleText,
              iconBackground: NexusColors.neutralPurpleBg,
              title: 'No matching accounts',
              subtitle: 'No billing accounts match the current filter.',
              action: (_query.trim().isNotEmpty || _statusFilter != 'ALL')
                  ? NexusSecondaryButton(
                      label: 'Clear Filters',
                      compact: true,
                      onPressed: () {
                        _searchCtrl.clear();
                        _debounce?.cancel();
                        setState(() {
                          _query = '';
                          _statusFilter = 'ALL';
                        });
                        _load();
                      },
                    )
                  : null,
            )
          else
            for (final acc in _accounts) ...[
              BentoCard(
                onTap: () => showCurrentInvoiceSheet(
                  context,
                  acc,
                  paymentChannel: 'CityOffice',
                  accentColor: NexusColors.billingAccent,
                  canReverse: true,
                  onPaymentSuccess: _onMutated,
                  onReversed: _onMutated,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BentoHeaderRow(
                      badges: [
                        ServiceTypeBadge(type: acc.type),
                        StatusPill.forStatus(acc.invoiceStatus),
                        if (acc.isOverdue) StatusPill.forStatus('Overdue'),
                        if (acc.connectionStatus != 'Active')
                          StatusPill.forStatus(acc.connectionStatus),
                      ],
                      trailing: const BentoChevronCircle(),
                    ),
                    const SizedBox(height: 10),
                    Text(acc.customerName,
                        style: NexusTextStyles.sectionTitle()),
                    const SizedBox(height: 2),
                    Text(
                      '${acc.planName} · ${formatLineCount(acc.connectionCount)}',
                      style: NexusTextStyles.caption(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        CopyableCodeBadge(
                          rawCode: acc.accountId,
                          displayCode: formatAccountId(acc.accountId),
                        ),
                        if (acc.dueDate != null &&
                            acc.dueDate!.trim().isNotEmpty &&
                            acc.dueDate!.trim() != '—')
                          Text(
                            'Due ${formatShortDate(acc.dueDate)}',
                            style: NexusTextStyles.caption(
                              color: acc.isOverdue
                                  ? NexusColors.dangerText
                                  : NexusColors.textSecondary,
                            ).copyWith(
                              fontWeight: acc.isOverdue
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        NexusActivityRing(
                          progress: acc.paymentProgress,
                          color: acc.currentDue > 0
                              ? NexusColors.billingAccent
                              : NexusColors.successText,
                          size: 68,
                          strokeWidth: 8,
                          centerLabel: '${(acc.paymentProgress * 100).round()}%',
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 10,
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
                                  child: _MiniAmountCol(
                                    label: 'Total',
                                    value: formatUsd(acc.currentTotal),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _MiniAmountCol(
                                    label: 'Paid',
                                    value: formatUsd(acc.currentPaid),
                                    color: NexusColors.successText,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: _MiniAmountCol(
                                    label: 'Due',
                                    value: formatUsd(acc.currentDue),
                                    color: acc.currentDue > 0
                                        ? NexusColors.dangerText
                                        : NexusColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        if (acc.isPayable) ...[
                          Expanded(
                            child: NexusPrimaryButton(
                              label: 'Record Payment',
                              compact: true,
                              color: NexusColors.billingAccent,
                              onPressed: () => showRecordPaymentSheet(
                                context,
                                account: acc,
                                channel: 'CityOffice',
                                accentColor: NexusColors.billingAccent,
                                onSuccess: _onMutated,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ] else if (acc.invoices.isNotEmpty) ...[
                          Expanded(
                            child: NexusSecondaryButton(
                              label: 'View Invoice',
                              compact: true,
                              onPressed: () => showCurrentInvoiceSheet(
                                context,
                                acc,
                                paymentChannel: 'CityOffice',
                                accentColor: NexusColors.billingAccent,
                                canReverse: true,
                                onPaymentSuccess: _onMutated,
                                onReversed: _onMutated,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          child: NexusSecondaryButton(
                            label: 'Generate Bill',
                            compact: true,
                            onPressed:
                                acc.connectionStatus == 'PermanentlyInactive'
                                    ? null
                                    : () => _showGenerateBillSheet(acc),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }

  void _showGenerateBillSheet(BillingAccountModel acc) {
    final controller = NexusScope.read(context);
    showNexusBottomSheet<void>(
      context,
      title: 'Generate Cycle Invoice',
      subtitle: '${formatAccountId(acc.accountId)} · ${acc.customerName}',
      child: _GenerateBillSheet(
        account: acc,
        onPublished: (updated) async {
          if (!mounted) {
            controller.notifyDataChanged();
            return;
          }
          showNexusToast(
            context,
            'Published ${updated.latestInvoiceNumber ?? 'invoice'} for ${formatAccountId(acc.accountId)}',
          );
          await _onMutated();
        },
      ),
    );
  }
}

class _GenerateBillSheet extends StatefulWidget {
  const _GenerateBillSheet({
    required this.account,
    required this.onPublished,
  });

  final BillingAccountModel account;
  final Future<void> Function(BillingAccountModel updated) onPublished;

  @override
  State<_GenerateBillSheet> createState() => _GenerateBillSheetState();
}

class _GenerateBillSheetState extends State<_GenerateBillSheet> {
  final _formKey = GlobalKey<FormState>();
  final _localMinsCtrl = TextEditingController(text: '0');
  final _stdMinsCtrl = TextEditingController(text: '0');
  final _mobileMinsCtrl = TextEditingController(text: '0');
  final _equipFeeCtrl = TextEditingController(text: '0.00');

  DateTime? _periodStart;
  DateTime? _periodEnd;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final invoices = widget.account.invoices;
    if (invoices.isNotEmpty) {
      final latest = invoices.first;
      final rawIso = latest.billingPeriodEndIso?.trim();
      DateTime? parsedEnd;
      var needsNextDayShift = false;
      if (rawIso != null && rawIso.isNotEmpty) {
        parsedEnd = DateTime.tryParse(rawIso)?.toUtc();
        if (parsedEnd != null) {
          final isExactMidnight = parsedEnd.hour == 0 &&
              parsedEnd.minute == 0 &&
              parsedEnd.second == 0 &&
              parsedEnd.millisecond == 0 &&
              parsedEnd.microsecond == 0;
          needsNextDayShift = !isExactMidnight;
        }
      } else {
        final parts = latest.periodLabel.split('→');
        if (parts.length == 2) {
          parsedEnd = DateTime.tryParse(parts[1].trim());
          needsNextDayShift = parsedEnd != null;
        }
      }
      if (parsedEnd != null) {
        final baseUtc = DateTime.utc(
          parsedEnd.year,
          parsedEnd.month,
          parsedEnd.day,
        );
        final start = needsNextDayShift
            ? baseUtc.add(const Duration(days: 1))
            : baseUtc;
        _periodStart = start;
      }
    }
  }

  @override
  void dispose() {
    _localMinsCtrl.dispose();
    _stdMinsCtrl.dispose();
    _mobileMinsCtrl.dispose();
    _equipFeeCtrl.dispose();
    super.dispose();
  }

  static final DateTime _minDate = DateTime(2020, 1, 1);
  static final DateTime _maxDate = DateTime(2035, 12, 31);

  bool _hasAtMostTwoDecimals(double value) =>
      value.isFinite && ((value * 100) - (value * 100).round()).abs() < 1e-6;

  String? _validateMinutes(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return null;
    final parsed = int.tryParse(trimmed);
    if (parsed == null || parsed < 0) {
      return 'Whole >= 0';
    }
    if (parsed > 99999999) {
      return 'Too large';
    }
    return null;
  }

  int _parseWholeMinutes(TextEditingController ctrl) {
    final trimmed = ctrl.text.trim();
    if (trimmed.isEmpty) return 0;
    return int.parse(trimmed);
  }

  DateTime _clampPickerInitial(DateTime d) {
    final local = DateTime(d.year, d.month, d.day);
    if (local.isBefore(_minDate)) return _minDate;
    if (local.isAfter(_maxDate)) return _maxDate;
    return local;
  }

  String _formatDate(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatUtcIso(DateTime date) => '${_formatDate(date)}T00:00:00Z';

  Future<void> _pickDate({required bool isStart}) async {
    if (_submitting) return;
    final now = DateTime.now();
    final rawInitial = isStart
        ? (_periodStart ?? now)
        : (_periodEnd ??
            (_periodStart != null
                ? DateTime.utc(_periodStart!.year, _periodStart!.month + 1,
                    _periodStart!.day)
                : DateTime(now.year, now.month + 1, now.day)));
    final picked = await showDatePicker(
      context: context,
      initialDate: _clampPickerInitial(rawInitial),
      firstDate: _minDate,
      lastDate: _maxDate,
    );
    if (picked == null || !mounted) return;
    final normalized = DateTime.utc(picked.year, picked.month, picked.day);
    setState(() {
      if (isStart) {
        _periodStart = normalized;
        if (_periodEnd != null && !_periodEnd!.isAfter(normalized)) {
          _periodEnd = null;
        }
      } else {
        _periodEnd = normalized;
      }
    });
  }

  Future<void> _publish() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_periodStart != null &&
        _periodEnd != null &&
        !_periodEnd!.isAfter(_periodStart!)) {
      showNexusToast(
        context,
        'Billing period End Date must be after Start Date.',
        isError: true,
      );
      return;
    }

    final isLandline = widget.account.type == ServiceType.landline;
    final localMins =
        isLandline ? _parseWholeMinutes(_localMinsCtrl).toDouble() : 0.0;
    final stdMins =
        isLandline ? _parseWholeMinutes(_stdMinsCtrl).toDouble() : 0.0;
    final mobileMins = isLandline ? _parseWholeMinutes(_mobileMinsCtrl) : null;
    final trimmedEquip = _equipFeeCtrl.text.trim();
    final equipFee =
        trimmedEquip.isEmpty ? 0.0 : roundUsd(double.parse(trimmedEquip));

    final controller = NexusScope.read(context);
    final repo = controller.repository;
    setState(() => _submitting = true);
    try {
      final updated = await repo.createInvoice(
        widget.account.accountId,
        localMinutes: localMins,
        stdMinutes: stdMins,
        mobileMinutes: mobileMins,
        equipmentFee: equipFee,
        periodStart: _periodStart != null ? _formatUtcIso(_periodStart!) : null,
        periodEnd: _periodEnd != null ? _formatUtcIso(_periodEnd!) : null,
      );
      if (mounted) {
        Navigator.of(context).pop();
      }
      await widget.onPublished(updated);
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showNexusToast(
        context,
        e is NexusApiException
            ? e.message
            : 'Unable to publish invoice. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final acc = widget.account;
    final isLandline = acc.type == ServiceType.landline;
    final rolledDue = acc.invoiceStatus == 'NotBilled' ? 0.0 : acc.currentDue;
    final latestInv = acc.invoices.isNotEmpty ? acc.invoices.first : null;

    return PopScope(
      canPop: !_submitting,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (latestInv != null) ...[
              BentoCard(
                padding: const EdgeInsets.all(12),
                backgroundColor: NexusColors.warningBg,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        CupertinoIcons.calendar_badge_plus,
                        size: 16,
                        color: NexusColors.warningText,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Latest bill: ${latestInv.periodLabel}. Choose a non-overlapping cycle to issue a new bill.',
                        style: NexusTextStyles.caption(
                          color: NexusColors.warningText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Billing Period (Optional)',
                      style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _submitting
                              ? null
                              : () => _pickDate(isStart: true),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: NexusColors.surfaceMuted,
                            foregroundColor: _periodStart != null
                                ? NexusColors.textPrimary
                                : NexusColors.textSecondary,
                            side: const BorderSide(
                              color: NexusColors.borderSubtle,
                              width: 0.8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            alignment: Alignment.centerLeft,
                          ),
                          icon: Icon(
                            CupertinoIcons.calendar,
                            size: 15,
                            color: _periodStart != null
                                ? NexusColors.billingAccent
                                : NexusColors.textSecondary,
                          ),
                          label: Text(
                            _periodStart != null
                                ? 'Start: ${_formatDate(_periodStart!)}'
                                : 'Start Date (Default: Today UTC)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (_periodStart != null) ...[
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Clear Start Date',
                          onPressed: _submitting
                              ? null
                              : () => setState(() => _periodStart = null),
                          icon: const Icon(
                            CupertinoIcons.clear_circled_solid,
                            size: 18,
                            color: NexusColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _submitting
                              ? null
                              : () => _pickDate(isStart: false),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: NexusColors.surfaceMuted,
                            foregroundColor: _periodEnd != null
                                ? NexusColors.textPrimary
                                : NexusColors.textSecondary,
                            side: const BorderSide(
                              color: NexusColors.borderSubtle,
                              width: 0.8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 12,
                            ),
                            alignment: Alignment.centerLeft,
                          ),
                          icon: Icon(
                            CupertinoIcons.calendar,
                            size: 15,
                            color: _periodEnd != null
                                ? NexusColors.billingAccent
                                : NexusColors.textSecondary,
                          ),
                          label: Text(
                            _periodEnd != null
                                ? 'End: ${_formatDate(_periodEnd!)}'
                                : 'End Date (Auto from plan cycle)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (_periodEnd != null) ...[
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Clear End Date',
                          onPressed: _submitting
                              ? null
                              : () => setState(() => _periodEnd = null),
                          icon: const Icon(
                            CupertinoIcons.clear_circled_solid,
                            size: 18,
                            color: NexusColors.textSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Leave End Date blank so the backend applies the plan validity cycle.',
                    style: NexusTextStyles.caption(),
                  ),
                  if (isLandline) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Local Mins',
                                  style: NexusTextStyles.caption()),
                              const SizedBox(height: 4),
                              TextFormField(
                                controller: _localMinsCtrl,
                                enabled: !_submitting,
                                textInputAction: TextInputAction.next,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  hintText: '0',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 12,
                                  ),
                                ),
                                keyboardType: TextInputType.number,
                                validator: _validateMinutes,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('STD Mins',
                                  style: NexusTextStyles.caption()),
                              const SizedBox(height: 4),
                              TextFormField(
                                controller: _stdMinsCtrl,
                                enabled: !_submitting,
                                textInputAction: TextInputAction.next,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  hintText: '0',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 12,
                                  ),
                                ),
                                keyboardType: TextInputType.number,
                                validator: _validateMinutes,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Mobile Mins',
                                  style: NexusTextStyles.caption()),
                              const SizedBox(height: 4),
                              TextFormField(
                                controller: _mobileMinsCtrl,
                                enabled: !_submitting,
                                textInputAction: TextInputAction.next,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                decoration: const InputDecoration(
                                  hintText: '0',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 12,
                                  ),
                                ),
                                keyboardType: TextInputType.number,
                                validator: _validateMinutes,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text('Equipment Fee (USD)', style: NexusTextStyles.caption()),
                  const SizedBox(height: 4),
                  TextFormField(
                    controller: _equipFeeCtrl,
                    enabled: !_submitting,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}'),
                      ),
                    ],
                    decoration: const InputDecoration(
                      hintText: '0.00',
                    ),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onFieldSubmitted: (_) => _publish(),
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.isEmpty) return null;
                      final parsed = double.tryParse(trimmed);
                      if (parsed == null || !parsed.isFinite || parsed < 0) {
                        return 'Enter a non-negative amount';
                      }
                      if (parsed > 9999999999.99) {
                        return 'Amount exceeds maximum allowed';
                      }
                      if (!_hasAtMostTwoDecimals(parsed)) {
                        return 'Use at most 2 decimal places';
                      }
                      return null;
                    },
                  ),
                  const Divider(height: 22),
                  _CalcLine('Plan & Lines',
                      '${acc.planName} · ${formatLineCount(acc.connectionCount)}'),
                  _CalcLine('Previous Due Rolled Over', formatUsd(rolledDue)),
                  const SizedBox(height: 6),
                  Text(
                    isLandline
                        ? 'Plan rental, call usage, equipment fee, 12.24% tax, and unpaid balance are calculated automatically.'
                        : 'Plan rental, equipment fee, 12.24% tax, and unpaid balance are calculated automatically.',
                    style: NexusTextStyles.caption(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            NexusPrimaryButton(
              label: _submitting ? 'Publishing...' : 'Publish Invoice',
              color: NexusColors.billingAccent,
              isLoading: _submitting,
              onPressed: _submitting ? null : _publish,
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniAmountCol extends StatelessWidget {
  const _MiniAmountCol({
    required this.label,
    required this.value,
    this.color = NexusColors.textPrimary,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: NexusTextStyles.caption()),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: NexusTextStyles.monoCode(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class _CalcLine extends StatelessWidget {
  const _CalcLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: NexusTextStyles.caption()),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: NexusTextStyles.monoCode(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
