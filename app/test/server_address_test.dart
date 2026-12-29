import 'package:flutter_test/flutter_test.dart';
import 'package:gmu_message/data/server_address.dart';

void main() {
  test('fills in the scheme that fits', () {
    String? read(String text) => ServerAddress.parse(text).uri?.toString();
    expect(read('192.168.1.5:8080'), 'http://192.168.1.5:8080');
    expect(read('localhost:8080'), 'http://localhost:8080');
    expect(read('chat.example.com'), 'https://chat.example.com');
    expect(read(' https://chat.example.com/path '), 'https://chat.example.com');
  });

  test('refuses unencrypted connections over the internet', () {
    for (final bad in [
      'http://chat.example.com',
      'http://8.8.8.8',
      'http://172.32.0.1',
      'http://10.evil.com',
      'ftp://localhost',
      '',
      'not an address',
    ]) {
      expect(ServerAddress.parse(bad).uri, isNull, reason: bad);
      expect(ServerAddress.parse(bad).problem, isNotNull, reason: bad);
    }
  });
}
