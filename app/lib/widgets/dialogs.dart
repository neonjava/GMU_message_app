import 'dart:async';

import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../theme/app_theme.dart';
import 'glass.dart';

/// Runs an action and shows a message if it fails. Returns whether it worked.
Future<bool> attempt(
  BuildContext context,
  Future<void> Function() action,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    return true;
  } on Exception catch (error) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(describeError(error))));
    return false;
  }
}

/// Fades the page behind a dialog or sheet and lets the glass grow in.
Future<T?> _showOnGlass<T>(
  BuildContext context, {
  required Alignment alignment,
  required WidgetBuilder builder,
}) => showGeneralDialog<T>(
  context: context,
  barrierDismissible: true,
  barrierLabel: 'Close',
  barrierColor: context.palette.ink.withValues(alpha: 0.18),
  transitionDuration: const Duration(milliseconds: 260),
  pageBuilder: (context, _, _) => SafeArea(
    minimum: const EdgeInsets.all(12),
    child: Align(alignment: alignment, child: builder(context)),
  ),
  transitionBuilder: (context, animation, _, child) {
    final curve = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curve,
      child: ScaleTransition(
        alignment: alignment,
        scale: Tween(begin: 0.92, end: 1.0).animate(curve),
        child: child,
      ),
    );
  },
);

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final answer = await _showOnGlass<bool>(
    context,
    alignment: Alignment.center,
    builder: (context) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Glass(
        radius: 34,
        tint: 0.66,
        blur: 26,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: context.text.titleLarge),
              const SizedBox(height: 8),
              Text(body, style: context.text.bodyMedium),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: Text(action, textAlign: TextAlign.center),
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
  return answer ?? false;
}

class MenuItem {
  const MenuItem(
    this.icon,
    this.label,
    this.onTap, {
    this.isDestructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool isDestructive;
}

/// The rows of a menu. Closes the surrounding page before running the action.
class MenuItems extends StatelessWidget {
  const MenuItems(this.items, {super.key});

  final List<MenuItem> items;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, item) in items.indexed) ...[
        if (i > 0) const Divider(indent: 18, endIndent: 18),
        InkWell(
          onTap: () {
            Navigator.pop(context);
            item.onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    item.label,
                    style: context.text.bodyLarge?.copyWith(
                      color: _colour(context, item),
                    ),
                  ),
                ),
                Icon(item.icon, size: 20, color: _colour(context, item)),
              ],
            ),
          ),
        ),
      ],
    ],
  );

  Color _colour(BuildContext context, MenuItem item) => item.isDestructive
      ? Theme.of(context).colorScheme.error
      : context.palette.ink;
}

void showGlassMenu(BuildContext context, List<MenuItem> items) => unawaited(
  _showOnGlass<void>(
    context,
    alignment: Alignment.bottomCenter,
    builder: (_) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Glass(
        radius: 30,
        tint: 0.62,
        blur: 26,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: MenuItems(items),
        ),
      ),
    ),
  ),
);
