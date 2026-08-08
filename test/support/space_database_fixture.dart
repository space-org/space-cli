import 'dart:convert';

import 'package:space_cli/src/db/database.dart';
import 'package:sqlite3/sqlite3.dart';

class SpaceDatabaseFixture implements SpaceDatabase {
  SpaceDatabaseFixture._(this._db);

  factory SpaceDatabaseFixture.inMemory() {
    return SpaceDatabaseFixture._(sqlite3.openInMemory()).._createSchema();
  }

  factory SpaceDatabaseFixture.file(String path) {
    return SpaceDatabaseFixture._(sqlite3.open(path)).._createSchema();
  }

  factory SpaceDatabaseFixture.openExisting(String path) =>
      SpaceDatabaseFixture._(sqlite3.open(path));

  final Database _db;

  void _createSchema() {
    _db
      ..execute('CREATE TABLE ps_data__Deck (id TEXT PRIMARY KEY, data TEXT)')
      ..execute(
        'CREATE TABLE ps_data__DeckMember (id TEXT PRIMARY KEY, data TEXT)',
      )
      ..execute('CREATE TABLE ps_data__Card (id TEXT PRIMARY KEY, data TEXT)')
      ..execute(
        'CREATE TABLE ps_data__CardGroup (id TEXT PRIMARY KEY, data TEXT)',
      )
      ..execute(
        'CREATE TABLE ps_data__LearningState '
        '(id TEXT PRIMARY KEY, data TEXT)',
      )
      ..execute(
        'CREATE TABLE ps_crud (id INTEGER PRIMARY KEY AUTOINCREMENT, '
        'data TEXT, tx_id INTEGER)',
      )
      ..execute('CREATE TABLE ps_tx (id INTEGER PRIMARY KEY, next_tx INTEGER)')
      ..execute('INSERT INTO ps_tx (id, next_tx) VALUES (1, 1)')
      ..execute(r'''
CREATE VIEW "Deck" AS
SELECT id,
  json_extract(data, '$.name') AS name,
  json_extract(data, '$.description') AS description,
  json_extract(data, '$.frontLanguage') AS frontLanguage,
  json_extract(data, '$.backLanguage') AS backLanguage,
  json_extract(data, '$.cardCount') AS cardCount,
  json_extract(data, '$.createdAt') AS createdAt,
  json_extract(data, '$.deletedAt') AS deletedAt
FROM ps_data__Deck
''')
      ..execute(r'''
CREATE VIEW "DeckMember" AS
SELECT id,
  json_extract(data, '$.userId') AS userId,
  json_extract(data, '$.deckId') AS deckId,
  json_extract(data, '$.roleId') AS roleId,
  json_extract(data, '$.isActive') AS isActive,
  json_extract(data, '$.position') AS position,
  json_extract(data, '$.deletedAt') AS deletedAt
FROM ps_data__DeckMember
''')
      ..execute(r'''
CREATE VIEW "Card" AS
SELECT id,
  json_extract(data, '$.front') AS front,
  json_extract(data, '$.back') AS back,
  json_extract(data, '$.position') AS position,
  json_extract(data, '$.deckId') AS deckId,
  json_extract(data, '$.groupId') AS groupId,
  json_extract(data, '$.mirrorCardId') AS mirrorCardId,
  json_extract(data, '$.createdAt') AS createdAt,
  json_extract(data, '$.deletedAt') AS deletedAt
FROM ps_data__Card
''')
      ..execute(r'''
CREATE VIEW "CardGroup" AS
SELECT id,
  json_extract(data, '$.name') AS name,
  json_extract(data, '$.color') AS color,
  json_extract(data, '$.icon') AS icon,
  json_extract(data, '$.frontLanguage') AS frontLanguage,
  json_extract(data, '$.backLanguage') AS backLanguage,
  json_extract(data, '$.deckId') AS deckId,
  json_extract(data, '$.position') AS position,
  json_extract(data, '$.createdAt') AS createdAt,
  json_extract(data, '$.deletedAt') AS deletedAt
FROM ps_data__CardGroup
''')
      ..execute(r'''
CREATE VIEW "LearningState" AS
SELECT id,
  json_extract(data, '$.userId') AS userId,
  json_extract(data, '$.cardId') AS cardId,
  json_extract(data, '$.nextDueDate') AS nextDueDate,
  json_extract(data, '$.streakKnown') AS streakKnown,
  json_extract(data, '$.fsrsStability') AS fsrsStability,
  json_extract(data, '$.fsrsDifficulty') AS fsrsDifficulty,
  json_extract(data, '$.fsrsState') AS fsrsState,
  json_extract(data, '$.fsrsReps') AS fsrsReps,
  json_extract(data, '$.fsrsLapses') AS fsrsLapses,
  json_extract(data, '$.fsrsLastReview') AS fsrsLastReview,
  json_extract(data, '$.createdAt') AS createdAt
FROM ps_data__LearningState
''');
  }

  void addDeck({
    required String id,
    required String name,
    String userId = 'user-1',
    String description = '',
    bool isActive = true,
    String? deletedAt,
  }) {
    const now = '2026-01-01T00:00:00.000Z';
    execute('INSERT INTO ps_data__Deck (id, data) VALUES (?, ?)', [
      id,
      jsonEncode({
        'name': name,
        'description': description,
        'frontLanguage': 'en',
        'backLanguage': 'de',
        'cardCount': 0,
        'createdAt': now,
        'updatedAt': now,
        'deletedAt': deletedAt,
      }),
    ]);
    execute('INSERT INTO ps_data__DeckMember (id, data) VALUES (?, ?)', [
      'member-$id',
      jsonEncode({
        'userId': userId,
        'deckId': id,
        'roleId': 'OWNER',
        'isActive': isActive ? 1 : 0,
        'position': 0,
        'deletedAt': deletedAt,
      }),
    ]);
  }

  void addCard({
    required String id,
    required String deckId,
    required String front,
    required String back,
    int position = 0,
    String? groupId,
    String? deletedAt,
  }) {
    execute('INSERT INTO ps_data__Card (id, data) VALUES (?, ?)', [
      id,
      jsonEncode({
        'front': front,
        'back': back,
        'position': position,
        'mirrorCardId': null,
        'deckId': deckId,
        'groupId': groupId,
        'createdAt': '2026-01-01T00:00:00.000Z',
        'updatedAt': '2026-01-01T00:00:00.000Z',
        'deletedAt': deletedAt,
      }),
    ]);
  }

  void addGroup({
    required String id,
    required String deckId,
    required String name,
    int position = 0,
  }) {
    execute('INSERT INTO ps_data__CardGroup (id, data) VALUES (?, ?)', [
      id,
      jsonEncode({
        'name': name,
        'color': '#ffffff',
        'icon': 'folder',
        'frontLanguage': 'en',
        'backLanguage': 'de',
        'deckId': deckId,
        'position': position,
        'createdAt': '2026-01-01T00:00:00.000Z',
        'deletedAt': null,
      }),
    ]);
  }

  @override
  List<Map<String, dynamic>> query(
    String sql, [
    List<Object?> params = const [],
  ]) => _db.select(sql, params).map(Map<String, dynamic>.from).toList();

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
    _db.execute(sql, params);
  }

  @override
  void transaction(void Function() body) {
    _db.execute('BEGIN');
    try {
      body();
      _db.execute('COMMIT');
    } on Object {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  @override
  void dispose() => _db.dispose();
}
