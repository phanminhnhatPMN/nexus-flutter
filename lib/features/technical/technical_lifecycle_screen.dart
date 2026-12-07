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

/// Connection Lifecycle screen (`Suspend`, `Reactivate`, `Terminate`) shared by Technical & Tech-Lead.
class TechnicalLifecycleScreen extends StatefulWidget {
  const TechnicalLifecycleScreen({
    super.key,
    this.role = NexusRole.technical,
  });

  final NexusRole role;

  @override
  State<TechnicalLifecycleScreen> createState() =>
      _TechnicalLifecycleScreenState();
}

class _TechnicalLifecycleScreenState extends State<TechnicalLifecycleScreen> {
  String _filter = 'ALL';
  bool _overdueOnly = false;
  List<ConnectionModel> _connections = const [];
  bool _loading = true;
  bool _refreshingFilter = false;
  String? _error;
  String? _busyAccountId;
  int _loadSeq = 0;
  int? _lastDataVersion;
  String? _lastUsername;
  bool _scheduledLoad = false;

  Color get _accent => widget.role.accent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = NexusScope.of(context);
    final username = controller.session.username;
    final version = controller.dataVersion;

    if (!controller.isAuthenticated || controller.role != widget.role) {
      _lastUsername = username;
      _lastDataVersion = version;
      _loadSeq++;
      if (_connections.isNotEmpty || _loading || _error != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _connections = const [];
            _loading = false;
            _refreshingFilter = false;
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
              _connections = const [];
              _loading = true;
              _error = null;
            });
          }
          _loadConnections();
        });
      }
    }
  }

  Future<void> _loadConnections({bool fromFilterToggle = false}) async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != widget.role) {
      return;
    }
    final seq = ++_loadSeq;
    if (mounted) {
      if ((_connections.isEmpty || _error != null) && !_loading) {
        setState(() {
          _loading = true;
          _error = null;
        });
      } else if (fromFilterToggle) {
        setState(() => _refreshingFilter = true);
      }
    }
    try {
      final repo = controller.repository;
      final list = await repo.listConnections(overdueOnly: _overdueOnly);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _connections = list;
        _loading = false;
        _refreshingFilter = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        _refreshingFilter = false;
        _error = friendlyWorkflowError(e);
      });
    }
  }

  Future<void> _reactivate(ConnectionModel conn) async {
    if (_busyAccountId != null) return;
    final controller = NexusScope.read(context);
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    setState(() => _busyAccountId = conn.accountId);
    try {
      await controller.repository.reactivateConnection(conn.accountId);
      controller.notifyDataChanged();
      if (mounted) {
        showNexusToast(
          context,
          'Reactivated ${formatAccountId(conn.accountId)}',
          rootOverlay: rootOverlay,
        );
      }
    } catch (e) {
      if (mounted) {
        showNexusToast(
          context,
          friendlyWorkflowError(e),
          isError: true,
          rootOverlay: rootOverlay,
        );
      }
    } finally {
      if (mounted) setState(() => _busyAccountId = null);
    }
  }

  void _openSuspendSheet(ConnectionModel conn) {
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Suspend Connection',
      subtitle: '${formatAccountId(conn.accountId)} · ${conn.customerName}',
      child: _LifecycleActionSheet(
        hintText: 'Suspension reason (e.g., temporary hold, overdue bill)...',
        buttonLabel: 'Confirm Suspension',
        buttonColor: NexusColors.warningText,
        requireText: true,
        onSubmit: (controller, reason) async {
          await controller.repository
              .suspendConnection(conn.accountId, reason: reason);
          controller.notifyDataChanged();
          if (mounted) {
            showNexusToast(
              context,
              'Suspended ${formatAccountId(conn.accountId)}',
              rootOverlay: rootOverlay,
            );
          }
        },
      ),
    );
  }

  void _openTerminateSheet(ConnectionModel conn) {
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    final hasDeposit = conn.depositHeld > 0;
    showNexusBottomSheet<void>(
      context,
      title: 'Terminate Connection',
      subtitle: hasDeposit
          ? '${formatAccountId(conn.accountId)} · Unlocks ${formatUsd(conn.depositHeld)} deposit refund in Billing'
          : '${formatAccountId(conn.accountId)} · Permanent disconnection',
      child: _LifecycleActionSheet(
        hintText: 'Termination note (e.g., subscriber requested close)...',
        buttonLabel: 'Confirm Permanent Termination',
        buttonColor: NexusColors.dangerText,
        requireText: false,
        onSubmit: (controller, note) async {
          await controller.repository.terminateConnection(
            conn.accountId,
            note: note.isEmpty ? null : note,
          );
          controller.notifyDataChanged();
          if (mounted) {
            showNexusToast(
              context,
              hasDeposit
                  ? 'Terminated ${formatAccountId(conn.accountId)}; deposit ready for Billing refund'
                  : 'Terminated ${formatAccountId(conn.accountId)}',
              rootOverlay: rootOverlay,
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _connections.where((c) {
      if (_filter == 'ALL') return true;
      return c.status == _filter;
    }).toList();

    return WorkflowRefreshScrollBody(
      onRefresh: _loadConnections,
      accentColor: _accent,
      children: [
        NexusPageHeader(
          title: widget.role == NexusRole.techLead ? 'Lines' : 'Lifecycle',
          subtitle: 'Suspend, Reactivate & Terminate Connections',
          role: widget.role,
        ),
        NexusSegmentedPill<String>(
          values: const [
            'ALL',
            'Active',
            'TemporarilyInactive',
            'PermanentlyInactive',
          ],
          selected: _filter,
          accentColor: _accent,
          labelBuilder: (v) => switch (v) {
            'ALL' => 'All',
            'Active' => 'Active',
            'TemporarilyInactive' => 'Temp Off',
            _ => 'Closed',
          },
          onChanged: (v) => setState(() => _filter = v),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            FilterChip(
              label: const Text('Overdue Only'),
              selected: _overdueOnly,
              shape: const StadiumBorder(),
              backgroundColor: NexusColors.surface,
              selectedColor: NexusColors.dangerBg,
              checkmarkColor: NexusColors.dangerText,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              side: BorderSide(
                color: _overdueOnly
                    ? NexusColors.dangerText.withValues(alpha: 0.45)
                    : NexusColors.borderSubtle,
              ),
              labelStyle: NexusTextStyles.caption(
                color: _overdueOnly
                    ? NexusColors.dangerText
                    : NexusColors.textSecondary,
              ).copyWith(fontWeight: FontWeight.w600),
              onSelected: (selected) {
                setState(() => _overdueOnly = selected);
                _loadConnections(fromFilterToggle: true);
              },
            ),
            if (_refreshingFilter) ...[
              const SizedBox(width: 10),
              const CupertinoActivityIndicator(radius: 8),
            ],
            const Spacer(),
            if (!_loading && _error == null)
              Text(
                '${items.length} shown',
                style: NexusTextStyles.caption(),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (_loading)
          const BentoLoadingCard()
        else if (_error != null)
          BentoErrorCard(
            title: 'Unable to load connections',
            message: _error!,
            onRetry: _loadConnections,
          )
        else if (items.isEmpty)
          BentoEmptyCard(
            icon: CupertinoIcons.antenna_radiowaves_left_right,
            iconColor: _accent,
            iconBackground: _accent.withValues(alpha: 0.12),
            title: _overdueOnly
                ? 'No overdue connections match this filter.'
                : 'No connections match this filter.',
            subtitle: 'Try another lifecycle tab or clear the overdue filter.',
          )
        else
          for (final conn in items) ...[
            BentoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BentoHeaderRow(
                    badges: [
                      ServiceTypeBadge(type: conn.type),
                      StatusPill.forStatus(conn.status),
                      if (conn.isOverdue) StatusPill.forStatus('Overdue'),
                    ],
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: NexusColors.surfaceMuted,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${conn.connectionCount}L',
                        style: NexusTextStyles.monoCode(
                          fontSize: 12,
                          color: NexusColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(conn.customerName, style: NexusTextStyles.sectionTitle()),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      CopyableCodeBadge(
                        rawCode: conn.accountId,
                        displayCode: formatAccountId(conn.accountId),
                      ),
                      if (conn.isOverdue)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: NexusColors.dangerBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${formatUsd(conn.overdueAmount)} overdue',
                            style: NexusTextStyles.monoCode(
                              fontSize: 12,
                              color: NexusColors.dangerText,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    [
                      conn.planName,
                      if (conn.equipmentName.trim().isNotEmpty)
                        conn.equipmentName.trim(),
                      'Deposit ${formatUsd(conn.depositHeld)}',
                    ].join(' · '),
                    style: NexusTextStyles.caption(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (conn.status == 'TemporarilyInactive' &&
                      conn.suspendReason != null &&
                      conn.suspendReason!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Reason: ${conn.suspendReason}',
                      style: NexusTextStyles.caption(
                        color: NexusColors.warningText,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (conn.status == 'Active')
                    Row(
                      children: [
                        Expanded(
                          child: NexusSecondaryButton(
                            label: 'Suspend',
                            compact: true,
                            foregroundColor: NexusColors.warningText,
                            icon: CupertinoIcons.pause_circle,
                            onPressed: _busyAccountId == conn.accountId
                                ? null
                                : () => _openSuspendSheet(conn),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: NexusSecondaryButton(
                            label: 'Terminate',
                            compact: true,
                            foregroundColor: NexusColors.dangerText,
                            icon: CupertinoIcons.xmark_octagon,
                            onPressed: _busyAccountId == conn.accountId
                                ? null
                                : () => _openTerminateSheet(conn),
                          ),
                        ),
                      ],
                    )
                  else if (conn.status == 'TemporarilyInactive')
                    Row(
                      children: [
                        Expanded(
                          child: NexusPrimaryButton(
                            label: _busyAccountId == conn.accountId
                                ? 'Activating...'
                                : 'Reactivate',
                            compact: true,
                            color: _accent,
                            icon: CupertinoIcons.play_circle_fill,
                            onPressed: _busyAccountId == conn.accountId
                                ? null
                                : () => _reactivate(conn),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: NexusSecondaryButton(
                            label: 'Terminate',
                            compact: true,
                            foregroundColor: NexusColors.dangerText,
                            icon: CupertinoIcons.xmark_octagon,
                            onPressed: _busyAccountId == conn.accountId
                                ? null
                                : () => _openTerminateSheet(conn),
                          ),
                        ),
                      ],
                    )
                  else
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: NexusColors.neutralPurpleBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              CupertinoIcons.lock_fill,
                              size: 14,
                              color: NexusColors.neutralPurpleText,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Connection closed · Billing handles deposit refund (${friendlyRefundStatusLabel(conn.refundStatus)}).',
                              style: NexusTextStyles.caption(
                                color: NexusColors.neutralPurpleText,
                              ).copyWith(fontWeight: FontWeight.w600),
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
      ],
    );
  }
}

class _LifecycleActionSheet extends StatefulWidget {
  const _LifecycleActionSheet({
    required this.hintText,
    required this.buttonLabel,
    required this.buttonColor,
    required this.requireText,
    required this.onSubmit,
  });

  final String hintText;
  final String buttonLabel;
  final Color buttonColor;
  final bool requireText;
  final Future<void> Function(NexusSessionController controller, String text)
      onSubmit;

  @override
  State<_LifecycleActionSheet> createState() => _LifecycleActionSheetState();
}

class _LifecycleActionSheetState extends State<_LifecycleActionSheet> {
  final _controller = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_submitting) return;
    final text = _controller.text.trim();
    if (widget.requireText && text.isEmpty) {
      showNexusToast(context, 'Please enter a reason.', isError: true);
      return;
    }

    final sessionController = NexusScope.read(context);
    setState(() => _submitting = true);
    try {
      await widget.onSubmit(sessionController, text);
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
              maxLines: 2,
              decoration: InputDecoration(hintText: widget.hintText),
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: _submitting ? 'Saving...' : widget.buttonLabel,
            color: widget.buttonColor,
            onPressed: _submitting ? null : _handleSubmit,
          ),
        ],
      ),
    );
  }
}
