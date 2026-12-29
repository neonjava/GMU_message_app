import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

final _random = Random.secure();

String _randomText(int bytes) => base64Url
    .encode(List.generate(bytes, (_) => _random.nextInt(256)))
    .replaceAll('=', '');

String newId() => _randomText(16);

String newToken() => _randomText(32);

/// Tokens are random and long, so a fast hash is enough here. Storing only the
/// hash means a leaked database does not contain usable sign-ins.
String hashToken(String token) => sha256.convert(utf8.encode(token)).toString();
