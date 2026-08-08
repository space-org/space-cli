import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:space_cli/src/commands/card/card_add_media_command.dart';
import 'package:space_cli/src/db/database.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';
import 'package:uuid/uuid.dart';

void main() {
  late Directory tmp;
  late _InMemorySpaceDatabase db;
  late String cardId;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('space-cli-test-');
    db = _InMemorySpaceDatabase.fresh();
    cardId = const Uuid().v4();
    db.execute('INSERT INTO ps_data__Card (id, data) VALUES (?, ?)', [
      cardId,
      jsonEncode({
        'front': 'Q',
        'back': 'A',
        'position': 0,
        'mirrorCardId': null,
        'deckId': 'deck-1',
        'groupId': null,
        'createdAt': '2024-01-01T00:00:00.000Z',
        'updatedAt': '2024-01-01T00:00:00.000Z',
        'deletedAt': null,
      }),
    ]);
  });

  tearDown(() {
    db.dispose();
    tmp.deleteSync(recursive: true);
  });

  CommandRunner<void> runner() {
    return CommandRunner<void>('test', 'test')
      ..addCommand(_Card(CardAddMediaCommand(db, mediaDirOverride: tmp.path)));
  }

  test('copies file, appends markdown to selected side, writes crud', () async {
    final src = File(p.join(tmp.path, 'src.png'))
      ..writeAsBytesSync([1, 2, 3, 4]);

    await runner().run(['card', 'add-media', cardId, src.path, '--alt', 'X']);

    // File exists with UUID v1 + .png extension
    final files =
        tmp
            .listSync()
            .whereType<File>()
            .where((f) => f.path != src.path)
            .toList();
    expect(files, hasLength(1));
    final stored = files.single;
    expect(stored.path, endsWith('.png'));
    expect(stored.readAsBytesSync(), [1, 2, 3, 4]);

    // Card back was updated with markdown embed
    final row =
        db.queryOne('SELECT data FROM ps_data__Card WHERE id = ?', [cardId])!;
    final data = jsonDecode(row['data'] as String) as Map<String, dynamic>;
    final fileName = p.basename(stored.path);
    expect(data['back'], 'A\n\n![X](http://localhost/$fileName)');
    expect(data['front'], 'Q');

    // ps_crud entry with PATCH op was written
    final crud = db.query('SELECT data FROM ps_crud');
    expect(crud, hasLength(1));
    final crudData =
        jsonDecode(crud.first['data'] as String) as Map<String, dynamic>;
    expect(crudData['op'], 'PATCH');
    expect(crudData['type'], 'Card');
    expect(crudData['id'], cardId);
    final patchFields = crudData['data'] as Map<String, dynamic>;
    expect(patchFields['back'], data['back']);
    expect(patchFields.containsKey('updatedAt'), isTrue);
  });

  test('--side front appends to front instead of back', () async {
    final src = File(p.join(tmp.path, 'src.jpg'))..writeAsBytesSync([9]);

    await runner().run([
      'card',
      'add-media',
      cardId,
      src.path,
      '--side',
      'front',
      '--alt',
      'front-img',
    ]);

    final row =
        db.queryOne('SELECT data FROM ps_data__Card WHERE id = ?', [cardId])!;
    final data = jsonDecode(row['data'] as String) as Map<String, dynamic>;
    expect(data['front'], startsWith('Q\n\n![front-img](http://localhost/'));
    expect(data['back'], 'A');
  });

  test('rejects unsupported extension', () async {
    final src = File(p.join(tmp.path, 'src.txt'))..writeAsBytesSync([1]);

    await runner().run(['card', 'add-media', cardId, src.path]);

    // No files copied besides the source
    final extras =
        tmp
            .listSync()
            .whereType<File>()
            .where((f) => f.path != src.path)
            .toList();
    expect(extras, isEmpty);

    // Card unchanged
    final row =
        db.queryOne('SELECT data FROM ps_data__Card WHERE id = ?', [cardId])!;
    final data = jsonDecode(row['data'] as String) as Map<String, dynamic>;
    expect(data['back'], 'A');
  });

  test('rejects file > 10 MB', () async {
    final src = File(p.join(tmp.path, 'big.png'))
      ..writeAsBytesSync(List<int>.filled(10 * 1024 * 1024 + 1, 0));

    await runner().run(['card', 'add-media', cardId, src.path]);

    final extras =
        tmp
            .listSync()
            .whereType<File>()
            .where((f) => f.path != src.path)
            .toList();
    expect(extras, isEmpty);
  });
}

/// Minimal wrapper so CardAddMediaCommand can be invoked as `card add-media …`.
class _Card extends Command<void> {
  _Card(CardAddMediaCommand child) {
    addSubcommand(child);
  }

  @override
  String get name => 'card';

  @override
  String get description => 'test card';
}

/// In-memory SpaceDatabase for unit tests. Creates just the tables the
/// command touches (ps_data__Card, ps_crud, ps_tx).
class _InMemorySpaceDatabase implements SpaceDatabase {
  _InMemorySpaceDatabase._(this._db);

  factory _InMemorySpaceDatabase.fresh() {
    final db =
        sqlite3.openInMemory()
          ..execute(
            'CREATE TABLE ps_data__Card (id TEXT PRIMARY KEY, data TEXT)',
          )
          ..execute(
            'CREATE TABLE ps_crud (id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'data TEXT, tx_id INTEGER)',
          )
          ..execute(
            'CREATE TABLE ps_tx (id INTEGER PRIMARY KEY, next_tx INTEGER)',
          )
          ..execute('INSERT INTO ps_tx (id, next_tx) VALUES (1, 1)');
    return _InMemorySpaceDatabase._(db);
  }

  final Database _db;

  @override
  List<Map<String, dynamic>> query(
    String sql, [
    List<Object?> params = const [],
  ]) {
    return _db.select(sql, params).map(Map<String, dynamic>.from).toList();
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
    _db.execute(sql, params);
  }

  @override
  void transaction(void Function() body) {
    _db.execute('BEGIN');
    try {
      body();
      _db.execute('COMMIT');
    } catch (e) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  @override
  void dispose() => _db.dispose();
}
