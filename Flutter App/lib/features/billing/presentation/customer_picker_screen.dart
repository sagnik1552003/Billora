import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/glass/ambient_background.dart';
import '../../../core/widgets/glass/glass_overlays.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../../customers/application/customers_controller.dart';
import '../../customers/domain/customer.dart';
import '../../customers/presentation/customer_sheets.dart';
import '../../customers/presentation/widgets/customer_tile.dart';
import '../application/billing_controllers.dart';

/// Choose whose khata the bill goes on. Reuses the same cached customer
/// list as the khata tab — no second fetch.
class CustomerPickerScreen extends ConsumerStatefulWidget {
  const CustomerPickerScreen({super.key});

  @override
  ConsumerState<CustomerPickerScreen> createState() =>
      _CustomerPickerScreenState();
}

class _CustomerPickerScreenState extends ConsumerState<CustomerPickerScreen> {
  String _query = '';

  Future<void> _charge(Customer customer) async {
    final total = ref.read(cartControllerProvider).subtotal;
    // The hackathon version charged on a single tap with no confirmation.
    final confirmed = await confirmAction(
      context: context,
      title: 'Add ${formatRupees(total)} to ${customer.firstName}\'s khata?',
      message:
          'Their due goes from ${formatRupees(customer.due)} to ${formatRupees(customer.due + total)}.',
      confirmLabel: 'Charge',
    );
    if (!confirmed || !mounted) return;
    try {
      final bill = await ref
          .read(checkoutControllerProvider.notifier)
          .chargeToKhata(customer);
      if (bill == null || !mounted) return;
      unawaited(HapticFeedback.heavyImpact());
      // `go` replaces the scan → checkout → picker stack with
      // dashboard → bill, so "back" can't return to a charged cart.
      context.go(Routes.bill);
    } catch (e) {
      if (mounted) showAppSnackBar(context, messageFor(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(customersControllerProvider);
    final charging =
        ref.watch(checkoutControllerProvider.select((s) => s.isLoading));

    return GlassScaffold(
      appBar: AppBar(
        title: const Text('Whose bill is this?'),
        actions: [
          IconButton(
            tooltip: 'Add customer',
            icon: const Icon(Icons.person_add_alt_1_rounded),
            onPressed: () => showAddCustomerSheet(context),
          ),
        ],
      ),
      body: AbsorbPointer(
        absorbing: charging,
        child: Stack(
          children: [
            CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: context.contentPadding
                      .copyWith(top: Space.s, bottom: Space.l),
                  sliver: SliverToBoxAdapter(
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        hintText: 'Search name or phone',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                  ),
                ),
                AsyncValueSliver<List<Customer>>(
                  value: customers,
                  onRetry: () => ref.invalidate(customersControllerProvider),
                  loading: Padding(
                      padding: context.contentPadding,
                      child: const SkeletonList()),
                  isEmpty: (list) => list.isEmpty,
                  empty: EmptyState(
                    icon: Icons.person_add_alt_1_rounded,
                    title: 'No customers yet',
                    message:
                        'Add the customer first, then charge this bill to their khata.',
                    actionLabel: 'Add customer',
                    onAction: () => showAddCustomerSheet(context),
                  ),
                  data: (all) {
                    final q = _query.trim().toLowerCase();
                    final visible = all
                        .where((c) =>
                            q.isEmpty ||
                            c.fullName.toLowerCase().contains(q) ||
                            c.phone.contains(q))
                        .toList()
                      ..sort((a, b) => a.fullName
                          .toLowerCase()
                          .compareTo(b.fullName.toLowerCase()));
                    return SliverPadding(
                      padding:
                          context.contentPadding.copyWith(bottom: Space.xxxl),
                      sliver: SliverList.builder(
                        itemCount: visible.length,
                        itemBuilder: (context, i) => Padding(
                          padding: const EdgeInsets.only(bottom: Space.m),
                          child: CustomerTile(
                              customer: visible[i],
                              onTap: () => _charge(visible[i])),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            if (charging)
              Positioned.fill(
                child: ColoredBox(
                  color: context.palette.canvas.withOpacity(0.5),
                  child: const Center(child: CircularProgressIndicator()),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
