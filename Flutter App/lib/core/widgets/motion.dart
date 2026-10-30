import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/theme/tokens.dart';
import '../utils/formatters.dart';

/// Fades and lifts a child into place on first build. Staggered by [index]
/// (capped, so item 40 doesn't wait 1.6 s) and skipped entirely when the OS
/// "reduce motion" setting is on.
class EntranceTransition extends StatefulWidget {
  const EntranceTransition({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  State<EntranceTransition> createState() => _EntranceTransitionState();
}

class _EntranceTransitionState extends State<EntranceTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: Motion.slow);
  late final Animation<double> _curve =
      CurvedAnimation(parent: _controller, curve: Motion.emphasized);
  Timer? _delay;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isAnimating || _controller.isCompleted || _delay != null) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
      return;
    }
    final steps = widget.index.clamp(0, 8);
    _delay = Timer(Motion.stagger * steps, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _delay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curve,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.06), end: Offset.zero)
            .animate(_curve),
        child: widget.child,
      ),
    );
  }
}

/// A rupee amount that counts smoothly to its new value when it changes —
/// e.g. the outstanding total after a payment is recorded.
///
/// Screen readers hear only the final value, never the intermediate frames.
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount({
    super.key,
    required this.amount,
    this.style,
    this.compact = false,
    this.semanticsPrefix = '',
  });

  final double amount;
  final TextStyle? style;
  final bool compact;
  final String semanticsPrefix;

  String _format(double v) =>
      compact ? formatRupeesCompact(v) : formatRupees(v);

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final finalText = _format(amount);
    return Semantics(
      label: '$semanticsPrefix$finalText',
      excludeSemantics: true,
      child: reduceMotion
          ? Text(finalText, style: style)
          : TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: amount),
              duration: const Duration(milliseconds: 650),
              curve: Motion.emphasized,
              builder: (context, value, _) =>
                  Text(_format(value), style: style),
            ),
    );
  }
}
