import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:app_nexus_service/core/data/nexus_models.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/bento_card.dart';
import 'package:app_nexus_service/core/widgets/nexus_sheet_helpers.dart';
import 'package:app_nexus_service/core/widgets/page_header.dart';
import 'package:app_nexus_service/core/widgets/status_pill.dart';
import 'package:app_nexus_service/features/shared/order_detail_sheet.dart';
import 'package:app_nexus_service/features/shared/workflow_evidence_widgets.dart';

/// Role-scoped Connection Lifecycle screen shared by Technical (request-only)
/// and Tech-Lead (direct execution + request approval/rejection).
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
  String _view = 'connections'; // connections | requests
  String _filter = 'ALL';
  String _serviceTypeFilter = 'ALL'; // ALL | B | D | T
  String _requestStatusFilter = 'ALL';
  String _requestActionFilter = 'ALL'; // ALL | Suspend | Reactivate | Terminate
  bool _overdueOnly = false;
  final _searchController = TextEditingController();
  final _requestSearchController = TextEditingController();
  Timer? _searchDebounce;
  String _query = '';
  String _requestQuery = '';
  List<ConnectionModel> _connections = const [];
  List<ConnectionLifecycleRequestModel> _requests = const [];
  Map<String, String> _cityNames = const {};
  bool _loading = true;
  bool _refreshingFilter = false;
  String? _error;
  int _loadSeq = 0;
  int? _lastDataVersion;
  String? _lastUsername;
  bool _scheduledLoad = false;

  Color get _accent => widget.role.accent;
  bool get _isTechLead => widget.role == NexusRole.techLead;
  bool get _hidePricing => true;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _requestSearchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    final normalized = value.length > 120 ? value.substring(0, 120) : value;
    setState(() => _query = normalized);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _loadData(fromFilterToggle: true);
    });
  }

  void _resetFilters() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _filter = 'ALL';
      _serviceTypeFilter = 'ALL';
      _overdueOnly = false;
      _query = '';
    });
    _loadData(fromFilterToggle: true);
  }

  void _resetRequestFilters() {
    _requestSearchController.clear();
    setState(() {
      _requestStatusFilter = 'ALL';
      _requestActionFilter = 'ALL';
      _requestQuery = '';
    });
  }

  String _resolveCityName(String cityCode) {
    final live = _cityNames[cityCode];
    if (live != null && live.isNotEmpty) return live;
    return 'City $cityCode';
  }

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
      _searchDebounce?.cancel();
      if (_connections.isNotEmpty ||
          _requests.isNotEmpty ||
          _cityNames.isNotEmpty ||
          _loading ||
          _error != null ||
          _query.isNotEmpty ||
          _requestQuery.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _searchController.clear();
          _requestSearchController.clear();
          setState(() {
            _connections = const [];
            _requests = const [];
            _cityNames = const {};
            _query = '';
            _requestQuery = '';
            _serviceTypeFilter = 'ALL';
            _requestActionFilter = 'ALL';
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
            _searchDebounce?.cancel();
            _searchController.clear();
            _requestSearchController.clear();
            setState(() {
              _connections = const [];
              _requests = const [];
              _cityNames = const {};
              _query = '';
              _requestQuery = '';
              _view = 'connections';
              _filter = 'ALL';
              _serviceTypeFilter = 'ALL';
              _overdueOnly = false;
              _requestStatusFilter = 'ALL';
              _requestActionFilter = 'ALL';
              _loading = true;
              _error = null;
            });
          }
          _loadData();
        });
      }
    }
  }

  Future<void> _loadData({bool fromFilterToggle = false}) async {
    final controller = NexusScope.read(context);
    if (!controller.isAuthenticated || controller.role != widget.role) {
      return;
    }
    final seq = ++_loadSeq;
    if (mounted) {
      if ((_connections.isEmpty && _requests.isEmpty || _error != null) &&
          !_loading &&
          !fromFilterToggle) {
        setState(() {
          _loading = true;
          _error = null;
        });
      } else if (fromFilterToggle) {
        setState(() {
          _refreshingFilter = true;
          _error = null;
        });
      }
    }
    try {
      final repo = controller.repository;
      final trimmedQuery = _query.trim();
      final cappedQuery = trimmedQuery.length > 120
          ? trimmedQuery.substring(0, 120)
          : trimmedQuery;
      final results = await Future.wait([
        repo.listConnections(
          overdueOnly: _overdueOnly,
          status: _filter == 'ALL' ? null : _filter,
          serviceType:
              _serviceTypeFilter == 'ALL' ? null : _serviceTypeFilter,
          query: cappedQuery.isEmpty ? null : cappedQuery,
        ),
        repo.listLifecycleRequests(),
        if (_cityNames.isEmpty)
          repo.listCities().catchError((_) => const <CityModel>[])
        else
          Future.value(const <CityModel>[]),
      ]);
      if (!mounted || seq != _loadSeq) return;
      final connections = results[0] as List<ConnectionModel>;
      final requests = results[1] as List<ConnectionLifecycleRequestModel>;
      final cities = results[2] as List<CityModel>;
      setState(() {
        _connections = connections;
        _requests = requests;
        if (cities.isNotEmpty) {
          _cityNames = {for (final c in cities) c.code: c.name};
        }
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

  // --- Connection Detail & Order Reports ---

  void _openConnectionDetailSheet(
    ConnectionModel conn,
    ConnectionLifecycleRequestModel? pendingReq,
  ) {
    showNexusBottomSheet<void>(
      context,
      title: formatAccountId(conn.accountId),
      subtitle: '${conn.customerName} · ${conn.planName}',
      child: _ConnectionDetailSheet(
        connection: conn,
        cityName: _resolveCityName(conn.cityCode),
        pendingReq: pendingReq,
        isTechLead: _isTechLead,
        accentColor: _accent,
        onOpenOrderReports: (wf) {
          if (!mounted) return;
          showOrderDetailSheet(
            context,
            wf.order,
            connection: conn,
            fetchLiveDetail: true,
            hidePricing: _hidePricing,
          );
        },
        onApprovePending: pendingReq != null
            ? () {
                Navigator.of(context, rootNavigator: true).pop();
                _openReviewRequestSheet(pendingReq, approve: true);
              }
            : null,
        onRejectPending: pendingReq != null
            ? () {
                Navigator.of(context, rootNavigator: true).pop();
                _openReviewRequestSheet(pendingReq, approve: false);
              }
            : null,
        onDirectSuspend: _isTechLead && pendingReq == null
            ? () {
                Navigator.of(context, rootNavigator: true).pop();
                _openSuspendSheet(conn);
              }
            : null,
        onDirectReactivate: _isTechLead && pendingReq == null
            ? () {
                Navigator.of(context, rootNavigator: true).pop();
                _openReactivateSheet(conn);
              }
            : null,
        onDirectTerminate: _isTechLead && pendingReq == null
            ? () {
                Navigator.of(context, rootNavigator: true).pop();
                _openTerminateSheet(conn);
              }
            : null,
        onRequestAction: !_isTechLead && pendingReq == null && conn.id != null
            ? (action) {
                Navigator.of(context, rootNavigator: true).pop();
                _openSubmitRequestSheet(conn, action);
              }
            : null,
      ),
    );
  }

  // --- Tech-Lead direct execution handlers (NEVER invoked for Technical) ---

  void _openReactivateSheet(ConnectionModel conn) {
    if (!_isTechLead) return;
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Reactivate Connection',
      subtitle: '${formatAccountId(conn.accountId)} · ${conn.customerName}',
      child: _ReactivateConnectionSheet(
        connection: conn,
        accentColor: _accent,
        onReactivated: () {
          if (mounted) {
            showNexusToast(
              context,
              'Reactivated ${formatAccountId(conn.accountId)}',
              rootOverlay: rootOverlay,
            );
          }
        },
      ),
    );
  }

  void _openSuspendSheet(ConnectionModel conn) {
    if (!_isTechLead) return;
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Suspend Connection',
      subtitle: '${formatAccountId(conn.accountId)} · ${conn.customerName}',
      child: _LifecycleActionSheet(
        bannerTitle: 'Temporary Service Suspension',
        bannerMessage:
            'Suspending immediately disconnects service access. The line moves to Suspended status.',
        bannerBg: NexusColors.warningBg,
        bannerFg: NexusColors.warningText,
        bannerIcon: CupertinoIcons.exclamationmark_triangle_fill,
        summaryRows: [
          ('Account ID', formatAccountId(conn.accountId), true),
          ('Customer', conn.customerName, false),
          ('Plan', conn.planName, false),
        ],
        fieldLabel: 'Suspension Reason (Required)',
        hintText: 'e.g., Non-payment hold, seasonal customer request...',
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
    if (!_isTechLead) return;
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Terminate Connection',
      subtitle:
          '${formatAccountId(conn.accountId)} · Permanent disconnection',
      child: _LifecycleActionSheet(
        bannerTitle: 'Irreversible Action',
        bannerMessage:
            'Terminating permanently closes this subscriber line and cannot be undone.',
        bannerBg: NexusColors.dangerBg,
        bannerFg: NexusColors.dangerText,
        bannerIcon: CupertinoIcons.xmark_octagon_fill,
        summaryRows: [
          ('Account ID', formatAccountId(conn.accountId), true),
          ('Customer', conn.customerName, false),
          ('Deposit Settlement', 'Billing handles separately', false),
        ],
        footerNotice:
            'Billing handles any refundable security deposit disbursement separately after closure. Unpaid dues and equipment fees remain billed separately.',
        fieldLabel: 'Termination Note (Optional)',
        hintText: 'e.g., Subscriber requested account closure...',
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
              'Terminated ${formatAccountId(conn.accountId)}',
              rootOverlay: rootOverlay,
            );
          }
        },
      ),
    );
  }

  // --- Technical request submission handler ---

  void _openSubmitRequestSheet(ConnectionModel conn, String action) {
    if (_isTechLead) return;
    final connectionId = conn.id;
    if (connectionId == null) {
      showNexusToast(
        context,
        'Connection details are still loading. Pull to refresh and try again.',
        isError: true,
      );
      return;
    }
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    showNexusBottomSheet<void>(
      context,
      title: 'Request $action',
      subtitle: '${formatAccountId(conn.accountId)} · ${conn.customerName}',
      child: _SubmitLifecycleRequestSheet(
        connection: conn,
        connectionId: connectionId,
        action: action,
        accentColor: _accent,
        onSubmitted: (created) {
          if (mounted) {
            showNexusToast(
              context,
              '${created.action} request #${created.id} submitted for Tech-Lead review',
              rootOverlay: rootOverlay,
            );
          }
        },
      ),
    );
  }

  // --- Tech-Lead request approval/rejection handlers ---

  void _openReviewRequestSheet(
    ConnectionLifecycleRequestModel request, {
    required bool approve,
  }) {
    if (!_isTechLead) return;
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);
    final displayAccount = request.accountId != null &&
            request.accountId!.isNotEmpty
        ? formatAccountId(request.accountId!)
        : 'CONN-${request.connectionId}';
    showNexusBottomSheet<void>(
      context,
      title:
          '${approve ? 'Approve' : 'Reject'} ${request.action} #${request.id}',
      subtitle: '$displayAccount · ${request.customerName}',
      child: _ReviewLifecycleRequestSheet(
        request: request,
        approve: approve,
        accentColor: _accent,
        onReviewed: (updated) {
          if (mounted) {
            showNexusToast(
              context,
              approve
                  ? 'Approved ${updated.action.toLowerCase()} request #${updated.id}'
                  : 'Rejected ${updated.action.toLowerCase()} request #${updated.id}',
              isError: !approve,
              rootOverlay: rootOverlay,
            );
          }
        },
      ),
    );
  }

  void _openRequestDetailSheet(ConnectionLifecycleRequestModel request) {
    final displayAccount = request.accountId != null &&
            request.accountId!.isNotEmpty
        ? formatAccountId(request.accountId!)
        : 'CONN-${request.connectionId}';
    showNexusBottomSheet<void>(
      context,
      title: 'Request #${request.id}',
      subtitle: '$displayAccount · ${request.customerName}',
      child: _LifecycleRequestDetailSheet(
        request: request,
        canReview: _isTechLead && request.status == 'Pending',
        accentColor: _accent,
        onApprove: () {
          Navigator.of(context, rootNavigator: true).pop();
          _openReviewRequestSheet(request, approve: true);
        },
        onReject: () {
          Navigator.of(context, rootNavigator: true).pop();
          _openReviewRequestSheet(request, approve: false);
        },
      ),
    );
  }

  ConnectionLifecycleRequestModel? _findPendingRequest(
    ConnectionModel conn,
    Map<int, ConnectionLifecycleRequestModel> byId,
    Map<String, ConnectionLifecycleRequestModel> byAccountId,
  ) {
    if (conn.id != null) {
      final hit = byId[conn.id!];
      if (hit != null) return hit;
    }
    return byAccountId[conn.accountId];
  }

  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
  }) {
    final readable = NexusColors.readableAccent(_accent);
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      shape: const StadiumBorder(),
      backgroundColor: NexusColors.surface,
      selectedColor: _accent.withValues(alpha: 0.14),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      side: BorderSide(
        color: selected
            ? readable.withValues(alpha: 0.45)
            : NexusColors.borderSubtle,
      ),
      labelStyle: NexusTextStyles.caption(
        color: selected ? readable : NexusColors.textSecondary,
      ).copyWith(fontWeight: selected ? FontWeight.w700 : FontWeight.w600),
      onSelected: (_) => onSelected(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingRequests =
        _requests.where((r) => r.status == 'Pending').toList();
    final pendingCount = pendingRequests.length;
    final pendingById = <int, ConnectionLifecycleRequestModel>{
      for (final r in pendingRequests) r.connectionId: r,
    };
    final pendingByAccountId = <String, ConnectionLifecycleRequestModel>{
      for (final r in pendingRequests)
        if (r.accountId != null && r.accountId!.isNotEmpty) r.accountId!: r,
    };

    final items = _connections.where((c) {
      if (_filter != 'ALL' && c.status != _filter) return false;
      if (_serviceTypeFilter != 'ALL' && c.type.code != _serviceTypeFilter) {
        return false;
      }
      return true;
    }).toList();
    final trimmedQuery = _query.trim();
    final hasActiveFilter = _filter != 'ALL' ||
        _serviceTypeFilter != 'ALL' ||
        _overdueOnly ||
        trimmedQuery.isNotEmpty;

    final reqNeedle = _requestQuery.trim().toLowerCase();
    final filteredRequests = _requests.where((r) {
      if (_requestStatusFilter != 'ALL' && r.status != _requestStatusFilter) {
        return false;
      }
      if (_requestActionFilter != 'ALL' && r.action != _requestActionFilter) {
        return false;
      }
      if (reqNeedle.isEmpty) return true;
      return '${r.id}'.contains(reqNeedle) ||
          (r.accountId?.toLowerCase().contains(reqNeedle) ?? false) ||
          r.customerName.toLowerCase().contains(reqNeedle) ||
          r.planName.toLowerCase().contains(reqNeedle) ||
          r.action.toLowerCase().contains(reqNeedle) ||
          (r.reason?.toLowerCase().contains(reqNeedle) ?? false) ||
          (r.requestedByName?.toLowerCase().contains(reqNeedle) ?? false) ||
          (r.reviewedByName?.toLowerCase().contains(reqNeedle) ?? false);
    }).toList();
    final hasActiveRequestFilter = _requestStatusFilter != 'ALL' ||
        _requestActionFilter != 'ALL' ||
        reqNeedle.isNotEmpty;

    return WorkflowRefreshScrollBody(
      onRefresh: _loadData,
      accentColor: _accent,
      children: [
        NexusPageHeader(
          title: 'Lines',
          subtitle: _isTechLead
              ? 'Manage Lines & Approve Requests'
              : 'Inspect Lines & Submit Requests',
          role: widget.role,
        ),
        NexusSegmentedPill<String>(
          values: const ['connections', 'requests'],
          selected: _view,
          accentColor: _accent,
          labelBuilder: (v) => switch (v) {
            'connections' => 'Connections',
            _ => pendingCount > 0 ? 'Requests ($pendingCount)' : 'Requests',
          },
          onChanged: (v) {
            if (v == _view) return;
            setState(() => _view = v);
          },
        ),
        const SizedBox(height: 12),
        if (_view == 'connections') ...[
          BentoCard(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: TextField(
              controller: _searchController,
              maxLength: 120,
              textInputAction: TextInputAction.search,
              onChanged: _onSearchChanged,
              onSubmitted: (_) {
                FocusManager.instance.primaryFocus?.unfocus();
                _searchDebounce?.cancel();
                _loadData(fromFilterToggle: true);
              },
              decoration: InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: 'Search account, order, customer, city...',
                prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(
                          CupertinoIcons.clear_circled_solid,
                          size: 18,
                        ),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                          _searchDebounce?.cancel();
                          _loadData(fromFilterToggle: true);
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
              'Active',
              'TemporarilyInactive',
              'PermanentlyInactive',
            ],
            selected: _filter,
            accentColor: _accent,
            labelBuilder: (v) => switch (v) {
              'ALL' => 'All',
              'Active' => 'Active',
              'TemporarilyInactive' => 'Suspended',
              _ => 'Terminated',
            },
            onChanged: (v) {
              if (v == _filter) return;
              setState(() => _filter = v);
              _loadData(fromFilterToggle: true);
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in const [
                ('ALL', 'All'),
                ('B', 'Broadband'),
                ('D', 'Dial-Up'),
                ('T', 'Landline'),
              ])
                _buildFilterChip(
                  label: entry.$2,
                  selected: _serviceTypeFilter == entry.$1,
                  onSelected: () {
                    if (_serviceTypeFilter == entry.$1) return;
                    setState(() => _serviceTypeFilter = entry.$1);
                    _loadData(fromFilterToggle: true);
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilterChip(
                label: const Text('Overdue Only'),
                selected: _overdueOnly,
                shape: const StadiumBorder(),
                backgroundColor: NexusColors.surface,
                selectedColor: NexusColors.dangerBg,
                checkmarkColor: NexusColors.dangerText,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                materialTapTargetSize: MaterialTapTargetSize.padded,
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
                  _loadData(fromFilterToggle: true);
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
              onRetry: _loadData,
            )
          else if (items.isEmpty)
            BentoEmptyCard(
              icon: CupertinoIcons.antenna_radiowaves_left_right,
              iconColor: NexusColors.readableAccent(_accent),
              iconBackground: _accent.withValues(alpha: 0.12),
              title: trimmedQuery.isNotEmpty
                  ? 'No matching connections'
                  : (_overdueOnly
                      ? 'No overdue connections match this filter.'
                      : 'No connections match this filter.'),
              subtitle: trimmedQuery.isNotEmpty
                  ? 'No connections match "$trimmedQuery".'
                  : 'Try another status, service type, or clear the overdue filter.',
              action: hasActiveFilter
                  ? NexusSecondaryButton(
                      label: 'Reset Filters',
                      compact: true,
                      foregroundColor: _accent,
                      onPressed: _resetFilters,
                    )
                  : null,
            )
          else
            for (final conn in items) ...[
              _buildConnectionCard(
                conn,
                pendingReq: _findPendingRequest(
                  conn,
                  pendingById,
                  pendingByAccountId,
                ),
              ),
              const SizedBox(height: 12),
            ],
        ] else ...[
          BentoCard(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            child: TextField(
              controller: _requestSearchController,
              maxLength: 120,
              textInputAction: TextInputAction.search,
              onChanged: (value) => setState(() => _requestQuery = value),
              onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
              decoration: InputDecoration(
                filled: false,
                fillColor: Colors.transparent,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                counterText: '',
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                hintText: 'Search account, customer, requester...',
                prefixIcon: const Icon(CupertinoIcons.search, size: 18),
                suffixIcon: _requestQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(
                          CupertinoIcons.clear_circled_solid,
                          size: 18,
                        ),
                        onPressed: () {
                          _requestSearchController.clear();
                          setState(() => _requestQuery = '');
                        },
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 10),
          NexusSegmentedPill<String>(
            values: const ['ALL', 'Pending', 'Approved', 'Rejected'],
            selected: _requestStatusFilter,
            accentColor: _accent,
            labelBuilder: (v) => switch (v) {
              'ALL' => 'All',
              'Pending' =>
                pendingCount > 0 ? 'Pending ($pendingCount)' : 'Pending',
              'Approved' => 'Approved',
              _ => 'Rejected',
            },
            onChanged: (v) {
              if (v == _requestStatusFilter) return;
              setState(() => _requestStatusFilter = v);
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in const [
                ('ALL', 'All'),
                ('Suspend', 'Suspend'),
                ('Reactivate', 'Reactivate'),
                ('Terminate', 'Terminate'),
              ])
                _buildFilterChip(
                  label: entry.$2,
                  selected: _requestActionFilter == entry.$1,
                  onSelected: () {
                    if (_requestActionFilter == entry.$1) return;
                    setState(() => _requestActionFilter = entry.$1);
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (hasActiveRequestFilter)
                Flexible(
                  child: TextButton.icon(
                    onPressed: _resetRequestFilters,
                    style: TextButton.styleFrom(
                      foregroundColor: NexusColors.readableAccent(_accent),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: const Size(44, 34),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(
                      CupertinoIcons.arrow_counterclockwise,
                      size: 14,
                    ),
                    label: const Text(
                      'Reset Filters',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              const Spacer(),
              if (!_loading && _error == null)
                Text(
                  '${filteredRequests.length} shown',
                  style: NexusTextStyles.caption(),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            const BentoLoadingCard()
          else if (_error != null)
            BentoErrorCard(
              title: 'Unable to load requests',
              message: _error!,
              onRetry: _loadData,
            )
          else if (filteredRequests.isEmpty)
            BentoEmptyCard(
              icon: CupertinoIcons.doc_text,
              iconColor: NexusColors.readableAccent(_accent),
              iconBackground: _accent.withValues(alpha: 0.12),
              title: hasActiveRequestFilter
                  ? 'No matching requests'
                  : 'No lifecycle requests',
              subtitle: hasActiveRequestFilter
                  ? 'No requests match your current status, action, or search filters.'
                  : (_isTechLead
                      ? 'Suspend, reactivation, and termination requests submitted by staff appear here.'
                      : 'Use Connections to submit Suspend, Reactivate, or Terminate requests for Tech-Lead review.'),
              action: hasActiveRequestFilter
                  ? NexusSecondaryButton(
                      label: 'Reset Filters',
                      compact: true,
                      foregroundColor: _accent,
                      onPressed: _resetRequestFilters,
                    )
                  : null,
            )
          else
            for (final req in filteredRequests) ...[
              _LifecycleRequestCard(
                request: req,
                canReview: _isTechLead && req.status == 'Pending',
                accentColor: _accent,
                onTap: () => _openRequestDetailSheet(req),
                onApprove: () => _openReviewRequestSheet(req, approve: true),
                onReject: () => _openReviewRequestSheet(req, approve: false),
              ),
              const SizedBox(height: 12),
            ],
        ],
      ],
    );
  }

  Widget _buildConnectionCard(
    ConnectionModel conn, {
    required ConnectionLifecycleRequestModel? pendingReq,
  }) {
    final canTechnicalRequest = pendingReq == null && conn.id != null;
    final requesterRole = (pendingReq?.requestedByRole ?? '').trim();
    final requesterLabel = pendingReq == null
        ? ''
        : '${pendingReq.requestedByName ?? 'Staff'}${requesterRole.isNotEmpty ? ' ($requesterRole)' : ''}';
    final pendingReason = (pendingReq?.reason ?? '').trim();

    return BentoCard(
      onTap: () => _openConnectionDetailSheet(conn, pendingReq),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: conn.type),
              StatusPill.forStatus(conn.status),
              if (pendingReq != null)
                StatusPill(
                  label: 'Pending ${pendingReq.action}',
                  textColor: NexusColors.warningText,
                  backgroundColor: NexusColors.warningBg,
                  showDot: true,
                ),
              if (conn.isOverdue) StatusPill.forStatus('Overdue'),
            ],
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
          CopyableCodeBadge(
            rawCode: conn.accountId,
            displayCode: formatAccountId(conn.accountId),
          ),
          const SizedBox(height: 6),
          Text(
            '${conn.orderCode} · ${_resolveCityName(conn.cityCode)}',
            style: NexusTextStyles.caption(
              color: NexusColors.textSecondary,
            ).copyWith(fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            [
              conn.planName,
              if (conn.equipmentName.trim().isNotEmpty)
                conn.equipmentName.trim(),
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
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (pendingReq != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: NexusColors.warningBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: NexusColors.warningText.withValues(alpha: 0.25),
                  width: 0.8,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      CupertinoIcons.clock_fill,
                      size: 14,
                      color: NexusColors.warningText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pending ${pendingReq.action} #${pendingReq.id} · By $requesterLabel',
                          style: NexusTextStyles.caption(
                            color: NexusColors.warningText,
                          ).copyWith(fontWeight: FontWeight.w600),
                        ),
                        if (pendingReason.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            '"$pendingReason"',
                            style: NexusTextStyles.caption(
                              color: NexusColors.warningText,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (conn.status == 'PermanentlyInactive')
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
                      'Connection terminated · Billing handles deposit settlement (${friendlyRefundStatusLabel(conn.refundStatus)}).',
                      style: NexusTextStyles.caption(
                        color: NexusColors.neutralPurpleText,
                      ).copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            )
          else if (_isTechLead && pendingReq != null)
            Row(
              children: [
                Expanded(
                  child: NexusPrimaryButton(
                    label: 'Approve ${pendingReq.action}',
                    compact: true,
                    color: pendingReq.action == 'Terminate'
                        ? NexusColors.dangerText
                        : _accent,
                    icon: CupertinoIcons.checkmark_circle_fill,
                    onPressed: () =>
                        _openReviewRequestSheet(pendingReq, approve: true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: NexusSecondaryButton(
                    label: 'Reject',
                    compact: true,
                    foregroundColor: NexusColors.dangerText,
                    icon: CupertinoIcons.xmark_circle,
                    onPressed: () =>
                        _openReviewRequestSheet(pendingReq, approve: false),
                  ),
                ),
              ],
            )
          else if (_isTechLead) ...[
            if (conn.status == 'Active')
              Row(
                children: [
                  Expanded(
                    child: NexusSecondaryButton(
                      label: 'Suspend',
                      compact: true,
                      foregroundColor: NexusColors.warningText,
                      icon: CupertinoIcons.pause_circle,
                      onPressed: () => _openSuspendSheet(conn),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NexusSecondaryButton(
                      label: 'Terminate',
                      compact: true,
                      foregroundColor: NexusColors.dangerText,
                      icon: CupertinoIcons.xmark_octagon,
                      onPressed: () => _openTerminateSheet(conn),
                    ),
                  ),
                ],
              )
            else if (conn.status == 'TemporarilyInactive')
              Row(
                children: [
                  Expanded(
                    child: NexusPrimaryButton(
                      label: 'Reactivate',
                      compact: true,
                      color: _accent,
                      icon: CupertinoIcons.play_circle_fill,
                      onPressed: () => _openReactivateSheet(conn),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NexusSecondaryButton(
                      label: 'Terminate',
                      compact: true,
                      foregroundColor: NexusColors.dangerText,
                      icon: CupertinoIcons.xmark_octagon,
                      onPressed: () => _openTerminateSheet(conn),
                    ),
                  ),
                ],
              ),
          ] else ...[
            if (conn.status == 'Active')
              Row(
                children: [
                  Expanded(
                    child: NexusSecondaryButton(
                      label: 'Request Suspend',
                      compact: true,
                      foregroundColor: NexusColors.warningText,
                      icon: CupertinoIcons.pause_circle,
                      onPressed: canTechnicalRequest
                          ? () => _openSubmitRequestSheet(conn, 'Suspend')
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NexusSecondaryButton(
                      label: 'Request Terminate',
                      compact: true,
                      foregroundColor: NexusColors.dangerText,
                      icon: CupertinoIcons.xmark_octagon,
                      onPressed: canTechnicalRequest
                          ? () => _openSubmitRequestSheet(conn, 'Terminate')
                          : null,
                    ),
                  ),
                ],
              )
            else if (conn.status == 'TemporarilyInactive')
              Row(
                children: [
                  Expanded(
                    child: NexusPrimaryButton(
                      label: 'Request Reactivate',
                      compact: true,
                      color: _accent,
                      icon: CupertinoIcons.play_circle_fill,
                      onPressed: canTechnicalRequest
                          ? () => _openSubmitRequestSheet(conn, 'Reactivate')
                          : null,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NexusSecondaryButton(
                      label: 'Request Terminate',
                      compact: true,
                      foregroundColor: NexusColors.dangerText,
                      icon: CupertinoIcons.xmark_octagon,
                      onPressed: canTechnicalRequest
                          ? () => _openSubmitRequestSheet(conn, 'Terminate')
                          : null,
                    ),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _ConnectionDetailSheet extends StatefulWidget {
  const _ConnectionDetailSheet({
    required this.connection,
    required this.cityName,
    required this.pendingReq,
    required this.isTechLead,
    required this.accentColor,
    required this.onOpenOrderReports,
    this.onApprovePending,
    this.onRejectPending,
    this.onDirectSuspend,
    this.onDirectReactivate,
    this.onDirectTerminate,
    this.onRequestAction,
  });

  final ConnectionModel connection;
  final String cityName;
  final ConnectionLifecycleRequestModel? pendingReq;
  final bool isTechLead;
  final Color accentColor;
  final ValueChanged<OrderWorkflowModel> onOpenOrderReports;
  final VoidCallback? onApprovePending;
  final VoidCallback? onRejectPending;
  final VoidCallback? onDirectSuspend;
  final VoidCallback? onDirectReactivate;
  final VoidCallback? onDirectTerminate;
  final ValueChanged<String>? onRequestAction;

  @override
  State<_ConnectionDetailSheet> createState() => _ConnectionDetailSheetState();
}

class _ConnectionDetailSheetState extends State<_ConnectionDetailSheet> {
  bool _loadingReports = false;

  Future<void> _openOrderReports() async {
    if (_loadingReports) return;
    final controller = NexusScope.read(context);
    setState(() => _loadingReports = true);
    try {
      final wf =
          await controller.repository.getOrderWorkflow(widget.connection.orderCode);
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onOpenOrderReports(wf);
    } catch (e) {
      if (mounted) {
        showNexusToast(context, friendlyWorkflowError(e), isError: true);
      }
    } finally {
      if (mounted) setState(() => _loadingReports = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final conn = widget.connection;
    final pendingReq = widget.pendingReq;
    final requesterRole = (pendingReq?.requestedByRole ?? '').trim();
    final requesterLabel = pendingReq == null
        ? ''
        : '${pendingReq.requestedByName ?? 'Staff'}${requesterRole.isNotEmpty ? ' ($requesterRole)' : ''}';
    final pendingReason = (pendingReq?.reason ?? '').trim();

    return PopScope(
      canPop: !_loadingReports,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pendingReq != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: NexusColors.warningBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: NexusColors.warningText.withValues(alpha: 0.28),
                  width: 0.8,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      CupertinoIcons.clock_fill,
                      size: 16,
                      color: NexusColors.warningText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pending ${pendingReq.action} Request #${pendingReq.id}',
                          style: NexusTextStyles.caption(
                            color: NexusColors.warningText,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Requested by $requesterLabel${pendingReason.isNotEmpty ? ' — "$pendingReason"' : ''}.',
                          style: NexusTextStyles.caption(
                            color: NexusColors.warningText,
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
          if (conn.isOverdue) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: NexusColors.dangerBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: NexusColors.dangerText.withValues(alpha: 0.28),
                  width: 0.8,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      CupertinoIcons.exclamationmark_circle_fill,
                      size: 16,
                      color: NexusColors.dangerText,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Account Overdue · This subscriber connection has past-due unpaid invoices.',
                      style: NexusTextStyles.caption(
                        color: NexusColors.dangerText,
                      ).copyWith(fontWeight: FontWeight.w600),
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
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ServiceTypeBadge(type: conn.type),
                    StatusPill.forStatus(conn.status),
                    if (conn.isOverdue) StatusPill.forStatus('Overdue'),
                  ],
                ),
                const Divider(height: 20),
                _DetailRow(
                  'Account ID',
                  formatAccountId(conn.accountId),
                  isMono: true,
                ),
                const SizedBox(height: 6),
                _DetailRow('Order Code', conn.orderCode, isMono: true),
                const SizedBox(height: 6),
                _DetailRow('Customer', conn.customerName),
                const SizedBox(height: 6),
                _DetailRow(
                  'Phone',
                  conn.customerPhone.isNotEmpty ? conn.customerPhone : '—',
                  isMono: true,
                ),
                const SizedBox(height: 6),
                _DetailRow(
                  'Service Plan',
                  '${conn.planName} · ${formatLineCount(conn.connectionCount)}',
                ),
                const SizedBox(height: 6),
                _DetailRow('City', widget.cityName),
                const SizedBox(height: 6),
                _DetailRow(
                  'Equipment',
                  conn.equipmentName.trim().isNotEmpty
                      ? conn.equipmentName.trim()
                      : 'None',
                ),
                const SizedBox(height: 6),
                _DetailRow(
                  'Activated At',
                  formatLocalTimestamp(conn.activatedAt),
                ),
                if (conn.status == 'TemporarilyInactive') ...[
                  const SizedBox(height: 6),
                  _DetailRow(
                    'Suspend Reason',
                    (conn.suspendReason ?? '').trim().isNotEmpty
                        ? conn.suspendReason!.trim()
                        : '—',
                  ),
                  const SizedBox(height: 6),
                  _DetailRow(
                    'Suspended At',
                    formatLocalTimestamp(conn.suspendedAt),
                  ),
                ],
                if (conn.status == 'PermanentlyInactive') ...[
                  const SizedBox(height: 6),
                  _DetailRow(
                    'Terminated At',
                    formatLocalTimestamp(conn.terminatedAt),
                  ),
                  const SizedBox(height: 6),
                  _DetailRow(
                    'Refund Status',
                    friendlyRefundStatusLabel(conn.refundStatus),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          NexusPrimaryButton(
            label: 'View Order Reports',
            isLoading: _loadingReports,
            color: widget.accentColor,
            icon: CupertinoIcons.doc_text_search,
            onPressed: _loadingReports ? null : _openOrderReports,
          ),
          if (conn.status != 'PermanentlyInactive') ...[
            if (widget.isTechLead &&
                pendingReq != null &&
                widget.onApprovePending != null &&
                widget.onRejectPending != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: NexusPrimaryButton(
                      label: 'Approve ${pendingReq.action}',
                      compact: true,
                      color: pendingReq.action == 'Terminate'
                          ? NexusColors.dangerText
                          : widget.accentColor,
                      icon: CupertinoIcons.checkmark_circle_fill,
                      onPressed:
                          _loadingReports ? null : widget.onApprovePending,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NexusSecondaryButton(
                      label: 'Reject',
                      compact: true,
                      foregroundColor: NexusColors.dangerText,
                      icon: CupertinoIcons.xmark_circle,
                      onPressed:
                          _loadingReports ? null : widget.onRejectPending,
                    ),
                  ),
                ],
              ),
            ] else if (widget.isTechLead && pendingReq == null) ...[
              const SizedBox(height: 10),
              if (conn.status == 'Active')
                Row(
                  children: [
                    Expanded(
                      child: NexusSecondaryButton(
                        label: 'Suspend',
                        compact: true,
                        foregroundColor: NexusColors.warningText,
                        icon: CupertinoIcons.pause_circle,
                        onPressed:
                            _loadingReports ? null : widget.onDirectSuspend,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: NexusSecondaryButton(
                        label: 'Terminate',
                        compact: true,
                        foregroundColor: NexusColors.dangerText,
                        icon: CupertinoIcons.xmark_octagon,
                        onPressed:
                            _loadingReports ? null : widget.onDirectTerminate,
                      ),
                    ),
                  ],
                )
              else if (conn.status == 'TemporarilyInactive')
                Row(
                  children: [
                    Expanded(
                      child: NexusSecondaryButton(
                        label: 'Reactivate',
                        compact: true,
                        foregroundColor: widget.accentColor,
                        icon: CupertinoIcons.play_circle,
                        onPressed:
                            _loadingReports ? null : widget.onDirectReactivate,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: NexusSecondaryButton(
                        label: 'Terminate',
                        compact: true,
                        foregroundColor: NexusColors.dangerText,
                        icon: CupertinoIcons.xmark_octagon,
                        onPressed:
                            _loadingReports ? null : widget.onDirectTerminate,
                      ),
                    ),
                  ],
                ),
            ] else if (!widget.isTechLead &&
                widget.onRequestAction != null) ...[
              const SizedBox(height: 10),
              if (conn.status == 'Active')
                Row(
                  children: [
                    Expanded(
                      child: NexusSecondaryButton(
                        label: 'Request Suspend',
                        compact: true,
                        foregroundColor: NexusColors.warningText,
                        icon: CupertinoIcons.pause_circle,
                        onPressed: _loadingReports
                            ? null
                            : () => widget.onRequestAction!('Suspend'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: NexusSecondaryButton(
                        label: 'Request Terminate',
                        compact: true,
                        foregroundColor: NexusColors.dangerText,
                        icon: CupertinoIcons.xmark_octagon,
                        onPressed: _loadingReports
                            ? null
                            : () => widget.onRequestAction!('Terminate'),
                      ),
                    ),
                  ],
                )
              else if (conn.status == 'TemporarilyInactive')
                Row(
                  children: [
                    Expanded(
                      child: NexusSecondaryButton(
                        label: 'Request Reactivate',
                        compact: true,
                        foregroundColor: widget.accentColor,
                        icon: CupertinoIcons.play_circle,
                        onPressed: _loadingReports
                            ? null
                            : () => widget.onRequestAction!('Reactivate'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: NexusSecondaryButton(
                        label: 'Request Terminate',
                        compact: true,
                        foregroundColor: NexusColors.dangerText,
                        icon: CupertinoIcons.xmark_octagon,
                        onPressed: _loadingReports
                            ? null
                            : () => widget.onRequestAction!('Terminate'),
                      ),
                    ),
                  ],
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ReactivateConnectionSheet extends StatefulWidget {
  const _ReactivateConnectionSheet({
    required this.connection,
    required this.accentColor,
    required this.onReactivated,
  });

  final ConnectionModel connection;
  final Color accentColor;
  final VoidCallback onReactivated;

  @override
  State<_ReactivateConnectionSheet> createState() =>
      _ReactivateConnectionSheetState();
}

class _ReactivateConnectionSheetState
    extends State<_ReactivateConnectionSheet> {
  bool _submitting = false;

  Future<void> _confirm() async {
    if (_submitting) return;
    final controller = NexusScope.read(context);
    setState(() => _submitting = true);
    try {
      await controller.repository
          .reactivateConnection(widget.connection.accountId);
      controller.notifyDataChanged();
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onReactivated();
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
    final conn = widget.connection;
    final prevReason = (conn.suspendReason ?? '').trim();

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: NexusColors.infoBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: NexusColors.infoText.withValues(alpha: 0.28),
                width: 0.8,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    CupertinoIcons.info_circle_fill,
                    size: 16,
                    color: NexusColors.infoText,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Restore this subscriber connection to Active status? The previous suspension reason will be cleared and service restored immediately.',
                    style: NexusTextStyles.caption(
                      color: NexusColors.infoText,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          BentoCard(
            padding: const EdgeInsets.all(14),
            backgroundColor: NexusColors.surfaceMuted,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailRow(
                  'Account ID',
                  formatAccountId(conn.accountId),
                  isMono: true,
                ),
                const SizedBox(height: 6),
                _DetailRow('Customer', conn.customerName),
                const SizedBox(height: 6),
                _DetailRow(
                  'Previous Reason',
                  prevReason.isNotEmpty ? prevReason : 'None',
                ),
                const SizedBox(height: 6),
                _DetailRow(
                  'Suspended At',
                  formatLocalTimestamp(conn.suspendedAt),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'Confirm Reactivation',
            isLoading: _submitting,
            color: widget.accentColor,
            icon: CupertinoIcons.play_circle_fill,
            onPressed: _submitting ? null : _confirm,
          ),
        ],
      ),
    );
  }
}

class _LifecycleRequestCard extends StatelessWidget {
  const _LifecycleRequestCard({
    required this.request,
    required this.canReview,
    required this.accentColor,
    required this.onTap,
    required this.onApprove,
    required this.onReject,
  });

  final ConnectionLifecycleRequestModel request;
  final bool canReview;
  final Color accentColor;
  final VoidCallback onTap;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final accountRaw = request.accountId != null && request.accountId!.isNotEmpty
        ? request.accountId!
        : 'CONN-${request.connectionId}';
    final accountDisplay =
        request.accountId != null && request.accountId!.isNotEmpty
            ? formatAccountId(request.accountId!)
            : accountRaw;
    final requesterRole = (request.requestedByRole ?? '').trim();
    final requesterLabel =
        '${request.requestedByName ?? 'Staff'}${requesterRole.isNotEmpty ? ' ($requesterRole)' : ''}';

    return BentoCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BentoHeaderRow(
            badges: [
              ServiceTypeBadge(type: ServiceType.fromApi(request.serviceType)),
              _ActionPill(action: request.action),
              StatusPill.forStatus(request.status),
            ],
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: NexusColors.surfaceMuted,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '#${request.id}',
                style: NexusTextStyles.monoCode(
                  fontSize: 12,
                  color: NexusColors.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(request.customerName, style: NexusTextStyles.sectionTitle()),
          const SizedBox(height: 6),
          CopyableCodeBadge(
            rawCode: accountRaw,
            displayCode: accountDisplay,
          ),
          const SizedBox(height: 6),
          Text(
            '${request.planName} · By $requesterLabel · ${formatRelativeTimestamp(request.requestedAt)}',
            style: NexusTextStyles.caption(
              color: NexusColors.textSecondary,
            ).copyWith(fontWeight: FontWeight.w600),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (request.reason != null && request.reason!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Reason: ${request.reason}',
              style: NexusTextStyles.caption(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (request.status != 'Pending') ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: NexusColors.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${request.status} by ${request.reviewedByName ?? 'Tech-Lead'}${request.reviewedAt != null ? ' · ${formatLocalTimestamp(request.reviewedAt)}' : ''}',
                    style: NexusTextStyles.caption(
                      color: NexusColors.textSecondary,
                    ).copyWith(fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (request.reviewNote != null &&
                      request.reviewNote!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      request.reviewNote!,
                      style: NexusTextStyles.caption(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (canReview) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: NexusPrimaryButton(
                    label: 'Approve',
                    compact: true,
                    color: request.action == 'Terminate'
                        ? NexusColors.dangerText
                        : accentColor,
                    icon: CupertinoIcons.checkmark_circle_fill,
                    onPressed: onApprove,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: NexusSecondaryButton(
                    label: 'Reject',
                    compact: true,
                    foregroundColor: NexusColors.dangerText,
                    icon: CupertinoIcons.xmark_circle,
                    onPressed: onReject,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({required this.action});

  final String action;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (action) {
      'Suspend' => (NexusColors.warningText, NexusColors.warningBg),
      'Reactivate' => (NexusColors.successText, NexusColors.successBg),
      _ => (NexusColors.dangerText, NexusColors.dangerBg),
    };
    return StatusPill(label: action, textColor: fg, backgroundColor: bg);
  }
}

class _LifecycleRequestDetailSheet extends StatelessWidget {
  const _LifecycleRequestDetailSheet({
    required this.request,
    required this.canReview,
    required this.accentColor,
    required this.onApprove,
    required this.onReject,
  });

  final ConnectionLifecycleRequestModel request;
  final bool canReview;
  final Color accentColor;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final accountDisplay =
        request.accountId != null && request.accountId!.isNotEmpty
            ? formatAccountId(request.accountId!)
            : 'CONN-${request.connectionId}';
    final requesterRole = (request.requestedByRole ?? '').trim();
    final requesterLabel =
        '${request.requestedByName ?? 'Staff'}${requesterRole.isNotEmpty ? ' ($requesterRole)' : ''}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BentoCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ServiceTypeBadge(
                    type: ServiceType.fromApi(request.serviceType),
                  ),
                  _ActionPill(action: request.action),
                  StatusPill.forStatus(request.status),
                ],
              ),
              const Divider(height: 20),
              _DetailRow('Account', accountDisplay, isMono: true),
              const SizedBox(height: 6),
              _DetailRow('Customer', request.customerName),
              if (request.customerPhone.isNotEmpty) ...[
                const SizedBox(height: 6),
                _DetailRow('Phone', request.customerPhone, isMono: true),
              ],
              const SizedBox(height: 6),
              _DetailRow('Plan', request.planName),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 102,
                    child: Text('Line Status', style: NexusTextStyles.caption()),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child:
                          StatusPill.forStatus(request.currentConnectionStatus),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _DetailRow('Requested By', requesterLabel),
              const SizedBox(height: 6),
              _DetailRow(
                'Requested At',
                formatLocalTimestamp(request.requestedAt),
              ),
              if (request.reason != null && request.reason!.isNotEmpty) ...[
                const Divider(height: 20),
                Text('Request Reason', style: NexusTextStyles.caption()),
                const SizedBox(height: 4),
                Text(request.reason!, style: NexusTextStyles.body()),
              ],
              if (request.status != 'Pending') ...[
                const Divider(height: 20),
                _DetailRow(
                  'Reviewed By',
                  request.reviewedByName ?? 'Tech-Lead',
                ),
                if (request.reviewedAt != null) ...[
                  const SizedBox(height: 6),
                  _DetailRow(
                    'Reviewed At',
                    formatLocalTimestamp(request.reviewedAt),
                  ),
                ],
                if (request.reviewNote != null &&
                    request.reviewNote!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Review Note', style: NexusTextStyles.caption()),
                  const SizedBox(height: 4),
                  Text(request.reviewNote!, style: NexusTextStyles.body()),
                ],
              ],
            ],
          ),
        ),
        if (canReview) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: NexusPrimaryButton(
                  label: 'Approve',
                  color: request.action == 'Terminate'
                      ? NexusColors.dangerText
                      : accentColor,
                  icon: CupertinoIcons.checkmark_circle_fill,
                  onPressed: onApprove,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NexusSecondaryButton(
                  label: 'Reject',
                  foregroundColor: NexusColors.dangerText,
                  icon: CupertinoIcons.xmark_circle,
                  onPressed: onReject,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SubmitLifecycleRequestSheet extends StatefulWidget {
  const _SubmitLifecycleRequestSheet({
    required this.connection,
    required this.connectionId,
    required this.action,
    required this.accentColor,
    required this.onSubmitted,
  });

  final ConnectionModel connection;
  final int connectionId;
  final String action; // Suspend | Reactivate | Terminate
  final Color accentColor;
  final ValueChanged<ConnectionLifecycleRequestModel> onSubmitted;

  @override
  State<_SubmitLifecycleRequestSheet> createState() =>
      _SubmitLifecycleRequestSheetState();
}

class _SubmitLifecycleRequestSheetState
    extends State<_SubmitLifecycleRequestSheet> {
  final _reasonController = TextEditingController();
  bool _submitting = false;

  bool get _requireReason => widget.action == 'Suspend';

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final reason = _reasonController.text.trim();
    if (_requireReason && reason.isEmpty) {
      showNexusToast(
        context,
        'Enter a suspension reason before submitting.',
        isError: true,
      );
      return;
    }
    if (reason.length > 500) {
      showNexusToast(
        context,
        'Reason must not exceed 500 characters.',
        isError: true,
      );
      return;
    }

    final controller = NexusScope.read(context);
    setState(() => _submitting = true);
    try {
      final created = await controller.repository.submitLifecycleRequest(
        connectionId: widget.connectionId,
        action: widget.action,
        reason: reason.isEmpty ? null : reason,
      );
      controller.notifyDataChanged();
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onSubmitted(created);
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
    final (bannerBg, bannerFg, bannerText) = switch (widget.action) {
      'Terminate' => (
          NexusColors.dangerBg,
          NexusColors.dangerText,
          'Once approved by Tech-Lead or Admin, this line is permanently terminated and deposit settlement routes to Billing.',
        ),
      'Suspend' => (
          NexusColors.warningBg,
          NexusColors.warningText,
          'Service stays Active until Tech-Lead or Admin approves this suspension request.',
        ),
      _ => (
          NexusColors.infoBg,
          NexusColors.infoText,
          'Service stays Suspended until Tech-Lead or Admin approves reactivation.',
        ),
    };

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: bannerBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: bannerFg.withValues(alpha: 0.28),
                width: 0.8,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    widget.action == 'Terminate'
                        ? CupertinoIcons.exclamationmark_triangle_fill
                        : CupertinoIcons.info_circle_fill,
                    size: 16,
                    color: bannerFg,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    bannerText,
                    style: NexusTextStyles.caption(color: bannerFg)
                        .copyWith(fontWeight: FontWeight.w600),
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
                  _requireReason
                      ? 'Suspension Reason (Required)'
                      : 'Request Reason (Optional)',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _reasonController,
                  enabled: !_submitting,
                  maxLength: 500,
                  textInputAction: TextInputAction.done,
                  maxLines: 3,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: switch (widget.action) {
                      'Suspend' =>
                        'e.g., Overdue invoices, customer requested seasonal hold...',
                      'Reactivate' =>
                        'e.g., Subscriber settled balance or requested reconnection...',
                      _ =>
                        'e.g., Subscriber relocating outside service area...',
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: 'Submit ${widget.action} Request',
            isLoading: _submitting,
            color: switch (widget.action) {
              'Terminate' => NexusColors.dangerText,
              'Suspend' => NexusColors.warningText,
              _ => widget.accentColor,
            },
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _ReviewLifecycleRequestSheet extends StatefulWidget {
  const _ReviewLifecycleRequestSheet({
    required this.request,
    required this.approve,
    required this.accentColor,
    required this.onReviewed,
  });

  final ConnectionLifecycleRequestModel request;
  final bool approve;
  final Color accentColor;
  final ValueChanged<ConnectionLifecycleRequestModel> onReviewed;

  @override
  State<_ReviewLifecycleRequestSheet> createState() =>
      _ReviewLifecycleRequestSheetState();
}

class _ReviewLifecycleRequestSheetState
    extends State<_ReviewLifecycleRequestSheet> {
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
    final note = _noteController.text.trim();
    if (note.length > 500) {
      showNexusToast(
        context,
        'Review note must not exceed 500 characters.',
        isError: true,
      );
      return;
    }

    final controller = NexusScope.read(context);
    setState(() => _submitting = true);
    try {
      final updated = widget.approve
          ? await controller.repository.approveLifecycleRequest(
              widget.request.id,
              note: note.isEmpty ? null : note,
            )
          : await controller.repository.rejectLifecycleRequest(
              widget.request.id,
              note: note.isEmpty ? null : note,
            );
      controller.notifyDataChanged();
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onReviewed(updated);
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
    final isTerminateApprove =
        widget.approve && widget.request.action == 'Terminate';
    final bannerText = widget.approve
        ? switch (widget.request.action) {
            'Terminate' =>
              'Approving permanently terminates this line and routes deposit settlement to Billing.',
            'Suspend' =>
              'Approving moves this connection to Suspended status immediately.',
            _ => 'Approving restores this connection to Active immediately.',
          }
        : 'Rejecting leaves the connection status unchanged and records your note.';
    final bannerBg = (!widget.approve || isTerminateApprove)
        ? NexusColors.dangerBg
        : NexusColors.infoBg;
    final bannerFg = (!widget.approve || isTerminateApprove)
        ? NexusColors.dangerText
        : NexusColors.infoText;

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: bannerBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: bannerFg.withValues(alpha: 0.28),
                width: 0.8,
              ),
            ),
            child: Text(
              bannerText,
              style: NexusTextStyles.caption(color: bannerFg)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (widget.request.reason != null &&
              widget.request.reason!.isNotEmpty) ...[
            const SizedBox(height: 12),
            BentoCard(
              padding: const EdgeInsets.all(14),
              backgroundColor: NexusColors.surfaceMuted,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Request Reason', style: NexusTextStyles.caption()),
                  const SizedBox(height: 4),
                  Text(widget.request.reason!, style: NexusTextStyles.body()),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          BentoCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.approve
                      ? 'Approval Note (Optional)'
                      : 'Rejection Note (Optional)',
                  style: NexusTextStyles.caption(),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _noteController,
                  enabled: !_submitting,
                  maxLength: 500,
                  textInputAction: TextInputAction.done,
                  maxLines: 3,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: widget.approve
                        ? 'Optional review note...'
                        : 'e.g., Subscriber agreed to settle overdue bill...',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: widget.approve ? 'Confirm Approval' : 'Confirm Rejection',
            isLoading: _submitting,
            color: (!widget.approve || isTerminateApprove)
                ? NexusColors.dangerText
                : widget.accentColor,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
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
    this.bannerTitle,
    this.bannerMessage,
    this.bannerBg,
    this.bannerFg,
    this.bannerIcon,
    this.summaryRows = const [],
    this.footerNotice,
    this.fieldLabel,
  });

  final String hintText;
  final String buttonLabel;
  final Color buttonColor;
  final bool requireText;
  final String? bannerTitle;
  final String? bannerMessage;
  final Color? bannerBg;
  final Color? bannerFg;
  final IconData? bannerIcon;
  final List<(String, String, bool)> summaryRows;
  final String? footerNotice;
  final String? fieldLabel;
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
    FocusManager.instance.primaryFocus?.unfocus();
    final text = _controller.text.trim();
    if (widget.requireText && text.isEmpty) {
      showNexusToast(context, 'Please enter a reason.', isError: true);
      return;
    }
    if (text.length > 500) {
      showNexusToast(
        context,
        'Note must not exceed 500 characters.',
        isError: true,
      );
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
    final bannerBg = widget.bannerBg ?? NexusColors.warningBg;
    final bannerFg = widget.bannerFg ?? NexusColors.warningText;

    return PopScope(
      canPop: !_submitting,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.bannerMessage != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: bannerBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: bannerFg.withValues(alpha: 0.28),
                  width: 0.8,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      widget.bannerIcon ??
                          CupertinoIcons.exclamationmark_triangle_fill,
                      size: 16,
                      color: bannerFg,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.bannerTitle != null) ...[
                          Text(
                            widget.bannerTitle!,
                            style: NexusTextStyles.caption(color: bannerFg)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                        ],
                        Text(
                          widget.bannerMessage!,
                          style: NexusTextStyles.caption(color: bannerFg)
                              .copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (widget.summaryRows.isNotEmpty || widget.footerNotice != null) ...[
            BentoCard(
              padding: const EdgeInsets.all(14),
              backgroundColor: NexusColors.surfaceMuted,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < widget.summaryRows.length; i++) ...[
                    _DetailRow(
                      widget.summaryRows[i].$1,
                      widget.summaryRows[i].$2,
                      isMono: widget.summaryRows[i].$3,
                    ),
                    if (i != widget.summaryRows.length - 1)
                      const SizedBox(height: 6),
                  ],
                  if (widget.footerNotice != null) ...[
                    if (widget.summaryRows.isNotEmpty) const Divider(height: 18),
                    Text(
                      widget.footerNotice!,
                      style: NexusTextStyles.caption(),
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
                if (widget.fieldLabel != null) ...[
                  Text(widget.fieldLabel!, style: NexusTextStyles.caption()),
                  const SizedBox(height: 6),
                ],
                TextField(
                  controller: _controller,
                  enabled: !_submitting,
                  maxLength: 500,
                  textInputAction: TextInputAction.done,
                  maxLines: 3,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: widget.hintText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          NexusPrimaryButton(
            label: widget.buttonLabel,
            isLoading: _submitting,
            color: widget.buttonColor,
            onPressed: _submitting ? null : _handleSubmit,
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(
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
