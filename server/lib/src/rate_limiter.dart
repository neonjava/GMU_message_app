import 'dart:math';

/// A token bucket per key: short bursts are fine, a steady flood is not.
class RateLimiter {
  RateLimiter({
    required this.burst,
    required this.perMinute,
    required DateTime Function() clock,
  }) : _clock = clock;

  final int burst;
  final double perMinute;
  final DateTime Function() _clock;
  final _buckets = <String, ({double tokens, DateTime at})>{};

  bool allow(String key) {
    final now = _clock();
    if (_buckets.length > 10000) _dropFull(now);
    final tokens = _refilled(_buckets[key], now);
    final allowed = tokens >= 1;
    _buckets[key] = (tokens: allowed ? tokens - 1 : tokens, at: now);
    return allowed;
  }

  double _refilled(({double tokens, DateTime at})? bucket, DateTime now) {
    if (bucket == null) return burst.toDouble();
    // The system clock can be set back. That must not empty the bucket.
    final minutes = max(0, now.difference(bucket.at).inMilliseconds) / 60000;
    final tokens = bucket.tokens + minutes * perMinute;
    return tokens.clamp(0, burst).toDouble();
  }

  /// A full bucket behaves exactly like a missing one, so it can be dropped.
  void _dropFull(DateTime now) =>
      _buckets.removeWhere((_, bucket) => _refilled(bucket, now) >= burst);
}
