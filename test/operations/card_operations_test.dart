import 'dart:convert';

import 'package:space_cli/src/operations/card_operations.dart';
import 'package:space_cli/src/operations/operation_error.dart';
import 'package:space_cli/src/operations/operation_models.dart';
import 'package:test/test.dart';

import '../support/space_database_fixture.dart';

void main() {
  const deckId = '11111111-1111-4111-8111-111111111111';
  late SpaceDatabaseFixture db;

  setUp(() {
    db =
        SpaceDatabaseFixture.inMemory()
          ..addDeck(id: deckId, name: 'German')
          ..addCard(
            id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            deckId: deckId,
            front: '<b>Hallo</b>',
            back: 'Hello',
          );
  });

  tearDown(() => db.dispose());

  test('searches raw card content within one deck', () {
    final results = CardOperations(db, db).searchCards('Hallo', deckId: '1111');

    expect(results, hasLength(1));
    expect(results.single.card.front, '<b>Hallo</b>');
    expect(results.single.deckName, 'German');
  });

  test('creates an ordered batch with one transaction id', () {
    final ids = [
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb1',
      'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbb2',
    ];
    final operations = CardOperations(
      db,
      db,
      now: () => DateTime.utc(2026, 8, 8),
      newId: () => ids.removeAt(0),
    );

    final created = operations.createCards('1111', const [
      NewCardInput(front: 'One', back: 'Eins'),
      NewCardInput(front: 'Two', back: 'Zwei'),
    ]);

    expect(created.cards.map((card) => card.position), [1, 2]);
    final crud = db.query('SELECT data, tx_id FROM ps_crud ORDER BY id');
    expect(crud, hasLength(2));
    expect(crud.map((row) => row['tx_id']).toSet(), hasLength(1));
    final crudIds = crud.map((row) {
      final data = jsonDecode(row['data'] as String) as Map<String, dynamic>;
      return data['id'];
    });
    expect(crudIds, created.cards.map((card) => card.id));
  });

  test('enforces batch boundaries before writing', () {
    final operations = CardOperations(db, db);

    expect(
      () => operations.createCards(deckId, const []),
      throwsA(isA<SpaceOperationException>()),
    );
    expect(
      () => operations.createCards(
        deckId,
        List.generate(
          101,
          (index) => NewCardInput(front: '$index', back: '$index'),
        ),
      ),
      throwsA(
        isA<SpaceOperationException>().having(
          (error) => error.code,
          'code',
          SpaceOperationErrorCode.limitExceeded,
        ),
      ),
    );
    expect(db.query('SELECT * FROM ps_crud'), isEmpty);
  });

  test('accepts a 100-card atomic batch', () {
    final created = CardOperations(db, db).createCards(
      deckId,
      List.generate(
        100,
        (index) => NewCardInput(front: 'Q$index', back: 'A$index'),
      ),
    );

    expect(created.cards, hasLength(100));
    expect(db.query('SELECT * FROM ps_crud'), hasLength(100));
    expect(db.query('SELECT * FROM ps_data__Card'), hasLength(101));
  });

  test('rolls back card state when CRUD insertion fails', () {
    db.execute('DROP TABLE ps_crud');
    final before = db.query('SELECT * FROM ps_data__Card').length;

    expect(
      () => CardOperations(
        db,
        db,
      ).createCards(deckId, const [NewCardInput(front: 'Q', back: 'A')]),
      throwsA(
        isA<SpaceOperationException>().having(
          (error) => error.code,
          'code',
          SpaceOperationErrorCode.writeFailed,
        ),
      ),
    );
    expect(db.query('SELECT * FROM ps_data__Card'), hasLength(before));
  });

  test('updates only requested content and writes a PATCH', () {
    final result = CardOperations(
      db,
      db,
      now: () => DateTime.utc(2026, 8, 8),
    ).updateCard('aaaa', back: '<i>Hi</i>');

    expect(result.changedFields, ['back']);
    expect(result.card.front, '<b>Hallo</b>');
    expect(result.card.back, '<i>Hi</i>');
    final crud =
        jsonDecode(db.queryOne('SELECT data FROM ps_crud')!['data'] as String)
            as Map<String, dynamic>;
    expect(crud['op'], 'PATCH');
    expect(
      (crud['data'] as Map<String, dynamic>).containsKey('front'),
      isFalse,
    );
  });
}
