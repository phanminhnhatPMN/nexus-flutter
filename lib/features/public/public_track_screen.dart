import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';

/// Public tracker supporting 11-char Order IDs and 16-char Account IDs.
class PublicTrackScreen extends StatefulWidget {
  const PublicTrackScreen({super.key});

  @override
  State<PublicTrackScreen> createState() => _PublicTrackScreenState();
}

class _PublicTrackScreenState extends State<PublicTrackScreen> {
  final TextEditingController _controller =
      TextEditingController(text: 'B0000000001');

  PublicTrackResult? _selected;
  List<CityModel> _cities = const [];
  bool _loading = false;
  String? _error;
  int _lookupSeq = 0;
  String? _lastQueryCode;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadCities();
      if (_lastQueryCode == null) {
        _lookup('B0000000001', isInitial: true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rawQ = GoRouterState.of(context).uri.queryParameters['q'];
    final normalized = rawQ?.trim().toUpperCase().replaceAll('-', '');
    if (normalized != null && normalized.isNotEmpty && normalized != _lastQueryCode) {
      _lastQueryCode = normalized;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _lookup(normalized, isInitial: true);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _cityName(String code) {
    for (final city in _cities) {
      if (city.code == code) return city.name;
    }
    return NexusMockData.cityName(code);
  }

  Future<void> _loadCities() async {
    try {
      final fetched =
          await NexusScope.read(context).repository.listPublicCities();
      if (!mounted || fetched.isEmpty) return;
      setState(() => _cities = fetched);
    } catch (_) {
      // Keep static city name fallback when offline.
    }
  }

  Future<void> _lookup(String raw, {bool isInitial = false}) async {
    if (!isInitial) {
      FocusManager.instance.primaryFocus?.unfocus();
    }
    final normalized = raw.trim().toUpperCase().replaceAll('-', '');
    if (normalized.isEmpty) {
      if (!isInitial) {
        showNexusToast(
          context,
          'Enter an 11-char Order ID or 16-char Account ID.',
          isError: true,
        );
      }
      return;
    }

    final seq = ++_lookupSeq;
    setState(() {
      _controller.text = normalized;
      _loading = true;
      _error = null;
    });
    try {
      final repo = NexusScope.read(context).repository;
      final result = normalized.length == 16
          ? await repo.trackAccount(normalized)
          : await repo.trackOrder(normalized);
      if (!mounted || seq != _lookupSeq) return;
      setState(() {
        _selected = result;
        _error = null;
      });
    } on NexusApiException catch (e) {
      if (!mounted || seq != _lookupSeq) return;
      setState(() {
        _selected = null;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted || seq != _lookupSeq) return;
      const msg = 'Unable to reach tracking service.';
      setState(() {
        _selected = null;
        _error = msg;
      });
    } finally {
      if (mounted && seq == _lookupSeq) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;

    return RefreshIndicator(
      color: NexusColors.publicAccent,
      onRefresh: () => _lookup(_controller.text),
      child: NexusScrollBody(
        children: [
          const NexusPageHeader(
            title: 'Track',
            subtitle: 'Order & Connection Status',
            role: NexusRole.public,
          ),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _controller,
                        builder: (context, value, _) {
                          return TextField(
                            controller: _controller,
                            style: NexusTextStyles.monoCode(fontSize: 14.5),
                            textInputAction: TextInputAction.search,
                            textCapitalization: TextCapitalization.characters,
                            autocorrect: false,
                            decoration: InputDecoration(
                              hintText: 'Order ID or Account ID',
                              prefixIcon: const Icon(
                                CupertinoIcons.search,
                                size: 18,
                              ),
                              suffixIcon: value.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear',
                                      onPressed: () => _controller.clear(),
                                      icon: const Icon(
                                        CupertinoIcons.xmark_circle_fill,
                                        size: 17,
                                        color: NexusColors.textTertiary,
                                      ),
                                    ),
                            ),
                            onSubmitted: (v) => _lookup(v),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: NexusColors.publicAccent.withValues(alpha: 0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: FilledButton(
                        onPressed:
                            _loading ? null : () => _lookup(_controller.text),
                        style: FilledButton.styleFrom(
                          backgroundColor: NexusColors.publicAccent,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                          shape: const CircleBorder(),
                        ),
                        child: _loading
                            ? const CupertinoActivityIndicator(
                                radius: 9,
                                color: Colors.white,
                              )
                            : const Icon(CupertinoIcons.arrow_right, size: 20),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final sample in const [
                      'B0000000001',
                      'D0000000002',
                      'B101000000000001',
                    ])
                      Builder(
                        builder: (context) {
                          final isActive = selected != null &&
                              (selected.orderId == sample ||
                                  selected.accountId == sample);
                          return ActionChip(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            shape: const StadiumBorder(),
                            label: Text(
                              sample,
                              style: NexusTextStyles.monoCode(
                                fontSize: 11.5,
                                color: isActive
                                    ? NexusColors.publicAccent
                                    : NexusColors.textPrimary,
                              ),
                            ),
                            backgroundColor: isActive
                                ? NexusColors.broadbandBg
                                : NexusColors.surfaceMuted,
                            side: BorderSide(
                              color: isActive
                                  ? NexusColors.publicAccent
                                  : NexusColors.hairline,
                            ),
                            onPressed:
                                _loading ? null : () => _lookup(sample),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            BentoErrorCard(
              title: 'Lookup failed',
              message: _error!,
              onRetry: () => _lookup(_controller.text),
            ),
          ],
          if (selected != null) ...[
            const SizedBox(height: 12),
            _buildResultCard(selected),
          ] else if (_loading) ...[
            const SizedBox(height: 12),
            const BentoLoadingCard(),
          ] else if (_error == null) ...[
            const SizedBox(height: 12),
            const BentoEmptyCard(
              icon: CupertinoIcons.location_north,
              iconColor: NexusColors.publicAccent,
              iconBackground: NexusColors.broadbandBg,
              title: 'Ready to track',
              subtitle:
                  'Enter an 11-character Order ID or 16-character Account ID above to track progress.',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildResultCard(PublicTrackResult selected) {
    final normalizedStatus = selected.status.trim();
    final stepIndex = _resolveTrackStepIndex(normalizedStatus);
    final isHalted =
        normalizedStatus == 'NotFeasible' || normalizedStatus == 'Cancelled';
    final isTempSuspended = normalizedStatus == 'TemporarilyInactive';
    final isPermClosed = normalizedStatus == 'PermanentlyInactive';

    final progressValue = isHalted ? 0.25 : (stepIndex + 1) / 8.0;
    final Color progressColor;
    final String trailingLabel;
    if (isHalted) {
      progressColor = NexusColors.dangerText;
      trailingLabel = friendlyOrderStatusLabel(normalizedStatus);
    } else if (isTempSuspended) {
      progressColor = NexusColors.warningText;
      trailingLabel = 'Service Temporarily Suspended';
    } else if (isPermClosed) {
      progressColor = NexusColors.dangerText;
      trailingLabel = 'Service Permanently Closed';
    } else if (stepIndex == 7) {
      progressColor = NexusColors.successText;
      trailingLabel = 'Step 8 of 8';
    } else {
      progressColor = NexusColors.publicAccent;
      trailingLabel = 'Step ${stepIndex + 1} of 8';
    }

    final stages = _buildProvisioningStages(normalizedStatus, stepIndex);

    return BentoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: selected.serviceType),
              StatusPill.forOrderStatus(selected.status),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${selected.serviceType.label} ${selected.type == 'account' ? 'Connection' : 'Order'}',
            style: NexusTextStyles.title2(),
          ),
          const SizedBox(height: 4),
          Text(
            'Territory: ${_cityName(selected.cityCode)} (${selected.cityCode})',
            style: NexusTextStyles.caption(),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CopyableCodeBadge(
                rawCode: selected.orderId,
                label: 'Order',
              ),
              if (selected.accountId != null)
                CopyableCodeBadge(
                  rawCode: selected.accountId!,
                  displayCode: formatAccountId(selected.accountId!),
                  label: 'Account',
                ),
            ],
          ),
          const Divider(height: 22),
          Row(
            children: [
              Expanded(
                child: Text(
                  'PROVISIONING STAGES',
                  style: NexusTextStyles.eyebrow(),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  trailingLabel,
                  textAlign: TextAlign.right,
                  overflow: TextOverflow.ellipsis,
                  style: NexusTextStyles.caption(color: progressColor)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progressValue,
              minHeight: 6,
              backgroundColor: NexusColors.surfaceMuted,
              valueColor: AlwaysStoppedAnimation<Color>(progressColor),
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < stages.length; i++) ...[
            _ProvisioningStageRow(
              stepNumber: i + 1,
              stage: stages[i],
              isLast: i == stages.length - 1,
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Private details and balances are hidden on public lookup.',
            style: NexusTextStyles.caption(
              color: NexusColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

int _resolveTrackStepIndex(String status) {
  final idx = orderWorkflowStepIndex(status);
  if (idx >= 0) return idx;
  final s = status.trim();
  if (s == 'Active' ||
      s == 'TemporarilyInactive' ||
      s == 'PermanentlyInactive') {
    return 7;
  }
  if (s == 'Feasible') return 3;
  return 0;
}

enum _StageState { done, active, upcoming, suspended, halted }

class _ProvisioningStage {
  const _ProvisioningStage({
    required this.title,
    required this.subtitle,
    required this.state,
  });

  final String title;
  final String subtitle;
  final _StageState state;
}

List<_ProvisioningStage> _buildProvisioningStages(
  String status,
  int stepIndex,
) {
  final s = status.trim();
  final halted = s == 'NotFeasible' || s == 'Cancelled';
  final haltIndex = s == 'NotFeasible' ? 3 : 0;
  final isTempSuspended = s == 'TemporarilyInactive';
  final isPermClosed = s == 'PermanentlyInactive';

  final specs = <(String, String)>[
    ('Order Placed', 'Order confirmed and initial deposit queued'),
    ('Deposit Check', 'Billing verification of initial deposit'),
    ('Site Survey', 'Field technician site & cable inspection'),
    ('Price Approval', 'Tech-Lead review of survey & materials'),
    ('Final Payment', 'Additional charges settled or waived'),
    ('Installation', 'Hardware setup, signal test & handover'),
    ('Final Check', 'Tech-Lead activation review'),
    if (isTempSuspended)
      ('Service Temporarily Suspended', 'Connection paused; contact support')
    else if (isPermClosed)
      ('Service Permanently Closed', 'Connection permanently deactivated')
    else
      ('Connected', 'Service live & billing account active'),
  ];

  return [
    for (var i = 0; i < specs.length; i++)
      _ProvisioningStage(
        title: specs[i].$1,
        subtitle: specs[i].$2,
        state: halted
            ? (i < haltIndex
                ? _StageState.done
                : (i == haltIndex
                    ? _StageState.halted
                    : _StageState.upcoming))
            : (isTempSuspended && i == 7)
                ? _StageState.suspended
                : (isPermClosed && i == 7)
                    ? _StageState.halted
                    : (stepIndex == 7 || i < stepIndex
                        ? _StageState.done
                        : (i == stepIndex
                            ? _StageState.active
                            : _StageState.upcoming)),
      ),
  ];
}

class _ProvisioningStageRow extends StatelessWidget {
  const _ProvisioningStageRow({
    required this.stepNumber,
    required this.stage,
    required this.isLast,
  });

  final int stepNumber;
  final _ProvisioningStage stage;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final (Color dotBg, Color dotFg, IconData? icon) = switch (stage.state) {
      _StageState.done => (
          NexusColors.successBg,
          NexusColors.successText,
          CupertinoIcons.checkmark_alt,
        ),
      _StageState.active => (
          NexusColors.infoBg,
          NexusColors.infoText,
          null,
        ),
      _StageState.suspended => (
          NexusColors.warningBg,
          NexusColors.warningText,
          CupertinoIcons.pause_fill,
        ),
      _StageState.halted => (
          NexusColors.dangerBg,
          NexusColors.dangerText,
          CupertinoIcons.xmark,
        ),
      _StageState.upcoming => (
          NexusColors.neutralGrayBg,
          NexusColors.textTertiary,
          null,
        ),
    };

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: dotBg,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: stage.state == _StageState.upcoming
                        ? NexusColors.hairline
                        : dotFg.withValues(alpha: 0.4),
                  ),
                  boxShadow: stage.state == _StageState.active
                      ? const [
                          BoxShadow(
                            color: NexusColors.infoBg,
                            spreadRadius: 3,
                            blurRadius: 0,
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: icon != null
                      ? Icon(icon, size: 13, color: dotFg)
                      : Text(
                          '$stepNumber',
                          style: NexusTextStyles.monoCode(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: dotFg,
                          ),
                        ),
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Center(
                    child: Container(
                      width: 2,
                      color: stage.state == _StageState.done
                          ? NexusColors.successText.withValues(alpha: 0.45)
                          : NexusColors.hairline,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stage.title,
                    style: NexusTextStyles.bodyMedium(
                      color: stage.state == _StageState.upcoming
                          ? NexusColors.textSecondary
                          : NexusColors.textPrimary,
                    ),
                  ),
                  Text(stage.subtitle, style: NexusTextStyles.caption()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
