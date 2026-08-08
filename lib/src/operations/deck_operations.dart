import 'dart:convert';
import 'dart:math';

import 'package:uuid/uuid.dart';

import '../db/database.dart';
import '../db/queries.dart';
import '../models/card.dart';
import '../models/card_group.dart';
import '../models/deck.dart';
import 'id_resolution.dart';
import 'operation_error.dart';
import 'operation_models.dart';

const _defaultCoverImageUrls = [
  'https://images.unsplash.com/photo-1464802686167-b939a6910659?w=1080&fit=max',
  'https://images.unsplash.com/photo-1462332420958-a05d1e002413?w=1080&fit=max',
  'https://images.unsplash.com/photo-1606125784258-570fc63c22c1?w=1080&fit=max',
  'https://images.unsplash.com/photo-1451187580459-43490279c0fa?w=1080&fit=max',
  'https://images.unsplash.com/photo-1515705576963-95cad62945b6?w=1080&fit=max',
  'https://images.unsplash.com/photo-1610296669228-602fa827fc1f?w=1080&fit=max',
  'https://images.unsplash.com/photo-1608178398319-48f814d0750c?w=1080&fit=max',
  'https://images.unsplash.com/photo-1543722530-d2c3201371e7?w=1080&fit=max',
  'https://images.unsplash.com/photo-1484589065579-248aad0d8b13?w=1080&fit=max',
  'https://images.unsplash.com/photo-1446776811953-b23d57bd21aa?w=1080&fit=max',
];

class DeckOperations {
  DeckOperations(
    this.readDb,
    this.writeDb, {
    DateTime Function()? now,
    String Function()? newId,
    String Function()? coverUrl,
  }) : _now = now ?? (() => DateTime.now().toUtc()),
       _newId = newId ?? (const Uuid().v4),
       _coverUrl =
           coverUrl ??
           (() =>
               _defaultCoverImageUrls[Random().nextInt(
                 _defaultCoverImageUrls.length,
               )]);

  final SpaceDatabase readDb;
  final SpaceDatabase writeDb;
  final DateTime Function() _now;
  final String Function() _newId;
  final String Function() _coverUrl;

  List<DeckListItem> listDecks() {
    final userRow = readDb.queryOne(Queries.currentUserId);
    if (userRow == null) {
      return const [];
    }
    final rows = readDb.query(Queries.allDecks, [
      _now().toIso8601String(),
      userRow['userId'] as String,
    ]);
    return [
      for (final row in rows)
        DeckListItem(
          deck: Deck.fromRow(row),
          actualCardCount: row['actualCardCount'] as int? ?? 0,
          dueCount: row['dueCount'] as int? ?? 0,
          isActive: (row['isActive'] as int? ?? 1) == 1,
        ),
    ];
  }

  DeckPage getDeck(
    String deckIdOrPrefix, {
    int cardOffset = 0,
    int cardLimit = 25,
  }) {
    if (cardOffset < 0) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.invalidArgument,
        'card_offset must be zero or greater.',
      );
    }
    if (cardLimit < 1 || cardLimit > 100) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.limitExceeded,
        'card_limit must be between 1 and 100.',
      );
    }

    final deckId = resolveDeckIdStrict(readDb, deckIdOrPrefix);
    final deckRow = readDb.queryOne(Queries.deckById, [deckId])!;
    final groupRows = readDb.query(Queries.groupsForDeck, [deckId]);
    final cardRows = readDb.query(Queries.cardsForDeckPage, [
      deckId,
      cardLimit,
      cardOffset,
    ]);
    final countRow = readDb.queryOne(Queries.cardCountForDeck, [deckId]);

    return DeckPage(
      deck: Deck.fromRow(deckRow),
      groups: [for (final row in groupRows) CardGroup.fromRow(row)],
      cards: [for (final row in cardRows) SpaceCard.fromRow(row)],
      cardOffset: cardOffset,
      cardLimit: cardLimit,
      totalCardCount: countRow?['cardCount'] as int? ?? 0,
    );
  }

  Deck createDeck(CreateDeckInput input) {
    if (input.name.trim().isEmpty) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.invalidArgument,
        'Deck name must not be blank.',
      );
    }

    final userRow = writeDb.queryOne(Queries.currentUserId);
    if (userRow == null) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.notFound,
        'No local Space user was found.',
      );
    }

    final userId = userRow['userId'] as String;
    final deckId = _newId();
    final memberId = _newId();
    final now = _now().toIso8601String();
    final posRow = writeDb.queryOne(Queries.nextDeckMemberPosition, [userId]);
    final position = posRow?['nextPosition'] as int? ?? 0;
    final deckData = <String, Object?>{
      'name': input.name,
      'description': input.description,
      'frontLanguage': input.frontLanguage,
      'backLanguage': input.backLanguage,
      'createMirrorCard': 0,
      'cardCount': 0,
      'coverImageId': null,
      'coverImageUrl': _coverUrl(),
      'createdAt': now,
      'updatedAt': now,
      'deletedAt': null,
    };
    final memberData = <String, Object?>{
      'userId': userId,
      'deckId': deckId,
      'roleId': 'OWNER',
      'firstName': null,
      'lastName': null,
      'profileImageUrl': null,
      'isActive': 1,
      'position': position,
      'deletedAt': null,
    };

    try {
      writeDb.transaction(() {
        final txId = _nextTransactionId(writeDb);
        writeDb
          ..execute(Queries.insertDeckData, [deckId, jsonEncode(deckData)])
          ..execute(Queries.insertDeckMemberData, [
            memberId,
            jsonEncode(memberData),
          ])
          ..execute(Queries.insertCrudEntry, [
            jsonEncode({
              'op': 'PUT',
              'type': 'Deck',
              'id': deckId,
              'data': deckData,
            }),
            txId,
          ])
          ..execute(Queries.insertCrudEntry, [
            jsonEncode({
              'op': 'PUT',
              'type': 'DeckMember',
              'id': memberId,
              'data': memberData,
            }),
            txId,
          ]);
      });
    } on SpaceDbException catch (error) {
      if (error.code == SpaceDbErrorCode.locked) {
        rethrow;
      }
      throw const SpaceOperationException(
        SpaceOperationErrorCode.writeFailed,
        'The deck could not be written to the local Space database.',
      );
    } on Object catch (_) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.writeFailed,
        'The deck could not be written to the local Space database.',
      );
    }

    return Deck.fromRow({'id': deckId, ...deckData});
  }
}

int? _nextTransactionId(SpaceDatabase db) {
  final row = db.queryOne(Queries.getNextTxId);
  return row?['next_tx - 1'] as int?;
}
