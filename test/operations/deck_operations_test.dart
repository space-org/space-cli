import 'dart:convert';

import 'package:space_cli/src/operations/deck_operations.dart';
import 'package:space_cli/src/operations/operation_error.dart';
import 'package:space_cli/src/operations/operation_models.dart';
import 'package:test/test.dart';

import '../support/space_database_fixture.dart';

void main() {
  late SpaceDatabaseFixture db;

  setUp(() {
    db =
        SpaceDatabaseFixture.inMemory()
          ..addDeck(
            id: '11111111-1111-4111-8111-111111111111',
            name: '<b>German</b>',
            description: '<i>Words</i>',
          )
          ..addGroup(
            id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            deckId: '11111111-1111-4111-8111-111111111111',
            name: 'Basics',
          )
          ..addCard(
            id: 'cccccccc-cccc-4ccc-8ccc-ccccccccccc1',
            deckId: '11111111-1111-4111-8111-111111111111',
            front: '<b>Hallo</b>',
            back: 'Hello',
          )
          ..addCard(
            id: 'cccccccc-cccc-4ccc-8ccc-ccccccccccc2',
            deckId: '11111111-1111-4111-8111-111111111111',
            front: 'Tschüss',
            back: 'Bye',
            position: 1,
          );
  });

  tearDown(() => db.dispose());

  test('lists and pages local decks', () {
    final operations = DeckOperations(db, db);

    final decks = operations.listDecks();
    final page = operations.getDeck('1111', cardLimit: 1);

    expect(decks, hasLength(1));
    expect(decks.single.actualCardCount, 2);
    expect(page.deck.name, '<b>German</b>');
    expect(page.groups.single.name, 'Basics');
    expect(page.cards.single.front, '<b>Hallo</b>');
    expect(page.totalCardCount, 2);
    expect(page.hasMore, isTrue);
  });

  test('rejects ambiguous deck prefixes', () {
    db.addDeck(id: '11112222-2222-4222-8222-222222222222', name: 'Another');

    expect(
      () => DeckOperations(db, db).getDeck('1111'),
      throwsA(
        isA<SpaceOperationException>().having(
          (error) => error.code,
          'code',
          SpaceOperationErrorCode.ambiguousId,
        ),
      ),
    );
  });

  test('creates deck and membership in one PowerSync transaction', () {
    final ids = [
      '22222222-2222-4222-8222-222222222222',
      '33333333-3333-4333-8333-333333333333',
    ];
    final operations = DeckOperations(
      db,
      db,
      now: () => DateTime.utc(2026, 8, 8),
      newId: () => ids.removeAt(0),
      coverUrl: () => 'https://example.test/cover.jpg',
    );

    final deck = operations.createDeck(
      const CreateDeckInput(name: 'New deck', description: 'Description'),
    );

    expect(deck.id, '22222222-2222-4222-8222-222222222222');
    expect(
      db.query('SELECT * FROM ps_data__Deck WHERE id = ?', [deck.id]),
      hasLength(1),
    );
    final crud = db.query('SELECT data, tx_id FROM ps_crud ORDER BY id');
    expect(crud, hasLength(2));
    expect(crud.map((row) => row['tx_id']).toSet(), hasLength(1));
    final types =
        crud.map((row) {
          final data =
              jsonDecode(row['data'] as String) as Map<String, dynamic>;
          return data['type'];
        }).toList();
    expect(types, ['Deck', 'DeckMember']);
  });
}
