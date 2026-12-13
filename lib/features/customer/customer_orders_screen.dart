import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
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

/// Customer Orders & Service Rating (1–5 stars) list.
class CustomerOrdersScreen extends StatefulWidget {
  const CustomerOrdersScreen({super.key});

  @override
  State<CustomerOrdersScreen> createState() => _CustomerOrdersScreenState();
}

class _CustomerOrdersScreenState extends State<CustomerOrdersScreen> {
  List<OrderModel> _orders = const [];
  List<ServiceRequestModel> _requests = const [];
  List<CityModel> _cities = const [];
  final Map<String, OrderFeedbackItem> _feedbackByCode = {};
  final Set<String> _ratedCodes = {};

  bool _loading = false;
  String? _error;

  int? _lastDataVersion;
  String? _lastUsername;
  bool? _lastAuth;
  NexusRole? _lastRole;
  int _loadSeq = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = NexusScope.of(context);
    final changed = _lastDataVersion != controller.dataVersion ||
        _lastUsername != controller.session.username ||
        _lastAuth != controller.isAuthenticated ||
        _lastRole != controller.role;
    if (changed) {
      final userChanged = _lastUsername != controller.session.username;
      _lastDataVersion = controller.dataVersion;
      _lastUsername = controller.session.username;
      _lastAuth = controller.isAuthenticated;
      _lastRole = controller.role;
      Future.microtask(() {
        if (!mounted) return;
        _loadData(resetCache: userChanged);
      });
    }
  }

  String _cityName(String code) {
    for (final city in _cities) {
      if (city.code == code) return city.name;
    }
    return NexusMockData.cityName(code);
  }

  Future<void> _loadData({bool resetCache = false}) async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != NexusRole.customer) {
      _loadSeq++;
      setState(() {
        _orders = const [];
        _requests = const [];
        _cities = const [];
        _feedbackByCode.clear();
        _ratedCodes.clear();
        _loading = false;
        _error = null;
      });
      return;
    }

    final seq = ++_loadSeq;
    setState(() {
      if (resetCache) {
        _orders = const [];
        _requests = const [];
        _feedbackByCode.clear();
        _ratedCodes.clear();
      }
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait<dynamic>([
        controller.repository.listCustomerOrders(),
        controller.repository.listCustomerRequests(),
        controller.repository.listCities().catchError(
              (_) => const <CityModel>[],
            ),
      ]);
      if (!mounted || seq != _loadSeq) return;
      final orders = results[0] as List<OrderModel>;
      final requests = results[1] as List<ServiceRequestModel>;
      final cities = results[2] as List<CityModel>;

      // Hydrate feedback on live Connected orders so already-rated orders render stars cleanly.
      final connectedWithoutFeedback = orders
          .where((o) => o.status == 'Connected' && o.feedbackRating == null)
          .toList();
      final hydratedFeedback = <String, OrderFeedbackItem>{};
      if (connectedWithoutFeedback.isNotEmpty) {
        final detailResults = await Future.wait(
          connectedWithoutFeedback.map(
            (o) => controller.repository
                .getCustomerOrderDetail(o.code)
                .then<OrderDetailModel?>((d) => d)
                .catchError((_) => null),
          ),
        );
        for (final detail in detailResults) {
          if (detail != null && detail.feedback.isNotEmpty) {
            hydratedFeedback[detail.order.code] = detail.feedback.first;
          }
        }
      }

      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _orders = orders;
        _requests = requests;
        if (cities.isNotEmpty) {
          _cities = cities;
        }
        if (resetCache) {
          _feedbackByCode.clear();
        }
        _feedbackByCode.addAll(hydratedFeedback);
        _error = null;
      });
    } on NexusApiException catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() => _error = 'Unable to load orders.');
    } finally {
      if (mounted && seq == _loadSeq) {
        setState(() => _loading = false);
      }
    }
  }

  void _markRated(String orderCode) {
    if (!mounted) return;
    setState(() => _ratedCodes.add(orderCode));
  }

  @override
  Widget build(BuildContext context) {
    final controller = NexusScope.of(context);
    final confirmedIds = _orders.map((o) => o.requestId).toSet();
    final pendingRequests =
        _requests.where((r) => !confirmedIds.contains(r.id)).toList();

    return RefreshIndicator(
      color: NexusColors.customerAccent,
      onRefresh: _loadData,
      child: NexusScrollBody(
        children: [
            const NexusPageHeader(
              title: 'My Orders',
              subtitle: 'Track your service orders & progress',
              role: NexusRole.customer,
            ),
            if (_loading && _orders.isEmpty && pendingRequests.isEmpty) ...[
              const BentoLoadingCard(),
              const SizedBox(height: 12),
            ],
            if (_error != null) ...[
              BentoErrorCard(
                title: 'Could not load orders',
                message: _error!,
                onRetry: _loadData,
              ),
              const SizedBox(height: 12),
            ],
            if (pendingRequests.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'PENDING REQUESTS (${pendingRequests.length})',
                  style: NexusTextStyles.eyebrow(),
                ),
              ),
              for (final req in pendingRequests) ...[
                BentoCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: NexusColors.warningText.withValues(alpha: 0.24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BentoHeaderRow(
                        badges: [
                          ServiceTypeBadge(type: req.type),
                          StatusPill.forStatus('Pending'),
                        ],
                        trailing: Text(
                          '#${req.id}',
                          style: NexusTextStyles.monoCode(
                            color: NexusColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(req.planName, style: NexusTextStyles.cardTitle()),
                      const SizedBox(height: 2),
                      Text(
                        '${formatLineCount(req.connectionCount)} · ${_cityName(req.cityCode)}${req.requestedProductName != null ? ' · ${req.requestedProductName}' : ''}',
                        style: NexusTextStyles.caption(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            CupertinoIcons.clock,
                            size: 13,
                            color: NexusColors.warningText,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Awaiting Retail confirmation',
                              style: NexusTextStyles.caption(
                                color: NexusColors.warningText,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 4),
            ],
            if (_orders.isEmpty &&
                !_loading &&
                _error == null &&
                pendingRequests.isEmpty)
              const BentoEmptyCard(
                icon: CupertinoIcons.cube_box,
                iconColor: NexusColors.customerAccent,
                iconBackground: NexusColors.successBg,
                title: 'No service orders yet',
                subtitle:
                    'Visit a Nexus retail store to place a new service order.',
              )
            else
              for (final order in _orders) ...[
                _buildOrderCard(context, order, controller.isAuthenticated),
                const SizedBox(height: 12),
              ],
        ],
      ),
    );
  }

  Widget _buildOrderCard(
    BuildContext context,
    OrderModel order,
    bool isAuthenticated,
  ) {
    final hydrated = _feedbackByCode[order.code];
    final effectiveRating = order.feedbackRating ?? hydrated?.rating;
    final effectiveComment = order.feedbackComment ?? hydrated?.comment;
    final isLocallyRated = _ratedCodes.contains(order.code);
    final isHalted =
        order.status == 'NotFeasible' || order.status == 'Cancelled';
    final isClosed = order.status == 'TemporarilyInactive' ||
        order.status == 'PermanentlyInactive';
    final stepIndex = resolveOrderWorkflowStepIndex(order.status);

    return BentoCard(
      onTap: () => showOrderDetailSheet(
        context,
        order,
        allowRating: true,
        fetchLiveDetail: isAuthenticated,
        onUpdated: () => _markRated(order.code),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: order.type),
              StatusPill.forOrderStatus(order.status),
            ],
            trailing: const BentoChevronCircle(),
          ),
          const SizedBox(height: 10),
          Text(order.planName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 4),
          Text(
            _buildOrderLineSummary(order),
            style: NexusTextStyles.caption(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (order.status != 'Connected' && !isClosed) ...[
            const SizedBox(height: 10),
            Builder(
              builder: (context) {
                final safeStep = stepIndex < 0 ? 0 : stepIndex;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: isHalted ? 0.25 : (safeStep + 1) / 8.0,
                              minHeight: 4.5,
                              backgroundColor: NexusColors.surfaceMuted,
                              color: isHalted
                                  ? NexusColors.dangerText
                                  : NexusColors.customerAccent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isHalted
                              ? friendlyOrderStatusLabel(order.status)
                              : 'Step ${safeStep + 1} of 8',
                          style: NexusTextStyles.caption(
                            color: isHalted
                                ? NexusColors.dangerText
                                : NexusColors.customerAccent,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      orderWorkflowNextCue(order.status),
                      style: NexusTextStyles.caption(
                        color: isHalted
                            ? NexusColors.dangerText
                            : NexusColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                );
              },
            ),
          ],
          if (order.additionalChargeTotal > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: order.additionalChargePaid >= order.additionalChargeTotal
                    ? NexusColors.successBg
                    : NexusColors.warningBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(
                    order.additionalChargePaid >= order.additionalChargeTotal
                        ? CupertinoIcons.checkmark_circle_fill
                        : CupertinoIcons.exclamationmark_circle_fill,
                    size: 13,
                    color:
                        order.additionalChargePaid >= order.additionalChargeTotal
                            ? NexusColors.successText
                            : NexusColors.warningText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Extra charges: ${formatUsd(order.additionalChargeTotal)} · Paid ${formatUsd(order.additionalChargePaid)}',
                      style: NexusTextStyles.caption(
                        color: order.additionalChargePaid >=
                                order.additionalChargeTotal
                            ? NexusColors.successText
                            : NexusColors.warningText,
                      ).copyWith(fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              CopyableCodeBadge(rawCode: order.code, label: 'Order'),
              if (order.accountId != null)
                CopyableCodeBadge(
                  rawCode: order.accountId!,
                  displayCode: formatAccountId(order.accountId!),
                  label: 'Account',
                ),
            ],
          ),
          const Divider(height: 22),
          if (effectiveRating != null)
            Row(
              children: [
                for (var s = 0; s < 5; s++)
                  Icon(
                    s < effectiveRating
                        ? CupertinoIcons.star_fill
                        : CupertinoIcons.star,
                    size: 16,
                    color: NexusColors.retailAccent,
                  ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    (effectiveComment != null && effectiveComment.isNotEmpty)
                        ? effectiveComment
                        : 'Feedback recorded',
                    style: NexusTextStyles.caption(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            )
          else if (isLocallyRated)
            Row(
              children: [
                const Icon(
                  CupertinoIcons.checkmark_seal_fill,
                  size: 16,
                  color: NexusColors.successText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Feedback submitted',
                    style: NexusTextStyles.caption(
                      color: NexusColors.successText,
                    ),
                  ),
                ),
              ],
            )
          else if (order.status == 'Connected')
            NexusPrimaryButton(
              label: 'Rate Service (1–5 Stars)',
              compact: true,
              color: NexusColors.customerAccent,
              icon: CupertinoIcons.star_fill,
              onPressed: () => showFeedbackRatingSheet(
                context,
                order,
                onSubmitted: () => _markRated(order.code),
              ),
            )
          else
            Text(
              'Tap to view progress, reports & timeline',
              style: NexusTextStyles.caption(),
            ),
        ],
      ),
    );
  }

  String _buildOrderLineSummary(OrderModel order) {
    final parts = <String>[
      formatLineCount(order.connectionCount),
      _cityName(order.cityCode),
      '${formatUsd(order.snapshotPrice)}/cycle',
      if (order.requestedProductName != null) order.requestedProductName!,
    ];
    return parts.join(' · ');
  }
}
