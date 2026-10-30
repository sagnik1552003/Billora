import 'package:flutter/material.dart';

import '../../../app/theme/billora_palette.dart';
import '../../../app/theme/tokens.dart';
import 'glass_surface.dart';

/// Modal bottom sheet rendered as blurred glass. Keyboard-aware: content is
/// lifted by the view insets so form fields stay visible while typing.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    // Root navigator: otherwise the sheet opens inside the tab branch,
    // underneath the shell's floating nav bar.
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: false,
    builder: (sheetContext) {
      final insets = MediaQuery.viewInsetsOf(sheetContext).bottom;
      return Padding(
        padding: EdgeInsets.only(bottom: insets),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: Breakpoints.maxContentWidth),
            child: GlassSurface(
              blur: true,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(Radii.xl)),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                      Space.xl, Space.m, Space.xl, Space.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _DragHandle(),
                      const SizedBox(height: Space.l),
                      Flexible(
                          child: SingleChildScrollView(
                              child: builder(sheetContext))),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 5,
        decoration: BoxDecoration(
          color: context.colors.onSurface.withOpacity(0.2),
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
      ),
    );
  }
}

/// Confirmation dialog for consequential actions (charging a bill to a
/// khata, deleting an item). Returns true only on explicit confirmation.
Future<bool> confirmAction({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Dialog(
      insetPadding: const EdgeInsets.all(Space.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: GlassSurface(
          blur: true,
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: dialogContext.text.titleLarge),
              const SizedBox(height: Space.s),
              Text(message, style: dialogContext.text.bodyMedium),
              const SizedBox(height: Space.xl),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: Space.m),
                  Expanded(
                    child: FilledButton(
                      style: destructive
                          ? FilledButton.styleFrom(
                              backgroundColor: dialogContext.colors.error,
                              foregroundColor: Colors.white,
                            )
                          : null,
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      child: Text(confirmLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return result ?? false;
}

/// Consistent feedback after a mutation. Errors use the AppException message.
void showAppSnackBar(BuildContext context, String message,
    {bool isError = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_rounded,
              color: isError ? context.palette.coral : context.palette.ambientA,
              size: 20,
            ),
            const SizedBox(width: Space.m),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}
