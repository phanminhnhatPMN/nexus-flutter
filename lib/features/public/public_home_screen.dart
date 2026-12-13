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

/// Clean, compact Public landing screen with 1-row Quick Track and core Bento highlights.
class PublicHomeScreen extends StatefulWidget {
  const PublicHomeScreen({super.key});

  @override
  State<PublicHomeScreen> createState() => _PublicHomeScreenState();
}

class _PublicHomeScreenState extends State<PublicHomeScreen> {
  late final TextEditingController _trackController =
      TextEditingController(text: 'B0000000001');
  bool _tracking = false;
  double _broadbandFromPrice = 225.0;
  int _broadbandCount = 2;
  int? _broadbandTopSpeedKbps = 2000;
  List<CityModel> _cities = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadHighlights();
    });
  }

  @override
  void dispose() {
    _trackController.dispose();
    super.dispose();
  }

  String _cityName(String code) {
    for (final city in _cities) {
      if (city.code == code) return city.name;
    }
    return NexusMockData.cityName(code);
  }

  Future<void> _loadHighlights() async {
    try {
      final repo = NexusScope.read(context).repository;
      final results = await Future.wait<dynamic>([
        repo.listPublicPlans(),
        repo.listPublicCities(),
      ]);
      if (!mounted) return;
      final plans = results[0] as List<ServicePlanModel>;
      final cities = results[1] as List<CityModel>;
      final bb = plans
          .where((p) => p.active && p.type == ServiceType.broadband)
          .toList();
      if (bb.isNotEmpty) {
        bb.sort((a, b) => a.price.compareTo(b.price));
      }
      final speeds = bb.map((p) => p.speedKbps).whereType<int>().toList();
      final maxSpeed = speeds.isEmpty
          ? null
          : speeds.reduce((a, b) => a > b ? a : b);
      setState(() {
        if (bb.isNotEmpty) {
          _broadbandFromPrice = bb.first.price;
          _broadbandCount = bb.length;
          _broadbandTopSpeedKbps = maxSpeed;
        }
        if (cities.isNotEmpty) _cities = cities;
      });
    } catch (_) {
      // Keep default highlight price when server is offline.
    }
  }

  Future<void> _openQuickTrackResult() async {
    if (_tracking) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final query =
        _trackController.text.trim().toUpperCase().replaceAll('-', '');
    if (query.isEmpty) {
      showNexusToast(
        context,
        'Enter an 11-char Order ID or 16-char Account ID.',
        isError: true,
      );
      return;
    }

    setState(() => _tracking = true);
    try {
      final repo = NexusScope.read(context).repository;
      final result = query.length == 16
          ? await repo.trackAccount(query)
          : await repo.trackOrder(query);
      if (!mounted) return;
      _showTrackResultSheet(result);
    } on NexusApiException catch (e) {
      if (!mounted) return;
      showNexusToast(context, e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      showNexusToast(
        context,
        'Unable to check status right now.',
        isError: true,
      );
    } finally {
      if (mounted) {
        setState(() => _tracking = false);
      }
    }
  }

  void _showTrackResultSheet(PublicTrackResult result) {
    showNexusBottomSheet<void>(
      context,
      title: result.type == 'account' ? 'Account Status' : 'Order Status',
      subtitle: 'Public provisioning summary',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ServiceTypeBadge(type: result.serviceType),
                    StatusPill.forOrderStatus(result.status),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    CopyableCodeBadge(rawCode: result.orderId, label: 'Order'),
                    if (result.accountId != null)
                      CopyableCodeBadge(
                        rawCode: result.accountId!,
                        displayCode: formatAccountId(result.accountId!),
                        label: 'Account',
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Territory: ${_cityName(result.cityCode)} (${result.cityCode})',
                  style: NexusTextStyles.bodyMedium(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'View Full 8-Step Tracker',
            color: NexusColors.publicAccent,
            icon: CupertinoIcons.location_north_fill,
            onPressed: () {
              final encoded = Uri.encodeComponent(result.orderId);
              Navigator.of(context, rootNavigator: true).pop();
              context.go('/public/track?q=$encoded');
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final priceText =
        _broadbandFromPrice == _broadbandFromPrice.roundToDouble()
            ? '\$${_broadbandFromPrice.toInt()}'
            : formatUsd(_broadbandFromPrice);
    final broadbandSubtitle = _broadbandTopSpeedKbps != null
        ? 'From /mo · Up to $_broadbandTopSpeedKbps Kbps'
        : 'From /mo · $_broadbandCount active plans';

    return RefreshIndicator(
      color: NexusColors.publicAccent,
      onRefresh: _loadHighlights,
      child: NexusScrollBody(
        children: [
          // 1. Minimal Header
          const NexusPageHeader(
            title: 'Nexus',
            subtitle: 'Telecom Plans & Order Tracking',
            role: NexusRole.public,
            showBrandMark: true,
          ),

          // 2. Compact 1-Row Quick Track Card
          BentoCard(
            padding: const EdgeInsets.all(16),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFF5FAFF), Color(0xFFFFFFFF)],
            ),
            borderColor: NexusColors.publicAccent.withValues(alpha: 0.16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: NexusColors.publicAccent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        CupertinoIcons.location_north_fill,
                        size: 14,
                        color: NexusColors.publicAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Quick Track',
                        style: NexusTextStyles.cardTitle(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _trackController,
                        builder: (context, value, _) {
                          return TextField(
                            controller: _trackController,
                            style: NexusTextStyles.monoCode(fontSize: 14.5),
                            textInputAction: TextInputAction.search,
                            textCapitalization: TextCapitalization.characters,
                            autocorrect: false,
                            onSubmitted: (_) => _openQuickTrackResult(),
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
                                      onPressed: () => _trackController.clear(),
                                      icon: const Icon(
                                        CupertinoIcons.xmark_circle_fill,
                                        size: 17,
                                        color: NexusColors.textTertiary,
                                      ),
                                    ),
                            ),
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
                        onPressed: _tracking ? null : _openQuickTrackResult,
                        style: FilledButton.styleFrom(
                          backgroundColor: NexusColors.publicAccent,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                          shape: const CircleBorder(),
                        ),
                        child: _tracking
                            ? const CupertinoActivityIndicator(
                                radius: 9,
                                color: Colors.white,
                              )
                            : const Icon(CupertinoIcons.arrow_right, size: 20),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. 2-Column Bento Highlights
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: BentoMetricTile(
                    title: 'Broadband',
                    value: priceText,
                    subtitle: broadbandSubtitle,
                    accentColor: NexusColors.broadbandText,
                    badge: StatusPill(
                      label: '$_broadbandCount active plans',
                      textColor: NexusColors.broadbandText,
                      backgroundColor: NexusColors.broadbandBg,
                    ),
                    onTap: () => context.go('/public/plans?type=B'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: BentoMetricTile(
                    title: 'Bulk Waiver',
                    value: '25–100%',
                    subtitle: '10–51+ lines',
                    accentColor: NexusColors.successText,
                    badge: const StatusPill(
                      label: 'Up to 100% off',
                      textColor: NexusColors.successText,
                      backgroundColor: NexusColors.successBg,
                    ),
                    onTap: () => context.go('/public/plans'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 4. Compact Services Card
          BentoCard(
            padding: const EdgeInsets.all(16),
            onTap: () => context.go('/public/plans'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Services',
                        style: NexusTextStyles.cardTitle(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const BentoChevronCircle(),
                  ],
                ),
                const SizedBox(height: 12),
                _ServiceLineRow(
                  icon: CupertinoIcons.wifi,
                  iconColor: NexusColors.broadbandText,
                  iconBg: NexusColors.broadbandBg,
                  name: 'Broadband',
                  depositAmount: '\$500',
                  onTap: () => context.go('/public/plans?type=B'),
                ),
                const Divider(height: 12),
                _ServiceLineRow(
                  icon: CupertinoIcons.globe,
                  iconColor: NexusColors.dialUpText,
                  iconBg: NexusColors.dialUpBg,
                  name: 'Dial-Up',
                  depositAmount: '\$325',
                  onTap: () => context.go('/public/plans?type=D'),
                ),
                const Divider(height: 12),
                _ServiceLineRow(
                  icon: CupertinoIcons.phone_fill,
                  iconColor: NexusColors.landlineText,
                  iconBg: NexusColors.landlineBg,
                  name: 'Landline',
                  depositAmount: '\$250',
                  onTap: () => context.go('/public/plans?type=T'),
                ),
                const Divider(height: 18),
                Row(
                  children: [
                    const Icon(
                      CupertinoIcons.info_circle,
                      size: 14,
                      color: NexusColors.textTertiary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Postpaid · 12.24% standard service tax',
                        style: NexusTextStyles.caption(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceLineRow extends StatelessWidget {
  const _ServiceLineRow({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.name,
    required this.depositAmount,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String name;
  final String depositAmount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 14, color: iconColor),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                name,
                style: NexusTextStyles.bodyMedium(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: depositAmount,
                    style: NexusTextStyles.monoCode(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: NexusColors.textPrimary,
                    ),
                  ),
                  TextSpan(
                    text: ' deposit',
                    style: NexusTextStyles.caption(
                      color: NexusColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
