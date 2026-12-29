import 'dart:async';
import 'dart:io';

import 'package:gmu_server/io.dart';

Future<void> main() async {
  final config = ServerConfig.fromEnvironment(Platform.environment);
  final server = await startServer(config);
  stdout.writeln('GMU Message server is listening on port ${server.port}');

  // Docker sends SIGTERM and Ctrl+C sends SIGINT. Closing properly writes the
  // last of the database log back into the main file.
  final stop = Completer<void>();
  for (final signal in [ProcessSignal.sigint, ProcessSignal.sigterm]) {
    signal.watch().listen((_) {
      if (!stop.isCompleted) stop.complete();
    });
  }
  await stop.future;
  await server.close();
  exit(0);
}
