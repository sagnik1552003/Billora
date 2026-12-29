import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/glass/glass_overlays.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/presentation/account_sheet.dart';
import '../../customers/application/customers_controller.dart';
import '../../customers/presentation/customer_sheets.dart';
import '../../inventory/application/inventory_controller.dart';
import 'dashboard_sections.dart';

/// Home: what the shop is owed, by whom, and the next action.
///
/// Every number is derived from data the app actually stores (customer
/// dues, inventory). There's deliberately no "today's sales" tile — sales
/// aren't persisted, so any such number would be invented.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    try {
      await Future.wait([
        ref.read(customersControllerProvider.notifier).refresh(),
        ref.read(inventoryControllerProvider.notifier).refresh(),
      ]);
    } catch (e) {
      if (context.mounted) {
        showAppSnackBar(context, messageFor(e), isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(khataSummaryProvider);

    return RefreshIndicator(
      onRefresh: () => _refresh(context, ref),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPageHeader(
            title: _greeting(DateTime.now()),
            subtitle: const Text('Here\'s your shop at a glance'),
            trailing: [
              // Only when Billora runs with accounts (Supabase configured).
              if (ref.watch(currentUserProvider) != null)
                GlassIconButton(
                  icon: Icons.person_outline_rounded,
                  tooltip: 'Account',
                  onPressed: () => showAccountSheet(context),
                ),
            ],
          ),
          SliverPadding(
            padding: context.contentPadding,
            sliver: SliverList.list(
              children: [
                summary.when(
                  skipLoadingOnRefresh: true,
                  skipError: true,
                  loading: () => const DashboardSkeleton(),
                  error: (e, _) => ErrorState(
                      error: e,
                      onRetry: () =>
                          ref.invalidate(customersControllerProvider)),
                  data: (s) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      EntranceTransition(child: OutstandingHero(summary: s)),
                      const SizedBox(height: Space.l),
                      EntranceTransition(
                          index: 1, child: MetricGrid(summary: s)),
                      const SizedBox(height: Space.xl),
                      EntranceTransition(
                        index: 2,
                        child: QuickActions(
                          onScan: () => context.push(Routes.scan),
                          onAddCustomer: () => showAddCustomerSheet(context),
                          onAddItem: () => context.push(Routes.newItem),
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                      EntranceTransition(
                        index: 3,
                        child: TopDebtors(
                          summary: s,
                          onSeeAll: () =>
                              StatefulNavigationShell.maybeOf(context)
                                  ?.goBranch(1),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: context.navBarClearance),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _greeting(DateTime now) {
    final h = now.hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }
}

/// Skeleton shaped like the dashboard so nothing jumps when data lands.
class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const SkeletonGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkeletonBox(height: 180, radius: Radii.xl),
          SizedBox(height: Space.l),
          Row(
            children: [
              Expanded(child: SkeletonBox(height: 104, radius: Radii.l)),
              SizedBox(width: Space.m),
              Expanded(child: SkeletonBox(height: 104, radius: Radii.l)),
            ],
          ),
          SizedBox(height: Space.xl),
          SkeletonBox(height: 72, radius: Radii.l),
          SizedBox(height: Space.xl),
          SkeletonBox(height: 220, radius: Radii.l),
        ],
      ),
    );
  }
}
