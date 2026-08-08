import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../utils/platform_paths.dart';

/// SQLite connection to the local Space database.
abstract class SpaceDatabase {
  /// Opens the Space database.
  ///
  /// If [dbPath] is provided, it overrides the default
  /// platform path.
  /// If [readOnly] is false, opens in read-write mode for
  /// write commands.
  /// Throws [SpaceDbException] if the database cannot be
  /// opened.
  static SpaceDatabase open({String? dbPath, bool readOnly = true}) {
    final path = dbPath ?? getDefaultDbPath();

    if (!File(path).existsSync()) {
      throw SpaceDbException(
        'Database not found at $path. '
        'Is the Space app installed?',
        code: SpaceDbErrorCode.notFound,
      );
    }

    try {
      final mode = readOnly ? OpenMode.readOnly : OpenMode.readWrite;
      final db = sqlite3.open(path, mode: mode);

      if (!readOnly) {
        db.execute('PRAGMA busy_timeout = 5000;');
      }

      // Validate that PowerSync tables exist
      final result = db.select(
        'SELECT name FROM sqlite_master '
        "WHERE type='table' "
        "AND name='ps_data__Deck'",
      );
      if (result.isEmpty) {
        db.dispose();
        throw SpaceDbException(
          'Database at $path does not contain Space data. '
          'Has the app been synced at least once?',
        );
      }

      return _SqliteSpaceDatabase(db);
    } on SqliteException catch (e) {
      throw _translateSqliteException(e);
    }
  }

  /// Executes a SELECT query and returns rows as maps.
  List<Map<String, dynamic>> query(
    String sql, [
    List<Object?> params = const [],
  ]);

  /// Executes a SELECT query and returns the first row,
  /// or null.
  Map<String, dynamic>? queryOne(String sql, [List<Object?> params = const []]);

  /// Executes an INSERT/UPDATE/DELETE statement.
  void execute(String sql, [List<Object?> params = const []]);

  /// Runs [body] inside a SQLite transaction.
  void transaction(void Function() body);

  void dispose();
}

class _SqliteSpaceDatabase implements SpaceDatabase {
  _SqliteSpaceDatabase(this._db);

  final Database _db;

  @override
  List<Map<String, dynamic>> query(
    String sql, [
    List<Object?> params = const [],
  ]) {
    try {
      final result = _db.select(sql, params);
      return result.map(Map<String, dynamic>.from).toList();
    } on SqliteException catch (error) {
      throw _translateSqliteException(error);
    }
  }

  @override
  Map<String, dynamic>? queryOne(
    String sql, [
    List<Object?> params = const [],
  ]) {
    final rows = query(sql, params);
    return rows.isEmpty ? null : rows.first;
  }

  @override
  void execute(String sql, [List<Object?> params = const []]) {
    try {
      _db.execute(sql, params);
    } on SqliteException catch (error) {
      throw _translateSqliteException(error);
    }
  }

  @override
  void transaction(void Function() body) {
    execute('BEGIN');
    try {
      body();
      execute('COMMIT');
    } on Object {
      execute('ROLLBACK');
      rethrow;
    }
  }

  @override
  void dispose() => _db.dispose();
}

enum SpaceDbErrorCode { notFound, locked, invalid }

SpaceDbException _translateSqliteException(SqliteException error) {
  if (error.message.contains('locked') || error.message.contains('busy')) {
    return SpaceDbException(
      'Database is locked. Close the Space app or try again.',
      code: SpaceDbErrorCode.locked,
    );
  }
  return SpaceDbException(
    'The local Space database could not be read or written.',
  );
}

class SpaceDbException implements Exception {
  SpaceDbException(this.message, {this.code = SpaceDbErrorCode.invalid});

  final String message;
  final SpaceDbErrorCode code;

  @override
  String toString() => message;
}
