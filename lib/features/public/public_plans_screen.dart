import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/network/nexus_api_client.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// Public service catalog filterable by All / Broadband / Dial-Up / Landline.
class PublicPlansScreen extends StatefulWidget {
  const PublicPlansScreen({super.key});

  @override
  State<PublicPlansScreen> createState() => _PublicPlansScreenState();
}

class _PublicPlansScreenState extends State<PublicPlansScreen> {
  String _selectedFilter = 'ALL';
  String? _lastQueryType;
  List<ServicePlanModel> _livePlans = const [];
  bool _loading = true;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rawType =
        GoRouterState.of(context).uri.queryParameters['type']?.trim().toUpperCase();
    if (rawType != _lastQueryType) {
      _lastQueryType = rawType;
      if (rawType == 'B' || rawType == 'D' || rawType == 'T') {
        _selectedFilter = rawType!;
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadPlans();
    });
  }

  Future<void> _loadPlans() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final fetched =
          await NexusScope.read(context).repository.listPublicPlans();
      if (!mounted) return;
      setState(() {
        _livePlans = fetched;
        _error = null;
      });
    } on NexusApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Unable to reach live catalog.');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final source = _livePlans.isNotEmpty
        ? _livePlans
        : (_error != null && !_loading
            ? NexusMockData.plans.where((p) => p.active).toList()
            : const <ServicePlanModel>[]);
    final plans = source.where((p) {
      if (_selectedFilter == 'ALL') return true;
      return p.type.code == _selectedFilter;
    }).toList();

    return RefreshIndicator(
      color: NexusColors.publicAccent,
      onRefresh: _loadPlans,
      child: NexusScrollBody(
        children: [
            const NexusPageHeader(
              title: 'Plans',
              subtitle: 'Broadband, Dial-Up & Landline',
              role: NexusRole.public,
            ),
            NexusSegmentedPill<String>(
              values: const ['ALL', 'B', 'D', 'T'],
              selected: _selectedFilter,
              accentColor: NexusColors.publicAccent,
              labelBuilder: (code) => switch (code) {
                'ALL' => 'All',
                'B' => 'Broadband',
                'D' => 'Dial-Up',
                _ => 'Landline',
              },
              onChanged: (val) => setState(() => _selectedFilter = val),
            ),
            const SizedBox(height: 14),
            if (_loading && _livePlans.isEmpty) ...[
              const BentoLoadingCard(),
              const SizedBox(height: 12),
            ],
            if (_error != null) ...[
              BentoCard(
                padding: const EdgeInsets.all(14),
                backgroundColor: NexusColors.warningBg,
                borderColor: NexusColors.warningText.withValues(alpha: 0.28),
                child: Row(
                  children: [
                    const Icon(
                      CupertinoIcons.wifi_exclamationmark,
                      size: 18,
                      color: NexusColors.warningText,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _livePlans.isEmpty
                            ? '$_error Showing offline catalog.'
                            : _error!,
                        style: NexusTextStyles.caption(
                          color: NexusColors.warningText,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _loadPlans,
                      style: TextButton.styleFrom(
                        foregroundColor: NexusColors.warningText,
                        minimumSize: const Size(48, 36),
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (plans.isEmpty && !_loading)
              const BentoEmptyCard(
                icon: CupertinoIcons.square_grid_2x2,
                iconColor: NexusColors.broadbandText,
                iconBackground: NexusColors.broadbandBg,
                title: 'No plans in this category',
                subtitle: 'Switch filters above or pull down to refresh the catalog.',
              )
            else if (plans.isNotEmpty)
              for (final plan in plans) ...[
                Builder(
                  builder: (context) {
                    final (IconData icon, Color fg, Color bg) = switch (plan.type) {
                      ServiceType.broadband => (
                          CupertinoIcons.wifi,
                          NexusColors.broadbandText,
                          NexusColors.broadbandBg,
                        ),
                      ServiceType.dialUp => (
                          CupertinoIcons.globe,
                          NexusColors.dialUpText,
                          NexusColors.dialUpBg,
                        ),
                      ServiceType.landline => (
                          CupertinoIcons.phone_fill,
                          NexusColors.landlineText,
                          NexusColors.landlineBg,
                        ),
                    };
                    return BentoCard(
                      onTap: () => _showPlanSpecSheet(context, plan),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          BentoHeaderRow(
                            badges: [
                              ServiceTypeBadge(type: plan.type),
                            ],
                            trailing: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  formatUsd(plan.price),
                                  style: NexusTextStyles.metricHero(
                                    fontSize: 19,
                                    color: NexusColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  '/${plan.validityLabel.toLowerCase()}',
                                  style: NexusTextStyles.caption(
                                    color: NexusColors.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: bg,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(icon, size: 17, color: fg),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  plan.name,
                                  style: NexusTextStyles.sectionTitle(),
                                ),
                              ),
                              const BentoChevronCircle(),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _concisePlanSummary(plan),
                            style: NexusTextStyles.caption(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
              ],
        ],
      ),
    );
  }

  String _concisePlanSummary(ServicePlanModel plan) {
    final parts = <String>[];
    if (plan.speedKbps != null) {
      parts.add('${plan.speedKbps} Kbps');
    } else if (plan.hoursAllowance != null) {
      parts.add('${plan.hoursAllowance} hrs');
    } else {
      parts.add('Local ${formatUsd(plan.localCallRate)}/m');
    }
    parts.add('${formatUsd(plan.type.standardDeposit)} deposit');
    return parts.join(' · ');
  }

  void _showPlanSpecSheet(BuildContext context, ServicePlanModel plan) {
    showNexusBottomSheet<void>(
      context,
      title: plan.name,
      subtitle: '${plan.type.label} (${plan.type.code}) · ${plan.validityLabel}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(plan.description, style: NexusTextStyles.body()),
                const Divider(height: 20),
                _Row('Rental Tariff', formatUsd(plan.price)),
                _Row(
                  'Standard Security Deposit',
                  formatUsd(plan.type.standardDeposit),
                ),
                if (plan.advancePerConnection != null &&
                    plan.advancePerConnection! > 0)
                  _Row(
                    'Advance Policy',
                    '${formatUsd(plan.advancePerConnection!)} / line',
                  ),
                const _Row('Service Tax', '12.24% (postpaid bill)'),
                const _Row('Bulk Deposit Waiver', '25% (10–14) up to 100% (51+)'),
                if (plan.type == ServiceType.dialUp)
                  const _Row(
                    'Landline Check',
                    'Landline required or checked during survey',
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          BentoCard(
            padding: const EdgeInsets.all(14),
            backgroundColor: NexusColors.infoBg,
            borderColor: NexusColors.publicAccent.withValues(alpha: 0.24),
            child: Row(
              children: [
                const Icon(
                  CupertinoIcons.building_2_fill,
                  size: 18,
                  color: NexusColors.publicAccent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Visit a Nexus retail store to subscribe to this plan.',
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
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: NexusTextStyles.caption())),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: NexusTextStyles.bodyMedium(),
            ),
          ),
        ],
      ),
    );
  }
}
