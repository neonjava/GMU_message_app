import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';

import 'app.dart';
import 'cloud/cloud_accounts.dart';
import 'data/local_store.dart';
import 'data/secret_store.dart';
import 'data/session.dart';
import 'widgets/glass.dart';
import 'widgets/smoothness.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Red Hat fonts',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  // Draw behind the status and navigation bars, like the wallpaper should.
  unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
  final starting = FirebaseAccounts.start();
  await Future.wait([Hive.initFlutter(), Lens.load()]);
  final settings = await HiveStore.open('settings');
  final session = Session(
    settings: settings,
    secrets: createSecretStore(settings),
    accounts: await starting,
  );
  // For screenshots and trying things out: the demo without signing in.
  await (const bool.fromEnvironment('DEMO')
      ? session.startDemo()
      : session.restore());
  if (kIsWeb) Smoothness.instance.watchBrowser();
  runApp(GmuMessageApp(session: session));
}
