import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/glass/ambient_background.dart';
import '../../core/widgets/glass/glass_surface.dart';
import '../../core/widgets/pressable.dart';
import '../../core/widgets/responsive.dart';
import '../theme/billora_palette.dart';
import '../theme/tokens.dart';
import 'routes.dart';

class _Destination {
  const _Destination(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const _destinations = [
  _Destination(
      'Home', Icons.space_dashboard_outlined, Icons.space_dashboard_rounded),
  _Destination('Khata', Icons.menu_book_outlined, Icons.menu_book_rounded),
  _Destination(
      'Inventory', Icons.inventory_2_outlined, Icons.inventory_2_rounded),
];

/// Persistent chrome around the three tabs. `StatefulShellRoute.indexedStack`
/// keeps each tab's scroll position and state alive while switching — the
/// hackathon nav bar pushed a brand-new page on every tap instead.
///
/// Scan is an *action*, not a tab: it opens the camera as a full-screen
/// flow, so the camera is never running behind another tab.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  void _select(int index) {
    HapticFeedback.selectionClick();
    // Tapping the active tab again pops it back to its root.
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    void openScanner() => context.push(Routes.scan);

    if (context.windowSize == WindowSize.expanded) {
      return GlassScaffold(
        body: SafeArea(
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.all(Space.l),
                child: _GlassRail(
                    index: shell.currentIndex,
                    onSelect: _select,
                    onScan: openScanner),
              ),
              Expanded(child: shell),
            ],
          ),
        ),
      );
    }

    return GlassScaffold(
      extendBody: true,
      body: shell,
      bottomNavigationBar: _GlassNavBar(
          index: shell.currentIndex, onSelect: _select, onScan: openScanner),
    );
  }
}

/// Floating, blurred pill — the one place real backdrop blur is always on,
/// because list content scrolls underneath it.
class _GlassNavBar extends StatelessWidget {
  const _GlassNavBar(
      {required this.index, required this.onSelect, required this.onScan});

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.m),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: GlassSurface(
            blur: true,
            borderRadius: BorderRadius.circular(Radii.xl),
            padding: const EdgeInsets.all(Space.s),
            child: Row(
              children: [
                Expanded(
                    child: _NavItem(
                        d: _destinations[0],
                        selected: index == 0,
                        onTap: () => onSelect(0))),
                Expanded(
                    child: _NavItem(
                        d: _destinations[1],
                        selected: index == 1,
                        onTap: () => onSelect(1))),
                _ScanButton(onPressed: onScan),
                Expanded(
                    child: _NavItem(
                        d: _destinations[2],
                        selected: index == 2,
                        onTap: () => onSelect(2))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassRail extends StatelessWidget {
  const _GlassRail(
      {required this.index, required this.onSelect, required this.onScan});

  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      blur: true,
      borderRadius: BorderRadius.circular(Radii.xl),
      padding:
          const EdgeInsets.symmetric(vertical: Space.l, horizontal: Space.s),
      child: SizedBox(
        width: 88,
        child: Column(
          children: [
            _ScanButton(onPressed: onScan),
            const SizedBox(height: Space.xl),
            for (final (i, d) in _destinations.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.s),
                child: _NavItem(
                    d: d, selected: index == i, onTap: () => onSelect(i)),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem(
      {required this.d, required this.selected, required this.onTap});

  final _Destination d;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? context.colors.primary : context.palette.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: '${d.label} tab',
      excludeSemantics: true,
      child: Pressable(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(Radii.l),
          child: AnimatedContainer(
            duration: Motion.medium,
            curve: Motion.emphasized,
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(vertical: Space.s),
            decoration: BoxDecoration(
              color: selected
                  ? context.colors.primary.withOpacity(0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(Radii.l),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(selected ? d.selectedIcon : d.icon, color: color),
                const SizedBox(height: Space.xxs),
                Text(d.label,
                    style: context.text.labelSmall?.copyWith(color: color)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScanButton extends StatelessWidget {
  const _ScanButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.s),
      child: Semantics(
        button: true,
        label: 'Scan items to start a new bill',
        excludeSemantics: true,
        child: Pressable(
          scale: 0.92,
          child: Material(
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            color: Colors.transparent,
            child: Ink(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: p.scanGradient,
                boxShadow: [
                  BoxShadow(
                      color: p.violet.withOpacity(0.45),
                      blurRadius: 18,
                      offset: const Offset(0, 6))
                ],
              ),
              child: InkWell(
                onTap: onPressed,
                child: const Icon(Icons.document_scanner_rounded,
                    color: Colors.white, size: 28),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
