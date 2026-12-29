import 'package:gmu_server/src/rate_limiter.dart';
import 'package:test/test.dart';

void main() {
  var now = DateTime.utc(2026);
  late RateLimiter limiter;
  setUp(() => limiter = RateLimiter(burst: 2, perMinute: 1, clock: () => now));

  test('allows a burst, then refills over time, per key', () {
    expect(
      [for (var i = 0; i < 3; i++) limiter.allow('a')],
      [true, true, false],
    );
    expect(limiter.allow('b'), isTrue);
    now = now.add(const Duration(minutes: 1));
    expect([limiter.allow('a'), limiter.allow('a')], [true, false]);
  });

  test('survives the clock being set back', () {
    limiter.allow('a');
    now = now.subtract(const Duration(days: 1));
    expect(limiter.allow('a'), isTrue);
  });
}
