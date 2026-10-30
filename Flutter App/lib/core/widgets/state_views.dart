import 'package:flutter/material.dart';

import '../../app/theme/billora_palette.dart';
import '../../app/theme/tokens.dart';
import '../errors/app_exception.dart';
import 'glass/glass_surface.dart';

/// "Nothing here yet" — always says what the user can do next.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return _StateLayout(
      icon: icon,
      iconColor: context.colors.primary,
      title: title,
      message: message,
      action: actionLabel == null
          ? null
          : FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add_rounded),
              label: Text(actionLabel!),
            ),
    );
  }
}

/// Explains a failure and offers a retry when retrying could help.
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final retryable =
        error is! AppException || (error as AppException).isRetryable;
    final isNetwork = error is NetworkException;
    return _StateLayout(
      icon: isNetwork ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
      iconColor: context.palette.coral,
      title: isNetwork ? 'You\'re offline' : 'Couldn\'t load this',
      message: messageFor(error),
      action: onRetry == null || !retryable
          ? null
          : OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
    );
  }
}

class _StateLayout extends StatelessWidget {
  const _StateLayout({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GlassSurface(
                borderRadius: BorderRadius.circular(Radii.l),
                padding: const EdgeInsets.all(Space.l),
                child: Icon(icon, size: 32, color: iconColor),
              ),
              const SizedBox(height: Space.l),
              Text(title,
                  style: context.text.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: Space.s),
              Text(
                message,
                style: context.text.bodyMedium
                    ?.copyWith(color: context.palette.textMuted),
                textAlign: TextAlign.center,
              ),
              if (action != null) ...[
                const SizedBox(height: Space.xl),
                action!
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pulsing placeholder blocks. One animation controller drives every
/// [SkeletonBox] below it, instead of one controller per box.
class SkeletonGroup extends StatefulWidget {
  const SkeletonGroup({super.key, required this.child});

  final Widget child;

  @override
  State<SkeletonGroup> createState() => _SkeletonGroupState();
}

class _SkeletonGroupState extends State<SkeletonGroup>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.45,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0.8;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      liveRegion: true,
      child: ExcludeSemantics(
          child: FadeTransition(opacity: _controller, child: widget.child)),
    );
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox(
      {super.key, this.width, required this.height, this.radius = Radii.s});

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: context.palette.skeleton,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Skeleton for list screens: [count] glass rows shaped like real content,
/// so the layout doesn't jump when data arrives.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 6});

  final int count;

  @override
  Widget build(BuildContext context) {
    return SkeletonGroup(
      child: Column(
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.m),
              child: GlassSurface(
                shadow: false,
                padding: const EdgeInsets.all(Space.l),
                child: Row(
                  children: [
                    const SkeletonBox(
                        width: 44, height: 44, radius: Radii.pill),
                    const SizedBox(width: Space.l),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonBox(width: 120 + (i % 3) * 30, height: 14),
                          const SizedBox(height: Space.s),
                          const SkeletonBox(width: 90, height: 12),
                        ],
                      ),
                    ),
                    const SkeletonBox(width: 64, height: 18),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
