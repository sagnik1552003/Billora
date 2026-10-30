import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/glass/ambient_background.dart';
import '../../../core/widgets/glass/glass_surface.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/state_views.dart';
import '../application/billing_controllers.dart';

/// Receipt for the bill just charged.
class BillScreen extends ConsumerWidget {
  const BillScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bill = ref.watch(checkoutControllerProvider).valueOrNull;
    final p = context.palette;

    return GlassScaffold(
      appBar:
          AppBar(automaticallyImplyLeading: false, title: const Text('Bill')),
      body: bill == null
          ? EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No recent bill',
              message: 'Bills appear here right after you charge them.',
              actionLabel: 'New sale',
              onAction: () => context.push(Routes.scan),
            )
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: ListView(
                    padding: const EdgeInsets.all(Space.gutter),
                    children: [
                      const EntranceTransition(child: _SuccessBadge()),
                      const SizedBox(height: Space.l),
                      Text(
                        'Added to ${bill.customer.firstName}\'s khata',
                        textAlign: TextAlign.center,
                        style: context.text.titleLarge,
                      ),
                      const SizedBox(height: Space.xs),
                      Center(
                        child: AnimatedAmount(
                          amount: bill.total,
                          semanticsPrefix: 'Bill total ',
                          style: context.text.displayLarge,
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                      EntranceTransition(
                        index: 2,
                        child: GlassSurface(
                          padding: const EdgeInsets.all(Space.l),
                          child: Column(
                            children: [
                              for (final line in bill.lines)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: Space.s),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(line.item.name,
                                                style: context.text.titleSmall),
                                            Text(
                                              '${line.quantity} × ${formatRupees(line.unitPrice)} · ${line.option.label}',
                                              style: context.text.bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      Text(formatRupees(line.total),
                                          style:
                                              context.text.titleSmall?.money),
                                    ],
                                  ),
                                ),
                              const Divider(height: Space.xl),
                              _Row(
                                  label: 'Previous due',
                                  value: formatRupees(bill.previousDue)),
                              _Row(
                                  label: 'This bill',
                                  value: '+ ${formatRupees(bill.total)}'),
                              _Row(
                                label: 'New due',
                                value: formatRupees(bill.customer.due),
                                valueColor: p.coral,
                                emphasized: true,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                      FilledButton.icon(
                        onPressed: () {
                          // `push` resolves against the router's current stack, so it
                          // must run after `go` has committed, i.e. next frame.
                          final router = GoRouter.of(context);
                          router.go(Routes.dashboard);
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => router.push(Routes.scan),
                          );
                        },
                        icon: const Icon(Icons.document_scanner_rounded),
                        label: const Text('Next customer'),
                      ),
                      const SizedBox(height: Space.m),
                      OutlinedButton(
                          onPressed: () => context.go(Routes.dashboard),
                          child: const Text('Done')),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(
      {required this.label,
      required this.value,
      this.valueColor,
      this.emphasized = false});

  final String label;
  final String value;
  final Color? valueColor;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final style =
        emphasized ? context.text.titleMedium : context.text.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style?.money.copyWith(color: valueColor)),
        ],
      ),
    );
  }
}

/// Animated check mark — replaces a static stock illustration that had a
/// white background and didn't work in dark mode.
class _SuccessBadge extends StatelessWidget {
  const _SuccessBadge();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Center(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: reduceMotion ? 1 : 0.6, end: 1),
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: p.brandGradient,
            boxShadow: [
              BoxShadow(
                  color: p.emerald.withOpacity(0.25),
                  blurRadius: 32,
                  offset: const Offset(0, 8))
            ],
          ),
          child: const Icon(Icons.check_rounded,
              color: Colors.white, size: 48, semanticLabel: 'Bill saved'),
        ),
      ),
    );
  }
}
