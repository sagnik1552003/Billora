import 'package:flutter/material.dart';

import '../../app/theme/billora_palette.dart';
import '../../app/theme/tokens.dart';
import 'glass/glass_surface.dart';

/// Large-title page header for tab screens, as a sliver so it scrolls away
/// with content instead of permanently consuming vertical space.
class SliverPageHeader extends StatelessWidget {
  const SliverPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing = const [],
  });

  final String title;
  final Widget? subtitle;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Padding(
        // Tab screens draw edge-to-edge under the status bar.
        padding: EdgeInsets.fromLTRB(Space.gutter,
            MediaQuery.paddingOf(context).top + Space.l, Space.l, Space.l),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                      header: true,
                      child: Text(title, style: context.text.headlineLarge)),
                  if (subtitle != null) ...[
                    const SizedBox(height: Space.xs),
                    DefaultTextStyle.merge(
                      style: context.text.bodyMedium
                          ?.copyWith(color: context.palette.textMuted),
                      child: subtitle!,
                    ),
                  ],
                ],
              ),
            ),
            ...trailing,
          ],
        ),
      ),
    );
  }
}

/// Section title with an optional trailing action ("See all").
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.m),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
                header: true,
                child: Text(title, style: context.text.titleLarge)),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// Circular glass icon button for headers (add, sign out, ...). The
/// tooltip doubles as the screen-reader label.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton(
      {super.key,
      required this.icon,
      required this.tooltip,
      required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: BorderRadius.circular(Radii.pill),
      shadow: false,
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        color: context.colors.onSurface,
        onPressed: onPressed,
      ),
    );
  }
}
