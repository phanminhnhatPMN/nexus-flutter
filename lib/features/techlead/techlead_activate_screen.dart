import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/workflow_evidence_widgets.dart';

/// Tech-Lead Installation Acceptance & Activation Queue (`InstallationSubmitted` -> `Connected`).
class TechLeadActivateScreen extends StatefulWidget {
  const TechLeadActivateScreen({super.key});

  @override
  State<TechLeadActivateScreen> createState() => _TechLeadActivateScreenState();
}

class _TechLeadActivateScreenState extends State<TechLeadActivateScreen> {
  List<OrderWorkflowModel> _orders = const [];
  Map<String, String> _cityNames = const {};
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
      if (_orders.isNotEmpty ||
          _cityNames.isNotEmpty ||
          _loading ||
          _error != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _orders = const [];
            _cityNames = const {};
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
              _cityNames = const {};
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
    if (liveName != null && liveName.isNotEmpty) return liveName;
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

  void _openApproveSheet(OrderWorkflowModel order) {
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Approve & Activate',
      subtitle: '${order.code} · ${order.customerName}',
      child: _ApproveActivateSheet(
        order: order,
        cityName: _resolveCityName(order.cityCode),
        onSubmit: (controller, reviewNote) async {
          final updated = await controller.repository.reviewInstallationReport(
            order.code,
            decision: 'Approved',
            reviewNote: reviewNote.isEmpty ? null : reviewNote,
          );
          controller.notifyDataChanged();
          final accountId = updated.accountId ?? '';
          if (mounted) {
            showNexusToast(
              context,
              'Activated ${order.code} · Account ${accountId.isNotEmpty ? formatAccountId(accountId) : 'issued'}',
              rootOverlay: rootOverlay,
            );
          }
        },
      ),
    );
  }

  void _openReworkSheet(OrderWorkflowModel order) {
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Request Rework',
      subtitle: '${order.code} · ${order.customerName}',
      child: _ReworkReasonSheet(
        onSubmit: (controller, reason) async {
          await controller.repository.reviewInstallationReport(
            order.code,
            decision: 'RejectedForRework',
            reviewNote: reason,
          );
          controller.notifyDataChanged();
          if (mounted) {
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
    return WorkflowRefreshScrollBody(
      onRefresh: _loadQueue,
      accentColor: NexusColors.techLeadAccent,
      children: [
        const NexusPageHeader(
          title: 'Activate',
          subtitle: 'Inspect Handover & Issue Account ID',
          role: NexusRole.techLead,
        ),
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
        else
          for (final order in _orders) ...[
            _ActivateOrderCard(
              order: order,
              cityName: _resolveCityName(order.cityCode),
              onApprove: () => _openApproveSheet(order),
              onRework: () => _openReworkSheet(order),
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
  });

  final OrderWorkflowModel order;
  final String cityName;
  final VoidCallback onApprove;
  final VoidCallback onRework;

  @override
  Widget build(BuildContext context) {
    final install = order.latestInstallation;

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
                  if (install.assignedProductName != null) ...[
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
                            '${install.assignedProductName} (×${install.equipmentQuantity})',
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
        ],
      ),
    );
  }
}

class _ApproveActivateSheet extends StatefulWidget {
  const _ApproveActivateSheet({
    required this.order,
    required this.cityName,
    required this.onSubmit,
  });

  final OrderWorkflowModel order;
  final String cityName;
  final Future<void> Function(
    NexusSessionController controller,
    String reviewNote,
  ) onSubmit;

  @override
  State<_ApproveActivateSheet> createState() => _ApproveActivateSheetState();
}

class _ApproveActivateSheetState extends State<_ApproveActivateSheet> {
  final _noteController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final controller = NexusScope.read(context);
    setState(() => _submitting = true);
    try {
      await widget.onSubmit(controller, _noteController.text.trim());
      if (mounted) Navigator.of(context).pop();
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
                Text(
                  'Activation & Stock Summary',
                  style: NexusTextStyles.cardTitle(),
                ),
                const SizedBox(height: 8),
                _DetailLine(
                  'Plan',
                  '${widget.order.planName} (${widget.order.connectionCount}L)',
                ),
                const SizedBox(height: 6),
                _DetailLine('City', widget.cityName),
                if (hasEquipment) ...[
                  const SizedBox(height: 6),
                  _DetailLine(
                    'Stock Deduction',
                    '${install!.assignedProductName} (−${install.equipmentQuantity})',
                  ),
                  if (install.serialNumber != null &&
                      install.serialNumber!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _DetailLine('Serial', install.serialNumber!, isMono: true),
                  ],
                ] else ...[
                  const SizedBox(height: 6),
                  const _DetailLine('Stock Deduction', 'No hardware deduction'),
                ],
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
                  Text(
                    'Handover & Evidence',
                    style: NexusTextStyles.cardTitle(),
                  ),
                  const SizedBox(height: 8),
                  if (install.portOrLineCode != null &&
                      install.portOrLineCode!.isNotEmpty) ...[
                    _DetailLine(
                      'Port / Line',
                      install.portOrLineCode!,
                      isMono: true,
                    ),
                    const SizedBox(height: 6),
                  ],
                  _DetailLine(
                    'Signal Test',
                    '${install.signalTestPassed ? 'Pass' : 'Fail'}${install.measuredSpeedKbps != null ? ' · ${install.measuredSpeedKbps} Kbps' : ''}',
                  ),
                  if (install.signalNote.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(install.signalNote, style: NexusTextStyles.caption()),
                  ],
                  const SizedBox(height: 6),
                  _DetailLine('Representative', install.customerRepresentative),
                  if (install.handoverNote.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(install.handoverNote, style: NexusTextStyles.caption()),
                  ],
                  if (install.materials.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Delivered Materials',
                      style: NexusTextStyles.caption(),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final m in install.materials)
                          StatusPill(
                            label:
                                '${m.itemName} · ${formatQuantity(m.quantity)} ${m.unit}',
                            textColor: NexusColors.textPrimary,
                            backgroundColor: NexusColors.surfaceMuted,
                          ),
                      ],
                    ),
                  ],
                  if (install.attachmentDocumentId != null) ...[
                    const SizedBox(height: 12),
                    AuthenticatedEvidenceImage(
                      documentId: install.attachmentDocumentId!,
                      fileName: install.attachmentFileName,
                      height: 150,
                      label: 'Handover Photo',
                    ),
                  ],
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
                Text('Review Note (Optional)', style: NexusTextStyles.caption()),
                const SizedBox(height: 6),
                TextField(
                  controller: _noteController,
                  enabled: !_submitting,
                  textInputAction: TextInputAction.done,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Activation remarks or handover confirmation...',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'Confirm & Issue Account ID',
            isLoading: _submitting,
            color: NexusColors.techLeadAccent,
            icon: CupertinoIcons.bolt_fill,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _ReworkReasonSheet extends StatefulWidget {
  const _ReworkReasonSheet({required this.onSubmit});

  final Future<void> Function(
    NexusSessionController controller,
    String reason,
  ) onSubmit;

  @override
  State<_ReworkReasonSheet> createState() => _ReworkReasonSheetState();
}

class _ReworkReasonSheetState extends State<_ReworkReasonSheet> {
  final _controller = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final reason = _controller.text.trim();
    if (reason.isEmpty) {
      showNexusToast(context, 'Enter a rework reason.', isError: true);
      return;
    }
    final controller = NexusScope.read(context);
    setState(() => _submitting = true);
    try {
      await widget.onSubmit(controller, reason);
      if (mounted) Navigator.of(context).pop();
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
    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: TextField(
              controller: _controller,
              enabled: !_submitting,
              textInputAction: TextInputAction.done,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText:
                    'Explain what needs rework (signal level, cabling, serial mismatch)...',
              ),
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'Send Back for Rework',
            isLoading: _submitting,
            color: NexusColors.dangerText,
            onPressed: _submitting ? null : _submit,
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
