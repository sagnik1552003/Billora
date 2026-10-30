import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/glass/glass_overlays.dart';
import '../../../core/widgets/glass/glass_surface.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../application/inventory_controller.dart';
import '../domain/inventory_item.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  String _query = '';

  Future<void> _refresh() async {
    try {
      await ref.read(inventoryControllerProvider.notifier).refresh();
    } catch (e) {
      if (mounted) showAppSnackBar(context, messageFor(e), isError: true);
    }
  }

  Future<bool> _confirmDelete(InventoryItem item) async {
    final confirmed = await confirmAction(
      context: context,
      title: 'Delete ${item.name}?',
      message: 'It will no longer be matched when you scan items.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return false;
    try {
      await ref.read(inventoryControllerProvider.notifier).deleteItem(item);
      if (mounted) showAppSnackBar(context, '${item.name} deleted');
    } catch (e) {
      if (mounted) showAppSnackBar(context, messageFor(e), isError: true);
    }
    // The controller already removed the row optimistically, so Dismissible
    // must not animate it out a second time.
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final inventory = ref.watch(inventoryControllerProvider);
    final count = ref.watch(
        inventoryControllerProvider.select((s) => s.valueOrNull?.length));

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPageHeader(
            title: 'Inventory',
            subtitle: count == null
                ? null
                : Text('$count item${count == 1 ? '' : 's'}'),
            trailing: [
              GlassIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Add item',
                onPressed: () => context.push(Routes.newItem),
              ),
            ],
          ),
          SliverPadding(
            padding: context.contentPadding.copyWith(bottom: Space.l),
            sliver: SliverToBoxAdapter(
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Search items',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
          ),
          AsyncValueSliver<List<InventoryItem>>(
            value: inventory,
            onRetry: () => ref.invalidate(inventoryControllerProvider),
            loading: Padding(
                padding: context.contentPadding, child: const SkeletonList()),
            isEmpty: (items) => items.isEmpty,
            empty: EmptyState(
              icon: Icons.inventory_2_outlined,
              title: 'No items yet',
              message:
                  'Add what you sell with its price. Scanned products are matched against this list.',
              actionLabel: 'Add first item',
              onAction: () => context.push(Routes.newItem),
            ),
            data: (items) {
              final q = _query.trim().toLowerCase();
              final visible = items
                  .where((i) =>
                      q.isEmpty ||
                      i.name.toLowerCase().contains(q) ||
                      i.description.toLowerCase().contains(q))
                  .toList()
                ..sort((a, b) =>
                    a.name.toLowerCase().compareTo(b.name.toLowerCase()));
              return SliverPadding(
                padding: context.contentPadding,
                sliver: SliverList.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final item = visible[i];
                    return Padding(
                      key: ValueKey(item.id),
                      padding: const EdgeInsets.only(bottom: Space.m),
                      child: Dismissible(
                        key: ValueKey('dismiss-${item.id}'),
                        direction: DismissDirection.endToStart,
                        confirmDismiss: (_) => _confirmDelete(item),
                        background: const _DeleteBackground(),
                        child: EntranceTransition(
                            index: i, child: _ItemTile(item: item)),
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
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item});

  final InventoryItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isWeighed = item.pricing is WeightPricing;
    return GlassCard(
      onTap: () => context.push(Routes.editItem(item.id!)),
      semanticLabel: '${item.name}, ${item.priceSummary}. Double tap to edit.',
      padding:
          const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: (isWeighed ? p.amber : p.cyan).withOpacity(0.14),
              borderRadius: BorderRadius.circular(Radii.s),
            ),
            child: Icon(
              isWeighed ? Icons.scale_outlined : Icons.local_offer_outlined,
              color: isWeighed ? p.amber : p.cyan,
              size: 22,
            ),
          ),
          const SizedBox(width: Space.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.name,
                    style: context.text.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                if (item.description.isNotEmpty)
                  Text(item.description,
                      style: context.text.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: Space.s),
          Text(
            item.priceSummary,
            style: context.text.labelMedium
                ?.copyWith(color: item.isSellable ? null : p.coral),
          ),
          Icon(Icons.chevron_right_rounded, color: p.textMuted),
        ],
      ),
    );
  }
}

class _DeleteBackground extends StatelessWidget {
  const _DeleteBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: Space.xl),
      decoration: BoxDecoration(
        color: context.palette.coral.withOpacity(0.16),
        borderRadius: BorderRadius.circular(Radii.l),
      ),
      child: Icon(Icons.delete_outline_rounded, color: context.palette.coral),
    );
  }
}
