import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'glass.dart';

/// What a list shows when it has nothing: what belongs here and what to do.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32) + MediaQuery.paddingOf(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlassPanel(
              radius: 28,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Icon(icon, size: 34, color: context.palette.accent),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.text.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(
                color: context.palette.inkSoft,
              ),
            ),
            if (action case final action?) ...[
              const SizedBox(height: 20),
              action,
            ],
          ],
        ),
      ),
    ),
  );
}

/// A glass panel that groups related rows.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.children, this.padding});

  final List<Widget> children;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) => GlassPanel(
    child: Padding(
      padding: padding ?? const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// A settings row: coloured icon, label and an arrow.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.colour,
    required this.label,
    required this.onTap,
    this.isDestructive = false,
  });

  final IconData icon;
  final Color colour;
  final String label;
  final VoidCallback onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: ShapeDecoration(
                shape: smooth(10),
                // At night a colour for every row would be louder than the
                // rows themselves.
                color: p.isDark ? p.raised : null,
                gradient: p.isDark
                    ? null
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.lerp(colour, Colors.white, 0.18)!,
                          colour,
                        ],
                      ),
              ),
              child: Icon(
                icon,
                size: 19,
                color: !p.isDark
                    ? Colors.white
                    : isDestructive
                    ? p.danger
                    : p.ink,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: context.text.bodyLarge?.copyWith(
                  color: isDestructive
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
              ),
            ),
            Icon(
              CupertinoIcons.chevron_forward,
              size: 16,
              color: context.palette.inkSoft.withValues(alpha: 0.7),
            ),
          ],
        ),
      ),
    );
  }
}
