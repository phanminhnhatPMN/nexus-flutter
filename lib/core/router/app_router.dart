import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/state/nexus_session_controller.dart';
import 'package:app_nexus_service/core/theme/nexus_theme.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/features/admin/admin_catalog_screen.dart';
import 'package:app_nexus_service/features/admin/admin_directory_screen.dart';
import 'package:app_nexus_service/features/admin/admin_overview_screen.dart';
import 'package:app_nexus_service/features/auth/login_screen.dart';
import 'package:app_nexus_service/features/auth/register_screen.dart';
import 'package:app_nexus_service/features/billing/billing_accounts_screen.dart';
import 'package:app_nexus_service/features/billing/billing_confirmations_screen.dart';
import 'package:app_nexus_service/features/billing/billing_deposits_screen.dart';
import 'package:app_nexus_service/features/customer/customer_bills_screen.dart';
import 'package:app_nexus_service/features/customer/customer_orders_screen.dart';
import 'package:app_nexus_service/features/customer/customer_overview_screen.dart';
import 'package:app_nexus_service/features/public/public_home_screen.dart';
import 'package:app_nexus_service/features/public/public_plans_screen.dart';
import 'package:app_nexus_service/features/public/public_track_screen.dart';
import 'package:app_nexus_service/features/retail/retail_collections_screen.dart';
import 'package:app_nexus_service/features/retail/retail_customers_screen.dart';
import 'package:app_nexus_service/features/retail/retail_orders_screen.dart';
import 'package:app_nexus_service/features/splash/nexus_splash_screen.dart';
import 'package:app_nexus_service/features/technical/technical_install_screen.dart';
import 'package:app_nexus_service/features/technical/technical_lifecycle_screen.dart';
import 'package:app_nexus_service/features/technical/technical_survey_screen.dart';
import 'package:app_nexus_service/features/techlead/techlead_activate_screen.dart';
import 'package:app_nexus_service/features/techlead/techlead_review_screen.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

NexusRole? requiredRoleForPath(String path) {
  if (path.startsWith('/customer')) return NexusRole.customer;
  if (path.startsWith('/retail')) return NexusRole.retail;
  if (path.startsWith('/technical')) return NexusRole.technical;
  if (path.startsWith('/techlead')) return NexusRole.techLead;
  if (path.startsWith('/billing')) return NexusRole.billing;
  if (path.startsWith('/admin')) return NexusRole.admin;
  return null;
}

/// App-wide GoRouter builder with role-based auth guards and Liquid Glass shells.
GoRouter createAppRouter(
  NexusSessionController controller, {
  String initialLocation = '/splash',
  GlobalKey<NavigatorState>? navigatorKey,
}) {
  return GoRouter(
    navigatorKey: navigatorKey,
    initialLocation: initialLocation,
    refreshListenable: controller,
    redirect: (context, state) {
      final path = state.uri.path;
      if (path.isEmpty || path == '/') {
        return controller.isAuthenticated
            ? controller.role.defaultRoute
            : '/public/home';
      }
      if (path.startsWith('/public')) {
        if (!controller.isRestoringSession) {
          controller.clearPendingDeepLink();
        }
        return null;
      }
      if (path == '/splash') {
        return null;
      }
      if (path.startsWith('/auth')) {
        if (!controller.isAuthenticated ||
            controller.isAwaitingInteractiveAuthRoute) {
          return null;
        }
        final pending = controller.pendingDeepLink;
        if (pending != null) {
          final pendingRole = requiredRoleForPath(pending);
          controller.clearPendingDeepLink();
          if (pendingRole == controller.role) {
            return pending;
          }
        }
        return controller.role.defaultRoute;
      }
      final expectedRole = requiredRoleForPath(path);
      if (expectedRole == null) {
        return controller.isAuthenticated
            ? controller.role.defaultRoute
            : '/public/home';
      }
      if (!controller.isAuthenticated) {
        controller.setPendingDeepLink(path);
        return '/auth/login';
      }
      if (controller.role != expectedRole) {
        controller.clearPendingDeepLink();
        return controller.role.defaultRoute;
      }
      final pending = controller.pendingDeepLink;
      if (pending != null) {
        final pendingRole = requiredRoleForPath(pending);
        controller.clearPendingDeepLink();
        if (pendingRole == controller.role && pending != path) {
          return pending;
        }
      }
      return null;
    },
    errorBuilder: (context, state) {
      final target = controller.isAuthenticated
          ? controller.role.defaultRoute
          : '/public/home';
      return _RouteFallbackRedirect(target: target);
    },
    routes: [
    GoRoute(
      path: '/splash',
      pageBuilder: (context, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        child: const NexusSplashScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    ),
    // Auth standalone routes
    GoRoute(
      path: '/auth/login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/auth/register',
      builder: (context, state) => const RegisterScreen(),
    ),

    // 1. Public Shell
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => NexusRoleScaffold(
        body: shell,
        accentColor: NexusRole.public.accent,
        currentIndex: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        items: const [
          LiquidGlassTabItem(
            label: 'Home',
            icon: CupertinoIcons.house,
            activeIcon: CupertinoIcons.house_fill,
          ),
          LiquidGlassTabItem(
            label: 'Plans',
            icon: CupertinoIcons.square_grid_2x2,
            activeIcon: CupertinoIcons.square_grid_2x2_fill,
          ),
          LiquidGlassTabItem(
            label: 'Track',
            icon: CupertinoIcons.search,
            activeIcon: CupertinoIcons.search_circle_fill,
          ),
        ],
      ),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/public/home', builder: (_, _) => const PublicHomeScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/public/plans', builder: (_, _) => const PublicPlansScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/public/track', builder: (_, _) => const PublicTrackScreen()),
        ]),
      ],
    ),

    // 2. Customer Shell
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => NexusRoleScaffold(
        body: shell,
        accentColor: NexusRole.customer.accent,
        currentIndex: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        items: const [
          LiquidGlassTabItem(
            label: 'Overview',
            icon: CupertinoIcons.compass,
            activeIcon: CupertinoIcons.compass_fill,
          ),
          LiquidGlassTabItem(
            label: 'Orders',
            icon: CupertinoIcons.cube_box,
            activeIcon: CupertinoIcons.cube_box_fill,
          ),
          LiquidGlassTabItem(
            label: 'Bills',
            icon: CupertinoIcons.doc_text,
            activeIcon: CupertinoIcons.doc_text_fill,
          ),
        ],
      ),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/customer/overview', builder: (_, _) => const CustomerOverviewScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/customer/orders', builder: (_, _) => const CustomerOrdersScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/customer/bills', builder: (_, _) => const CustomerBillsScreen()),
        ]),
      ],
    ),

    // 3. Retail Shell
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => NexusRoleScaffold(
        body: shell,
        accentColor: NexusRole.retail.accent,
        currentIndex: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        items: const [
          LiquidGlassTabItem(
            label: 'Customers',
            icon: CupertinoIcons.person_2,
            activeIcon: CupertinoIcons.person_2_fill,
          ),
          LiquidGlassTabItem(
            label: 'Orders',
            icon: CupertinoIcons.bag,
            activeIcon: CupertinoIcons.bag_fill,
          ),
          LiquidGlassTabItem(
            label: 'Collections',
            icon: CupertinoIcons.money_dollar_circle,
            activeIcon: CupertinoIcons.money_dollar_circle_fill,
          ),
        ],
      ),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/retail/customers', builder: (_, _) => const RetailCustomersScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/retail/orders', builder: (_, _) => const RetailOrdersScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/retail/collections', builder: (_, _) => const RetailCollectionsScreen()),
        ]),
      ],
    ),

    // 4. Technical Shell
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => NexusRoleScaffold(
        body: shell,
        accentColor: NexusRole.technical.accent,
        currentIndex: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        items: const [
          LiquidGlassTabItem(
            label: 'Survey',
            icon: CupertinoIcons.doc_text_search,
            activeIcon: CupertinoIcons.doc_text_search,
          ),
          LiquidGlassTabItem(
            label: 'Install',
            icon: CupertinoIcons.wrench,
            activeIcon: CupertinoIcons.wrench_fill,
          ),
          LiquidGlassTabItem(
            label: 'Lifecycle',
            icon: CupertinoIcons.antenna_radiowaves_left_right,
            activeIcon: CupertinoIcons.antenna_radiowaves_left_right,
          ),
        ],
      ),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/technical/survey', builder: (_, _) => const TechnicalSurveyScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/technical/install', builder: (_, _) => const TechnicalInstallScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/technical/lifecycle', builder: (_, _) => const TechnicalLifecycleScreen()),
        ]),
      ],
    ),

    // 5. Billing Shell
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => NexusRoleScaffold(
        body: shell,
        accentColor: NexusRole.billing.accent,
        currentIndex: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        items: const [
          LiquidGlassTabItem(
            label: 'Accounts',
            icon: CupertinoIcons.creditcard,
            activeIcon: CupertinoIcons.creditcard_fill,
          ),
          LiquidGlassTabItem(
            label: 'Confirm',
            icon: CupertinoIcons.checkmark_seal,
            activeIcon: CupertinoIcons.checkmark_seal_fill,
          ),
          LiquidGlassTabItem(
            label: 'Deposits',
            icon: CupertinoIcons.layers,
            activeIcon: CupertinoIcons.layers_fill,
          ),
        ],
      ),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/billing/accounts', builder: (_, _) => const BillingAccountsScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/billing/confirmations', builder: (_, _) => const BillingConfirmationsScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/billing/deposits', builder: (_, _) => const BillingDepositsScreen()),
        ]),
      ],
    ),

    // 6. Admin Executive Shell
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => NexusRoleScaffold(
        body: shell,
        accentColor: NexusRole.admin.accent,
        currentIndex: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        items: const [
          LiquidGlassTabItem(
            label: 'Overview',
            icon: CupertinoIcons.chart_bar,
            activeIcon: CupertinoIcons.chart_bar_fill,
          ),
          LiquidGlassTabItem(
            label: 'Catalog',
            icon: CupertinoIcons.cube_box,
            activeIcon: CupertinoIcons.cube_box_fill,
          ),
          LiquidGlassTabItem(
            label: 'Directory',
            icon: CupertinoIcons.person_2,
            activeIcon: CupertinoIcons.person_2_fill,
          ),
        ],
      ),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/admin/overview', builder: (_, _) => const AdminOverviewScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/admin/catalog', builder: (_, _) => const AdminCatalogScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/admin/directory', builder: (_, _) => const AdminDirectoryScreen()),
        ]),
      ],
    ),

    // 7. Tech-Lead Shell
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => NexusRoleScaffold(
        body: shell,
        accentColor: NexusRole.techLead.accent,
        currentIndex: shell.currentIndex,
        onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        items: const [
          LiquidGlassTabItem(
            label: 'Review',
            icon: CupertinoIcons.doc_checkmark,
            activeIcon: CupertinoIcons.doc_checkmark_fill,
          ),
          LiquidGlassTabItem(
            label: 'Activate',
            icon: CupertinoIcons.bolt,
            activeIcon: CupertinoIcons.bolt_fill,
          ),
          LiquidGlassTabItem(
            label: 'Lines',
            icon: CupertinoIcons.antenna_radiowaves_left_right,
            activeIcon: CupertinoIcons.antenna_radiowaves_left_right,
          ),
        ],
      ),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/techlead/review', builder: (_, _) => const TechLeadReviewScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/techlead/activate', builder: (_, _) => const TechLeadActivateScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/techlead/lifecycle',
            builder: (_, _) => const TechnicalLifecycleScreen(role: NexusRole.techLead),
          ),
        ]),
      ],
    ),
  ],
  );
}

class _RouteFallbackRedirect extends StatefulWidget {
  const _RouteFallbackRedirect({required this.target});

  final String target;

  @override
  State<_RouteFallbackRedirect> createState() => _RouteFallbackRedirectState();
}

class _RouteFallbackRedirectState extends State<_RouteFallbackRedirect> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.go(widget.target);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: NexusColors.canvas,
      body: SizedBox.shrink(),
    );
  }
}
