import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/widgets/glass/ambient_background.dart';
import '../../../core/widgets/glass/glass_overlays.dart';
import '../../../core/widgets/glass/glass_surface.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_views.dart';
import '../../inventory/application/inventory_controller.dart';
import '../../inventory/domain/inventory_item.dart';
import '../application/billing_controllers.dart';
import 'widgets/cart_line_tile.dart';

/// Review and correct the detected items before charging. Detection is a
/// suggestion — the cashier always has the final say on what's billed.
class CheckoutScreen extends ConsumerWidget {
  const CheckoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartControllerProvider);
    final notifier = ref.read(cartControllerProvider.notifier);

    return GlassScaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: cart.isEmpty && cart.unmatchedLabels.isEmpty
          ? EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Nothing on this bill yet',
              message:
                  'Add items from your inventory, or go back and scan the counter.',
              actionLabel: 'Add items',
              onAction: () => showAddItemSheet(context),
            )
          : ListView(
              padding: context.contentPadding
                  .copyWith(top: Space.s, bottom: Space.xxxl * 3),
              children: [
                if (cart.unmatchedLabels.isNotEmpty) ...[
                  _UnmatchedBanner(
                      labels: cart.unmatchedLabels,
                      onDismiss: notifier.dismissUnmatched),
                  const SizedBox(height: Space.l),
                ],
                for (final (i, line) in cart.lines.indexed)
                  Padding(
                    key: ValueKey(line.key),
                    padding: const EdgeInsets.only(bottom: Space.m),
                    child: EntranceTransition(
                      index: i,
                      child: CartLineTile(
                        line: line,
                        onIncrement: () => notifier.increment(i),
                        onDecrement: () => notifier.decrement(i),
                        onRemove: () => notifier.remove(i),
                        onSelectOption: (o) => notifier.selectOption(i, o),
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: () => showAddItemSheet(context),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add item manually'),
                ),
              ],
            ),
      bottomNavigationBar: cart.isEmpty ? null : const _TotalBar(),
    );
  }
}

class _TotalBar extends ConsumerWidget {
  const _TotalBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // `select`: the bar rebuilds only when the subtotal or unit count changes.
    final subtotal =
        ref.watch(cartControllerProvider.select((c) => c.subtotal));
    final units = ref.watch(cartControllerProvider.select((c) => c.unitCount));
    return SafeArea(
      minimum: const EdgeInsets.all(Space.l),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(maxWidth: Breakpoints.maxContentWidth),
          child: GlassSurface(
            blur: true,
            borderRadius: BorderRadius.circular(Radii.xl),
            padding: const EdgeInsets.all(Space.l),
            // Stacked rather than side by side, so a long total or a large
            // text-scale setting never squeezes the amount or the action.
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$units item${units == 1 ? '' : 's'}',
                      style: context.text.bodyMedium,
                    ),
                    const SizedBox(width: Space.m),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: AnimatedAmount(
                          amount: subtotal,
                          semanticsPrefix: 'Total ',
                          style: context.text.displaySmall,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.m),
                FilledButton.icon(
                  onPressed: () => context.push(Routes.checkoutCustomer),
                  icon: const Icon(Icons.menu_book_rounded),
                  label: const Text('Charge to khata'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _UnmatchedBanner extends StatelessWidget {
  const _UnmatchedBanner({required this.labels, required this.onDismiss});

  final List<String> labels;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final amber = context.palette.amber;
    return GlassSurface(
      tint: amber,
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.m),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Icon(Icons.help_outline_rounded, color: amber),
          ),
          const SizedBox(width: Space.m),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Detected but not in your inventory',
                    style: context.text.titleSmall),
                const SizedBox(height: Space.xxs),
                Text(labels.join(', '), style: context.text.bodyMedium),
                const SizedBox(height: Space.xs),
                Text(
                  'Add them to inventory with a price so they\'re billed next time.',
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          IconButton(
              tooltip: 'Dismiss',
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: onDismiss),
        ],
      ),
    );
  }
}

/// Manual fallback for missed or wrong detections: pick from inventory.
Future<void> showAddItemSheet(BuildContext context) => showGlassSheet<void>(
    context: context, builder: (_) => const _AddItemSheet());

class _AddItemSheet extends ConsumerStatefulWidget {
  const _AddItemSheet();

  @override
  ConsumerState<_AddItemSheet> createState() => _AddItemSheetState();
}

class _AddItemSheetState extends ConsumerState<_AddItemSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final inventory = ref.watch(inventoryControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Add item', style: context.text.headlineSmall),
        const SizedBox(height: Space.m),
        TextField(
          autofocus: true,
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
              hintText: 'Search inventory',
              prefixIcon: Icon(Icons.search_rounded)),
        ),
        const SizedBox(height: Space.m),
        SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.45,
          child: inventory.when(
            skipLoadingOnRefresh: true,
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorState(
                error: e,
                onRetry: () => ref.invalidate(inventoryControllerProvider)),
            data: (items) {
              final q = normalizeProductName(_query);
              final visible = items
                  .where((i) =>
                      i.isSellable && (q.isEmpty || i.matchKey.contains(q)))
                  .toList()
                ..sort((a, b) =>
                    a.name.toLowerCase().compareTo(b.name.toLowerCase()));
              if (visible.isEmpty) {
                return Center(
                  child: Text('No matching items with a price.',
                      style: context.text.bodyMedium),
                );
              }
              return ListView.builder(
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final item = visible[i];
                  return ListTile(
                    title: Text(item.name),
                    subtitle: Text(item.priceSummary),
                    trailing: const Icon(Icons.add_circle_outline_rounded),
                    onTap: () {
                      ref.read(cartControllerProvider.notifier).add(item);
                      showAppSnackBar(context, '${item.name} added');
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
