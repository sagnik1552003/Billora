import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/glass/glass_overlays.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../application/customers_controller.dart';
import '../domain/customer.dart';
import 'customer_sheets.dart';
import 'widgets/customer_tile.dart';

enum CustomerFilter { all, withDues, settled }

/// The khata tab: every customer and what they owe.
///
/// Search text and the filter chip are *local* UI state (`setState`): no
/// other screen cares about them, and they should reset when the user
/// leaves. The list itself is shared app state from [customersControllerProvider].
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String _query = '';
  CustomerFilter _filter = CustomerFilter.all;

  Future<void> _refresh() async {
    try {
      await ref.read(customersControllerProvider.notifier).refresh();
    } catch (e) {
      if (mounted) showAppSnackBar(context, messageFor(e), isError: true);
    }
  }

  List<Customer> _visible(List<Customer> all) {
    final q = _query.trim().toLowerCase();
    final filtered = all.where((c) {
      final matchesFilter = switch (_filter) {
        CustomerFilter.all => true,
        CustomerFilter.withDues => c.hasDue,
        CustomerFilter.settled => !c.hasDue,
      };
      if (!matchesFilter) return false;
      if (q.isEmpty) return true;
      return c.fullName.toLowerCase().contains(q) || c.phone.contains(q);
    }).toList();
    // Highest dues first: that's who the shopkeeper needs to follow up with.
    filtered.sort((a, b) {
      final byDue = b.due.compareTo(a.due);
      return byDue != 0 ? byDue : a.fullName.compareTo(b.fullName);
    });
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(customersControllerProvider);
    // `select` so the header only rebuilds when the total actually changes.
    final outstanding = ref.watch(
        khataSummaryProvider.select((s) => s.valueOrNull?.totalOutstanding));

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPageHeader(
            title: 'Khata',
            subtitle: outstanding == null
                ? null
                : Text('${formatRupees(outstanding)} outstanding'),
            trailing: [
              GlassIconButton(
                icon: Icons.person_add_alt_1_rounded,
                tooltip: 'Add customer',
                onPressed: () => showAddCustomerSheet(context),
              ),
            ],
          ),
          SliverPadding(
            padding: context.contentPadding,
            sliver: SliverToBoxAdapter(child: _buildControls(context)),
          ),
          AsyncValueSliver<List<Customer>>(
            value: customers,
            onRetry: () => ref.invalidate(customersControllerProvider),
            loading: Padding(
                padding: context.contentPadding, child: const SkeletonList()),
            isEmpty: (list) => list.isEmpty,
            empty: EmptyState(
              icon: Icons.menu_book_rounded,
              title: 'Your khata is empty',
              message:
                  'Add the customers you give credit to, and Billora will keep track of what they owe.',
              actionLabel: 'Add first customer',
              onAction: () => showAddCustomerSheet(context),
            ),
            data: (all) {
              final visible = _visible(all);
              if (visible.isEmpty) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.xxl),
                    child: Text(
                      'No customers match "${_query.trim()}".',
                      textAlign: TextAlign.center,
                      style: context.text.bodyMedium
                          ?.copyWith(color: context.palette.textMuted),
                    ),
                  ),
                );
              }
              return SliverPadding(
                padding: context.contentPadding,
                sliver: SliverList.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final customer = visible[i];
                    return Padding(
                      key: ValueKey(customer.id ?? customer.fullName),
                      padding: const EdgeInsets.only(bottom: Space.m),
                      child: EntranceTransition(
                        index: i,
                        child: CustomerTile(
                          customer: customer,
                          onTap: () => showCustomerSheet(context, customer),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
          SliverToBoxAdapter(child: SizedBox(height: context.navBarClearance)),
        ],
      ),
    );
  }

  Widget _buildControls(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            onChanged: (v) => setState(() => _query = v),
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              hintText: 'Search name or phone',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: Space.m),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final f in CustomerFilter.values)
                ChoiceChip(
                  label: Text(
                    switch (f) {
                      CustomerFilter.all => 'All',
                      CustomerFilter.withDues => 'With dues',
                      CustomerFilter.settled => 'Settled',
                    },
                  ),
                  selected: _filter == f,
                  onSelected: (_) => setState(() => _filter = f),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
