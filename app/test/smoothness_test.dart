import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/widgets/smoothness.dart';

void main() {
  Future<bool> after(WidgetTester tester, int gap, {int frames = 90}) async {
    final smoothness = Smoothness();
    for (var i = 0; i < frames; i++) {
      smoothness.add(Duration(milliseconds: i * gap));
    }
    tester.binding.scheduleFrame();
    await tester.pump();
    return smoothness.value;
  }

  testWidgets('live glass is given up only when frames are slow', (
    tester,
  ) async {
    expect(await after(tester, 16), isTrue);
    expect(await after(tester, 60), isFalse);
    expect(await after(tester, 60, frames: 20), isTrue, reason: 'too few');
    expect(await after(tester, 1000), isTrue, reason: 'nothing was moving');
  });
}
