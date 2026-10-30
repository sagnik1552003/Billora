import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/glass/glass_surface.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/responsive.dart';
import '../../customers/domain/khata_summary.dart';
import '../../customers/presentation/customer_sheets.dart';
import '../../customers/presentation/widgets/customer_tile.dart';
import '../../inventory/application/inventory_controller.dart';
import '../../inventory/domain/inventory_item.dart';

/// The single most important number: money owed to the shop.
class OutstandingHero extends StatelessWidget {
  const OutstandingHero({super.key, required this.summary});

  final KhataSummary summary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GlassSurface(
      borderRadius: BorderRadius.circular(Radii.xl),
      tint: p.coral,
      padding: const EdgeInsets.all(Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.account_balance_wallet_outlined,
                  color: p.coral, size: 20),
              const SizedBox(width: Space.s),
              Text('OUTSTANDING KHATA', style: context.text.labelSmall),
            ],
          ),
          const SizedBox(height: Space.m),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedAmount(
              amount: summary.totalOutstanding,
              semanticsPrefix: 'Outstanding khata ',
              style: context.text.displayLarge,
            ),
          ),
          const SizedBox(height: Space.s),
          Text(
            summary.debtorCount == 0
                ? 'Everyone is settled up 🎉'
                : 'owed by ${summary.debtorCount} of ${summary.customerCount} customers',
            style: context.text.bodyMedium?.copyWith(color: p.textMuted),
          ),
          if (summary.debtorCount > summary.topDebtors.length &&
              summary.topDebtors.isNotEmpty) ...[
            const SizedBox(height: Space.l),
            _ConcentrationBar(summary: summary),
          ],
        ],
      ),
    );
  }
}

/// "Top N customers hold X% of dues" — tells the shopkeeper whether chasing
/// a handful of people would recover most of the money.
class _ConcentrationBar extends StatelessWidget {
  const _ConcentrationBar({required this.summary});

  final KhataSummary summary;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final share = summary.topDebtorShare;
    final pct = (share * 100).round();
    return Semantics(
      label:
          'Top ${summary.topDebtors.length} customers hold $pct percent of all dues',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(Radii.pill),
            child: SizedBox(
              height: 8,
              child: Stack(
                children: [
                  Positioned.fill(
                      child: ColoredBox(color: p.coral.withOpacity(0.15))),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: share),
                    duration: const Duration(milliseconds: 700),
                    curve: Motion.emphasized,
                    builder: (_, v, __) => FractionallySizedBox(
                      widthFactor: v,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                            gradient:
                                LinearGradient(colors: [p.coral, p.amber])),
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.s),
          Text(
            'Top ${summary.topDebtors.length} customers hold $pct% of all dues',
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}

class MetricGrid extends ConsumerWidget {
  const MetricGrid({super.key, required this.summary});

  final KhataSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    // `select` keeps the dashboard from rebuilding when an item is edited
    // without changing the counts.
    final inventory = ref.watch(
      inventoryControllerProvider.select(
        (s) => s.whenData(
          (items) => (
            total: items.length,
            weighed: items.where((i) => i.pricing is WeightPricing).length
          ),
        ),
      ),
    );

    final tiles = [
      _MetricTile(
        icon: Icons.people_alt_outlined,
        color: p.cyan,
        label: 'Customers',
        value: '${summary.customerCount}',
        caption: '${summary.settledCount} settled',
      ),
      _MetricTile(
        icon: Icons.trending_up_rounded,
        color: p.coral,
        label: 'Avg. due',
        value: formatRupeesCompact(summary.averageDue),
        caption: 'per customer who owes',
      ),
      _MetricTile(
        icon: Icons.inventory_2_outlined,
        color: p.violet,
        label: 'Inventory',
        value: inventory.whenOrNull(data: (i) => '${i.total}') ?? '—',
        caption:
            inventory.whenOrNull(data: (i) => '${i.weighed} sold by weight') ??
                (inventory.hasError ? 'couldn\'t load' : 'loading…'),
      ),
      _MetricTile(
        icon: Icons.verified_outlined,
        color: p.emerald,
        label: 'Settled',
        value: summary.customerCount == 0
            ? '—'
            : '${((summary.settledCount / summary.customerCount) * 100).round()}%',
        caption: 'customers with no dues',
      ),
    ];

    final columns = context.windowSize == WindowSize.compact ? 2 : 4;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            (constraints.maxWidth - Space.m * (columns - 1)) / columns;
        return Wrap(
          spacing: Space.m,
          runSpacing: Space.m,
          children: [for (final t in tiles) SizedBox(width: width, child: t)],
        );
      },
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.caption,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: $value, $caption',
      excludeSemantics: true,
      child: GlassSurface(
        padding: const EdgeInsets.all(Space.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: Space.s),
                Expanded(
                    child: Text(label,
                        style: context.text.labelMedium,
                        overflow: TextOverflow.ellipsis)),
              ],
            ),
            const SizedBox(height: Space.m),
            Text(value, style: context.text.headlineMedium?.money),
            Text(caption,
                style: context.text.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ],
        ),
      ),
    );
  }
}

class QuickActions extends StatelessWidget {
  const QuickActions(
      {super.key,
      required this.onScan,
      required this.onAddCustomer,
      required this.onAddItem});

  final VoidCallback onScan;
  final VoidCallback onAddCustomer;
  final VoidCallback onAddItem;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Row(
      children: [
        Expanded(
          child: _ActionCard(
            icon: Icons.document_scanner_rounded,
            label: 'New sale',
            gradient: p.scanGradient,
            onTap: onScan,
          ),
        ),
        const SizedBox(width: Space.m),
        Expanded(
            child: _ActionCard(
                icon: Icons.person_add_alt_1_rounded,
                label: 'Customer',
                onTap: onAddCustomer)),
        const SizedBox(width: Space.m),
        Expanded(
            child: _ActionCard(
                icon: Icons.add_box_outlined, label: 'Item', onTap: onAddItem)),
      ],
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.gradient});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    final solid = gradient != null;
    final content = Padding(
      padding:
          const EdgeInsets.symmetric(horizontal: Space.m, vertical: Space.l),
      child: Column(
        children: [
          Icon(icon, color: solid ? Colors.white : context.colors.primary),
          const SizedBox(height: Space.s),
          Text(
            label,
            style: context.text.labelLarge
                ?.copyWith(color: solid ? Colors.white : null),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
    if (!solid) {
      return GlassCard(
          onTap: onTap,
          padding: EdgeInsets.zero,
          semanticLabel: 'Add $label',
          child: content);
    }
    // The primary action is solid, not glass: interactive elements at the
    // top of the hierarchy get full contrast.
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        borderRadius: BorderRadius.circular(Radii.l),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(gradient: gradient),
          child: InkWell(onTap: onTap, child: content),
        ),
      ),
    );
  }
}

class TopDebtors extends StatelessWidget {
  const TopDebtors({super.key, required this.summary, required this.onSeeAll});

  final KhataSummary summary;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    if (summary.topDebtors.isEmpty) {
      return GlassSurface(
        padding: const EdgeInsets.all(Space.xl),
        child: Text(
          summary.customerCount == 0
              ? 'Add your first customer to start tracking dues.'
              : 'No one owes you anything right now.',
          style: context.text.bodyMedium,
          textAlign: TextAlign.center,
        ),
      );
    }
    final max = summary.topDebtors.first.due;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: 'Who owes the most',
          action: TextButton(onPressed: onSeeAll, child: const Text('See all')),
        ),
        for (final (i, c) in summary.topDebtors.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s),
            child: GlassCard(
              onTap: () => showCustomerSheet(context, c),
              semanticLabel: '${c.fullName} owes ${formatRupees(c.due)}',
              padding: const EdgeInsets.all(Space.m),
              child: Row(
                children: [
                  CustomerAvatar(customer: c, size: 36),
                  const SizedBox(width: Space.m),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(c.fullName,
                                  style: context.text.titleSmall,
                                  overflow: TextOverflow.ellipsis),
                            ),
                            Text(formatRupees(c.due),
                                style: context.text.titleSmall?.money
                                    .copyWith(color: p.coral)),
                          ],
                        ),
                        const SizedBox(height: Space.s),
                        // Bar length ∝ due, relative to the largest debtor.
                        ClipRRect(
                          borderRadius: BorderRadius.circular(Radii.pill),
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(
                                begin: 0, end: max <= 0 ? 0 : c.due / max),
                            duration: Duration(milliseconds: 500 + i * 80),
                            curve: Motion.emphasized,
                            builder: (_, v, __) => LinearProgressIndicator(
                              value: v,
                              minHeight: 6,
                              color: p.coral,
                              backgroundColor: p.coral.withOpacity(0.12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
