import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

Future<CommonDatabase> openDemoDatabase() async => sqlite3.openInMemory();
