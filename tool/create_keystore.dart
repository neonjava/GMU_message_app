/// Creates the key that signs Android releases. Run it once, keep a backup of
/// both files: without them, installed apps can never be updated.
///
///     dart tool/create_keystore.dart
library;

import 'dart:io';

Future<void> main() async {
  final android = Directory.fromUri(Platform.script.resolve('../app/android/'));
  final key = File('${android.path}app/release.jks');
  final properties = File('${android.path}key.properties');
  for (final file in [key, properties]) {
    if (file.existsSync()) {
      _stop('${file.path} already exists. Nothing was changed.');
    }
  }

  final password = _ask('Choose a password for the key: ');
  if (password.length < 6) _stop('It needs at least 6 characters.');
  if (password.contains(r'\')) _stop('Choose one without backslashes.');
  if (_ask('Type it again: ') != password) _stop('The passwords differ.');

  final keytool = await Process.start(
    'keytool',
    [
      ...['-genkeypair', '-keystore', key.path, '-storetype', 'PKCS12'],
      ...['-alias', 'release', '-keyalg', 'RSA', '-keysize', '4096'],
      ...['-validity', '10000', '-dname', 'CN=GMU Message'],
      // Not as an argument, which every program on this computer could read.
      ...['-storepass:env', 'KEY_PASSWORD'],
    ],
    environment: {'KEY_PASSWORD': password},
    mode: ProcessStartMode.inheritStdio,
  );
  if (await keytool.exitCode != 0) _stop('keytool could not create the key.');

  properties.createSync();
  if (!Platform.isWindows) {
    Process.runSync('chmod', ['600', key.path, properties.path]);
  }
  properties.writeAsStringSync('''
storeFile=release.jks
storePassword=$password
keyAlias=release
keyPassword=$password
''');

  stdout.write('''

Created app/android/app/release.jks and app/android/key.properties.
Git ignores both. To let the release workflow sign too:

  base64 -w0 app/android/app/release.jks | gh secret set ANDROID_KEYSTORE
  gh secret set ANDROID_KEY_PROPERTIES < app/android/key.properties
''');
}

/// Reads a line without showing it.
String _ask(String question) {
  stdout.write(question);
  final isTerminal = stdin.hasTerminal;
  if (isTerminal) stdin.echoMode = false;
  try {
    return stdin.readLineSync() ?? '';
  } finally {
    if (isTerminal) stdin.echoMode = true;
    stdout.writeln();
  }
}

Never _stop(String problem) {
  stderr.writeln(problem);
  exit(1);
}
