import 'package:sqlite3/wasm.dart';

/// SQLite compiled to WebAssembly. `web/sqlite3.wasm` must come from the same
/// release as the sqlite3 package in pubspec.lock.
Future<CommonDatabase> openDemoDatabase() async {
  final sqlite = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
  sqlite.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
  return sqlite.openInMemory();
}
