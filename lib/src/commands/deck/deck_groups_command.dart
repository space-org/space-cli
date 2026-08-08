import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../formatting/table_printer.dart';
import '../../models/card_group.dart';
import '../../utils/id_resolver.dart';

class DeckGroupsCommand extends Command<void> {
  DeckGroupsCommand(this.db);

  final SpaceDatabase db;

  @override
  String get name => 'groups';

  @override
  String get description => 'List groups in a deck.';

  @override
  String get invocation => 'space deck groups <deck-id>';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException(
        'Please provide a deck ID. '
        'Run "space deck list" to list.',
      );
    }

    final deckId = resolveDeckId(db, args.first);
    final deckRow = db.queryOne(Queries.deckById, [deckId]);
    if (deckRow == null) {
      print(
        red(
          "Deck '${args.first}' not found. "
          "Run 'space deck list' to list available decks.",
        ),
      );
      return;
    }

    final rows = db.query(Queries.groupsForDeck, [deckId]);

    if (rows.isEmpty) {
      print('No groups in this deck.');
      return;
    }

    final tableRows = <List<String>>[];

    for (final row in rows) {
      final group = CardGroup.fromRow(row);
      final cardCount = row['cardCount'] as int? ?? 0;

      tableRows.add([
        group.id.substring(0, 8),
        stripHtml(group.name),
        '$cardCount',
      ]);
    }

    print('');
    print(bold(stripHtml(deckRow['name'] as String? ?? 'Deck')));
    print('');
    printTable(
      headers: ['ID', 'Name', 'Cards'],
      rows: tableRows,
      rightAlign: [false, false, true],
    );
    print('');
    print(dim('${rows.length} group(s)'));
  }
}
