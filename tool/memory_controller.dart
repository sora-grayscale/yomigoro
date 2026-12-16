import 'package:flutter_test/flutter_test.dart';
import 'package:openreads/database/database_controler.dart';
import 'package:openreads/database/database_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemoryProvider extends Fake implements DatabaseProvider {
  _MemoryProvider(Database database) : db = Future.value(database);
  @override
  final Future<Database> db;
}

class MemoryController extends DatabaseController {
  MemoryController(Database database) : _provider = _MemoryProvider(database);
  final DatabaseProvider _provider;
  @override
  DatabaseProvider get dbClient => _provider;
}
