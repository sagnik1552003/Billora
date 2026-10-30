import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/billing/presentation/bill_screen.dart';
import '../../features/billing/presentation/checkout_screen.dart';
import '../../features/billing/presentation/customer_picker_screen.dart';
import '../../features/billing/presentation/scan_screen.dart';
import '../../features/customers/presentation/customers_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/inventory/presentation/inventory_screen.dart';
import '../../features/inventory/presentation/item_editor_screen.dart';
import 'app_shell.dart';
import 'routes.dart';

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// The router is a provider so it's created exactly once (rebuilding a
/// GoRouter resets navigation).
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootKey,
    initialLocation: Routes.dashboard,
    debugLogDiagnostics: false,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.dashboard,
                builder: (_, __) => const DashboardScreen(),
                routes: [
                  GoRoute(
                    path: 'bill',
                    parentNavigatorKey: _rootKey,
                    builder: (_, __) => const BillScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                  path: Routes.khata,
                  builder: (_, __) => const CustomersScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Routes.inventory,
                builder: (_, __) => const InventoryScreen(),
                routes: [
                  GoRoute(
                    path: 'new',
                    parentNavigatorKey: _rootKey,
                    builder: (_, __) => const ItemEditorScreen(),
                  ),
                  GoRoute(
                    path: 'item/:id',
                    parentNavigatorKey: _rootKey,
                    builder: (_, state) =>
                        ItemEditorScreen(itemId: state.pathParameters['id']),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: Routes.scan,
        parentNavigatorKey: _rootKey,
        pageBuilder: (_, state) => MaterialPage(
            key: state.pageKey,
            fullscreenDialog: true,
            child: const ScanScreen()),
      ),
      GoRoute(
        path: Routes.checkout,
        parentNavigatorKey: _rootKey,
        builder: (_, __) => const CheckoutScreen(),
        routes: [
          GoRoute(
            path: 'customer',
            parentNavigatorKey: _rootKey,
            builder: (_, __) => const CustomerPickerScreen(),
          ),
        ],
      ),
    ],
  );
});
