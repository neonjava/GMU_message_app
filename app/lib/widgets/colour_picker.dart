import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/palettes.dart';

/// A row of round choices for the colour behind someone's initials.
class AvatarColourPicker extends StatelessWidget {
  const AvatarColourPicker({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  static const _names = [
    'Coral',
    'Honey',
    'Moss',
    'Jade',
    'Sky',
    'Iris',
    'Violet',
    'Rose',
  ];

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    children: [
      for (final (i, colour) in avatarColours.indexed)
        Semantics(
          button: true,
          selected: i == selected,
          label: _names[i],
          child: InkResponse(
            onTap: () => onSelected(i),
            radius: 26,
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: springy,
                  width: i == selected ? 42 : 32,
                  height: i == selected ? 42 : 32,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [colour.$1, colour.$2],
                    ),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white,
                      width: i == selected ? 3.5 : 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
