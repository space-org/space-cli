import 'dart:convert';

import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../utils/id_resolver.dart';

class CardReorderCommand extends Command<void> {
  CardReorderCommand(this.db);

  final SpaceDatabase db;

  @override
  String get name => 'reorder';

  @override
  String get description => 'Reorder cards in a deck.';

  @override
  String get invocation =>
      'space card reorder <deck-id> <card-id-1> <card-id-2> ...';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.length < 2) {
      usageException(
        'Provide a deck ID followed by card IDs '
        'in the desired order.\n'
        'Example: space card reorder '
        '<deck-id> <card1> <card2> <card3>',
      );
    }

    final deckId = resolveDeckId(db, args.first);
    final deckRow = db.queryOne(Queries.deckById, [deckId]);
    if (deckRow == null) {
      print(red("Deck '${args.first}' not found."));
      return;
    }

    // Get all card IDs in this deck
    final allCardRows = db.query(Queries.cardIdsForDeck, [deckId]);
    final allCardIds = allCardRows.map((r) => r['id'] as String).toSet();

    // Resolve provided card IDs
    final orderedIds = <String>[];
    for (final partial in args.skip(1)) {
      final resolved = _resolveCardInDeck(partial, allCardIds);
      if (resolved == null) {
        print(red("Card '$partial' not found in this deck."));
        return;
      }
      if (orderedIds.contains(resolved)) {
        print(red('Duplicate card ID: $partial'));
        return;
      }
      orderedIds.add(resolved);
    }

    // Cards not mentioned keep their relative order,
    // appended at the end
    final remaining = allCardIds.where((id) => !orderedIds.contains(id));
    final finalOrder = [...orderedIds, ...remaining];

    final now = DateTime.now().toUtc().toIso8601String();

    db.transaction(() {
      final txRow = db.queryOne(Queries.getNextTxId);
      final txId = txRow?['next_tx - 1'] as int?;

      for (var i = 0; i < finalOrder.length; i++) {
        final cardId = finalOrder[i];
        final rawRow = db.queryOne(Queries.cardRawData, [cardId]);
        if (rawRow == null) {
          continue;
        }

        final data =
            jsonDecode(rawRow['data'] as String) as Map<String, dynamic>;
        final oldPosition = data['position'] as int?;

        if (oldPosition == i) {
          continue; // No change needed
        }

        data['position'] = i;
        data['updatedAt'] = now;

        db
          ..execute(Queries.updateCardData, [jsonEncode(data), cardId])
          ..execute(Queries.insertCrudEntry, [
            jsonEncode({
              'op': 'PATCH',
              'type': 'Card',
              'id': cardId,
              'data': {'position': i, 'updatedAt': now},
            }),
            txId,
          ]);
      }
    });

    final deckName = stripHtml(deckRow['name'] as String? ?? 'Deck');
    print(
      green(
        'Reordered ${finalOrder.length} '
        'cards in "$deckName"',
      ),
    );
  }

  String? _resolveCardInDeck(String partial, Set<String> validIds) {
    // Exact match
    if (validIds.contains(partial)) {
      return partial;
    }

    // Prefix match within deck cards
    final matches = validIds.where((id) => id.startsWith(partial)).toList();
    if (matches.length == 1) {
      return matches.first;
    }
    if (matches.length > 1) {
      print(
        red(
          "Ambiguous card ID '$partial' — "
          'matches ${matches.length} cards. '
          'Provide more characters.',
        ),
      );
      return null;
    }
    return null;
  }
}
