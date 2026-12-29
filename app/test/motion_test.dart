import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/widgets/motion.dart';

void main() {
  Widget list(List<String> names, {bool isStill = false}) => MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: isStill),
      child: child!,
    ),
    home: ListView(
      children: [
        for (final (i, name) in names.indexed)
          GlideToIndex(
            key: ValueKey(name),
            index: i,
            child: SizedBox(height: 50, child: Text(name)),
          ),
      ],
    ),
  );

  double top(WidgetTester tester, String name) =>
      tester.getTopLeft(find.text(name)).dy;

  testWidgets('a row glides from its old place to its new one', (tester) async {
    await tester.pumpWidget(list(['a', 'b', 'c']));
    await tester.pumpWidget(list(['c', 'a', 'b']));
    expect(top(tester, 'c'), 100, reason: 'starts where it was');
    expect(top(tester, 'a'), 0);

    await tester.pump(const Duration(milliseconds: 150));
    expect(top(tester, 'c'), inExclusiveRange(0, 100));

    await tester.pumpAndSettle();
    expect(top(tester, 'c'), 0);
    expect(top(tester, 'a'), 50);
  });

  testWidgets('turning around in the middle does not jump', (tester) async {
    await tester.pumpWidget(list(['a', 'b']));
    await tester.pumpWidget(list(['b', 'a']));
    await tester.pump(const Duration(milliseconds: 150));
    final before = top(tester, 'b');
    await tester.pumpWidget(list(['a', 'b']));
    expect(top(tester, 'b'), moreOrLessEquals(before));
  });

  testWidgets('nothing moves when animations are turned off', (tester) async {
    await tester.pumpWidget(list(['a', 'b'], isStill: true));
    await tester.pumpWidget(list(['b', 'a'], isStill: true));
    expect(top(tester, 'b'), 0);

    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Entrance(order: 5, child: SizedBox()),
      ),
    );
    final fade = tester.widget<FadeTransition>(find.byType(FadeTransition));
    expect(fade.opacity.value, 1);
  });

  testWidgets('entrances only play while the page is new', (tester) async {
    double opacity() => tester
        .widget<FadeTransition>(find.byType(FadeTransition))
        .opacity
        .value;
    Widget page(DateTime openedAt) => OpenedAt(
      openedAt,
      key: ValueKey(openedAt),
      child: const Entrance(child: SizedBox()),
    );

    await tester.pumpWidget(page(DateTime.now()));
    expect(opacity(), 0);
    await tester.pumpAndSettle();
    expect(opacity(), 1);

    await tester.pumpWidget(
      page(DateTime.now().subtract(const Duration(minutes: 1))),
    );
    expect(opacity(), 1);
  });
}
