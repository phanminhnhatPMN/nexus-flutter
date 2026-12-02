import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import 'package:app_nexus_service/core/widgets/liquid_glass_nav_bar.dart';
import 'package:app_nexus_service/features/admin/admin_catalog_screen.dart';
import 'package:app_nexus_service/features/admin/admin_directory_screen.dart';
import 'package:app_nexus_service/features/admin/admin_overview_screen.dart';
import 'package:app_nexus_service/features/auth/login_screen.dart';
import 'package:app_nexus_service/features/auth/register_screen.dart';
import 'package:app_nexus_service/features/billing/billing_accounts_screen.dart';
import 'package:app_nexus_service/features/billing/billing_deposits_screen.dart';
import 'package:app_nexus_service/features/customer/customer_bills_screen.dart';
import 'package:app_nexus_service/features/customer/customer_orders_screen.dart';
import 'package:app_nexus_service/features/customer/customer_overview_screen.dart';
import 'package:app_nexus_service/features/public/public_account_screen.dart';
import 'package:app_nexus_service/features/public/public_home_screen.dart';
import 'package:app_nexus_service/features/public/public_plans_screen.dart';
import 'package:app_nexus_service/features/public/public_track_screen.dart';
import 'package:app_nexus_service/features/retail/retail_collections_screen.dart';
import 'package:app_nexus_service/features/retail/retail_customers_screen.dart';
import 'package:app_nexus_service/features/retail/retail_orders_screen.dart';
import 'package:app_nexus_service/features/shared/role_profile_screen.dart';
import 'package:app_nexus_service/features/splash/nexus_splash_screen.dart';
import 'package:app_nexus_service/features/technical/technical_activation_screen.dart';
import 'package:app_nexus_service/features/technical/technical_feasibility_screen.dart';
import 'package:app_nexus_service/features/technical/technical_lifecycle_screen.dart';
import 'package:app_nexus_service/mock/nexus_mock_data.dart';

/// App-wide GoRouter configuration with animated launch splash and Liquid Glass role shells.
final GoRouter appRouter = GoRouter(
  initialLocation: '/splash',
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
          LiquidGlassTabItem(
            label: 'Account',
            icon: CupertinoIcons.person_circle,
            activeIcon: CupertinoIcons.person_circle_fill,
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
        StatefulShellBranch(routes: [
          GoRoute(path: '/public/account', builder: (_, _) => const PublicAccountScreen()),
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
          LiquidGlassTabItem(
            label: 'Profile',
            icon: CupertinoIcons.person_circle,
            activeIcon: CupertinoIcons.person_circle_fill,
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
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/customer/profile',
            builder: (_, _) => const RoleProfileScreen(role: NexusRole.customer),
          ),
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
          LiquidGlassTabItem(
            label: 'Profile',
            icon: CupertinoIcons.person_circle,
            activeIcon: CupertinoIcons.person_circle_fill,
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
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/retail/profile',
            builder: (_, _) => const RoleProfileScreen(role: NexusRole.retail),
          ),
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
            label: 'Feasibility',
            icon: CupertinoIcons.checkmark_shield,
            activeIcon: CupertinoIcons.checkmark_shield_fill,
          ),
          LiquidGlassTabItem(
            label: 'Activate',
            icon: CupertinoIcons.bolt,
            activeIcon: CupertinoIcons.bolt_fill,
          ),
          LiquidGlassTabItem(
            label: 'Lifecycle',
            icon: CupertinoIcons.antenna_radiowaves_left_right,
            activeIcon: CupertinoIcons.antenna_radiowaves_left_right,
          ),
          LiquidGlassTabItem(
            label: 'Profile',
            icon: CupertinoIcons.person_circle,
            activeIcon: CupertinoIcons.person_circle_fill,
          ),
        ],
      ),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/technical/feasibility', builder: (_, _) => const TechnicalFeasibilityScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/technical/activation', builder: (_, _) => const TechnicalActivationScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/technical/lifecycle', builder: (_, _) => const TechnicalLifecycleScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/technical/profile',
            builder: (_, _) => const RoleProfileScreen(role: NexusRole.technical),
          ),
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
            label: 'Deposits',
            icon: CupertinoIcons.layers,
            activeIcon: CupertinoIcons.layers_fill,
          ),
          LiquidGlassTabItem(
            label: 'Profile',
            icon: CupertinoIcons.person_circle,
            activeIcon: CupertinoIcons.person_circle_fill,
          ),
        ],
      ),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/billing/accounts', builder: (_, _) => const BillingAccountsScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/billing/deposits', builder: (_, _) => const BillingDepositsScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/billing/profile',
            builder: (_, _) => const RoleProfileScreen(role: NexusRole.billing),
          ),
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
          LiquidGlassTabItem(
            label: 'Profile',
            icon: CupertinoIcons.person_circle,
            activeIcon: CupertinoIcons.person_circle_fill,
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
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/admin/profile',
            builder: (_, _) => const RoleProfileScreen(role: NexusRole.admin),
          ),
        ]),
      ],
    ),
  ],
);
