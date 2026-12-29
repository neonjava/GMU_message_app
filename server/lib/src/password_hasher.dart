import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

/// Runs a slow function somewhere that does not block other requests.
typedef BackgroundRunner =
    Future<List<int>> Function(Future<List<int>> Function() work);

/// Argon2id password hashing.
///
/// The defaults follow the OWASP password storage guidance (19 MiB of memory,
/// two passes). The cost is written into every hash, so it can be raised later
/// without locking out existing accounts.
class PasswordHasher {
  PasswordHasher({
    this.memoryKiB = 19456,
    this.iterations = 2,
    BackgroundRunner? runner,
  }) : _run = runner ?? ((work) => work());

  final int memoryKiB;
  final int iterations;
  final BackgroundRunner _run;
  final _random = Random.secure();

  Future<String> hash(String password) async {
    final salt = List.generate(16, (_) => _random.nextInt(256));
    final digest = await _derive(password, salt, memoryKiB, iterations);
    return 'argon2id\$$memoryKiB\$$iterations'
        '\$${base64Encode(salt)}\$${base64Encode(digest)}';
  }

  Future<bool> verify(String password, String stored) async {
    final parts = stored.split(r'$');
    if (parts.length != 5 || parts.first != 'argon2id') return false;
    final expected = base64Decode(parts[4]);
    final actual = await _derive(
      password,
      base64Decode(parts[3]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
    // Compare every byte: stopping early would leak how much of it matched.
    var difference = actual.length ^ expected.length;
    for (var i = 0; i < min(actual.length, expected.length); i++) {
      difference |= actual[i] ^ expected[i];
    }
    return difference == 0;
  }

  Future<List<int>> _derive(
    String password,
    List<int> salt,
    int memory,
    int passes,
  ) => _run(_job(password, salt, memory, passes));

  // Static so the closure captures only plain values. A closure that also
  // held `this` could not be sent to another isolate.
  static Future<List<int>> Function() _job(
    String password,
    List<int> salt,
    int memory,
    int passes,
  ) => () async {
    final key = await DartArgon2id(
      memory: memory,
      parallelism: 1,
      iterations: passes,
      hashLength: 32,
    ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
    return key.extractBytes();
  };
}
