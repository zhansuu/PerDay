import 'sqlite_platform_native.dart'
    if (dart.library.js_interop) 'sqlite_platform_web.dart'
    as platform;

import 'package:sqflite_common/sqlite_api.dart';

DatabaseFactory get ledgerDatabaseFactory => platform.ledgerDatabaseFactory;
Future<String> defaultLedgerDatabasePath() =>
    platform.defaultLedgerDatabasePath();
