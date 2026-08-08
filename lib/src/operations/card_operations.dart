import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../db/database.dart';
import '../db/queries.dart';
import '../models/card.dart';
import 'id_resolution.dart';
import 'operation_error.dart';
import 'operation_models.dart';

class CardOperations {
  CardOperations(
    this.readDb,
    this.writeDb, {
    DateTime Function()? now,
    String Function()? newId,
  }) : _now = now ?? (() => DateTime.now().toUtc()),
       _newId = newId ?? (const Uuid().v4);

  final SpaceDatabase readDb;
  final SpaceDatabase writeDb;
  final DateTime Function() _now;
  final String Function() _newId;

  List<CardSearchItem> searchCards(
    String query, {
    String? deckId,
    int limit = 20,
  }) {
    if (query.trim().isEmpty) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.invalidArgument,
        'Search query must not be blank.',
      );
    }
    if (limit < 1 || limit > 100) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.limitExceeded,
        'limit must be between 1 and 100.',
      );
    }

    final pattern = '%$query%';
    final rows =
        deckId == null
            ? readDb.query(Queries.searchCards, [pattern, pattern, limit])
            : readDb.query(Queries.searchCardsInDeck, [
              pattern,
              pattern,
              resolveDeckIdStrict(readDb, deckId),
              limit,
            ]);
    return [
      for (final row in rows)
        CardSearchItem(
          card: SpaceCard.fromRow(row),
          deckName: row['deckName'] as String? ?? '',
        ),
    ];
  }

  CreatedCards createCards(String deckIdOrPrefix, List<NewCardInput> inputs) {
    if (inputs.isEmpty) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.invalidArgument,
        'cards must contain at least one item.',
      );
    }
    if (inputs.length > 100) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.limitExceeded,
        'cards must contain at most 100 items.',
      );
    }

    final deckId = resolveDeckIdStrict(writeDb, deckIdOrPrefix);
    final resolvedGroups = <String?>[];
    for (final input in inputs) {
      resolvedGroups.add(
        input.groupId == null
            ? null
            : resolveGroupIdStrict(writeDb, input.groupId!, deckId: deckId),
      );
    }

    final posRow = writeDb.queryOne(Queries.nextCardPosition, [deckId]);
    final firstPosition = posRow?['nextPosition'] as int? ?? 0;
    final now = _now().toIso8601String();
    final cards = <SpaceCard>[];
    final dataById = <String, Map<String, Object?>>{};

    for (var index = 0; index < inputs.length; index++) {
      final input = inputs[index];
      final id = _newId();
      final position = firstPosition + index;
      final data = <String, Object?>{
        'front': input.front,
        'back': input.back,
        'position': position,
        'mirrorCardId': null,
        'deckId': deckId,
        'groupId': resolvedGroups[index],
        'createdAt': now,
        'updatedAt': now,
        'deletedAt': null,
      };
      dataById[id] = data;
      cards.add(SpaceCard.fromRow({'id': id, ...data}));
    }

    try {
      writeDb.transaction(() {
        final txId = _nextTransactionId(writeDb);
        for (final entry in dataById.entries) {
          writeDb
            ..execute(Queries.insertCardData, [
              entry.key,
              jsonEncode(entry.value),
            ])
            ..execute(Queries.insertCrudEntry, [
              jsonEncode({
                'op': 'PUT',
                'type': 'Card',
                'id': entry.key,
                'data': entry.value,
              }),
              txId,
            ]);
        }
      });
    } on SpaceDbException catch (error) {
      if (error.code == SpaceDbErrorCode.locked) {
        rethrow;
      }
      throw const SpaceOperationException(
        SpaceOperationErrorCode.writeFailed,
        'The cards could not be written to the local Space database.',
      );
    } on Object catch (_) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.writeFailed,
        'The cards could not be written to the local Space database.',
      );
    }

    return CreatedCards(deckId: deckId, cards: cards);
  }

  UpdatedCard updateCard(
    String cardIdOrPrefix, {
    String? front,
    String? back,
    int? position,
    String? groupId,
  }) {
    if (front == null && back == null && position == null && groupId == null) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.invalidArgument,
        'Provide at least one field to update.',
      );
    }
    if (position != null && position < 0) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.invalidArgument,
        'Position must be a non-negative integer.',
      );
    }

    final cardId = resolveCardIdStrict(writeDb, cardIdOrPrefix);
    final rawRow = writeDb.queryOne(Queries.cardRawData, [cardId]);
    if (rawRow == null) {
      throw SpaceOperationException(
        SpaceOperationErrorCode.notFound,
        "Card '$cardIdOrPrefix' was not found.",
      );
    }
    final existing =
        jsonDecode(rawRow['data'] as String) as Map<String, dynamic>;
    final changed = <String, Object?>{'updatedAt': _now().toIso8601String()};
    final changedNames = <String>[];
    if (front != null) {
      changed['front'] = front;
      changedNames.add('front');
    }
    if (back != null) {
      changed['back'] = back;
      changedNames.add('back');
    }
    if (position != null) {
      changed['position'] = position;
      changedNames.add('position');
    }
    if (groupId != null) {
      final deckId = existing['deckId'] as String;
      changed['groupId'] = resolveGroupIdStrict(
        writeDb,
        groupId,
        deckId: deckId,
      );
      changedNames.add('group');
    }
    final updated = <String, Object?>{...existing, ...changed};

    try {
      writeDb.transaction(() {
        final txId = _nextTransactionId(writeDb);
        writeDb
          ..execute(Queries.updateCardData, [jsonEncode(updated), cardId])
          ..execute(Queries.insertCrudEntry, [
            jsonEncode({
              'op': 'PATCH',
              'type': 'Card',
              'id': cardId,
              'data': changed,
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
        'The card could not be updated in the local Space database.',
      );
    } on Object catch (_) {
      throw const SpaceOperationException(
        SpaceOperationErrorCode.writeFailed,
        'The card could not be updated in the local Space database.',
      );
    }

    return UpdatedCard(
      card: SpaceCard.fromRow({'id': cardId, ...updated}),
      changedFields: changedNames,
    );
  }
}

int? _nextTransactionId(SpaceDatabase db) {
  final row = db.queryOne(Queries.getNextTxId);
  return row?['next_tx - 1'] as int?;
}
