import 'package:flutter/material.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/billora_palette.dart';
import '../../../../app/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/glass/glass_surface.dart';
import '../../domain/cart.dart';

/// One line of the bill: item, pack-size choice, quantity stepper, total.
///
/// Stateless and callback-driven, so it rebuilds only when its [line]
/// changes and is trivial to widget-test in isolation.
class CartLineTile extends StatelessWidget {
  const CartLineTile({
    super.key,
    required this.line,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
    required this.onSelectOption,
  });

  final CartLine line;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onRemove;
  final ValueChanged<int> onSelectOption;

  @override
  Widget build(BuildContext context) {
    final options = line.item.priceOptions;
    return GlassSurface(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.m, Space.s, Space.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(line.item.name, style: context.text.titleMedium),
                    Text(
                      '${formatRupees(line.unitPrice)} · ${line.option.label}',
                      style: context.text.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove ${line.item.name}',
                icon: const Icon(Icons.close_rounded, size: 20),
                color: context.palette.textMuted,
                onPressed: onRemove,
              ),
            ],
          ),
          if (options.length > 1) ...[
            const SizedBox(height: Space.s),
            Wrap(
              spacing: Space.s,
              runSpacing: Space.s,
              children: [
                for (final (i, o) in options.indexed)
                  ChoiceChip(
                    label: Text(o.label),
                    selected: i == line.optionIndex,
                    onSelected: (_) => onSelectOption(i),
                  ),
              ],
            ),
          ],
          const SizedBox(height: Space.s),
          Row(
            children: [
              _Stepper(
                quantity: line.quantity,
                itemName: line.item.name,
                onIncrement: onIncrement,
                onDecrement: onDecrement,
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: Space.s),
                child: Text(formatRupees(line.total),
                    style: context.text.titleLarge?.money),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.quantity,
    required this.itemName,
    required this.onIncrement,
    required this.onDecrement,
  });

  final int quantity;
  final String itemName;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.colors.onSurface.withOpacity(0.06),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'One less $itemName',
            icon: const Icon(Icons.remove_rounded),
            onPressed: quantity > 1 ? onDecrement : null,
          ),
          Semantics(
            label: 'Quantity $quantity',
            excludeSemantics: true,
            child: SizedBox(
              width: 28,
              child: AnimatedSwitcher(
                duration: Motion.fast,
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: Text(
                  '$quantity',
                  key: ValueKey(quantity),
                  textAlign: TextAlign.center,
                  style: context.text.titleMedium?.money,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'One more $itemName',
            icon: const Icon(Icons.add_rounded),
            onPressed: onIncrement,
          ),
        ],
      ),
    );
  }
}
