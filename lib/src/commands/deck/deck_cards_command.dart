import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../formatting/table_printer.dart';
import '../../models/card.dart';
import '../../utils/id_resolver.dart';
import '../../utils/utc_datetime.dart';

class DeckCardsCommand extends Command<void> {
  DeckCardsCommand(this.db);

  final SpaceDatabase db;

  @override
  String get name => 'cards';

  @override
  String get description => 'List cards in a deck.';

  @override
  String get invocation => 'space deck cards <deck-id>';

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

    final rows = db.query(Queries.cardsForDeck, [deckId]);

    if (rows.isEmpty) {
      print('No cards in this deck.');
      return;
    }

    final now = DateTime.now().toUtc();
    final tableRows = <List<String>>[];

    for (final row in rows) {
      final card = SpaceCard.fromRow(row);
      final front = stripHtml(card.front);

      String dueStr;
      if (row['nextDueDate'] == null) {
        dueStr = cyan('New');
      } else {
        final dueDate = parseUtcDateTime(row['nextDueDate'] as String);
        if (dueDate.isBefore(now) || dueDate.isAtSameMomentAs(now)) {
          dueStr = yellow('Due now');
        } else {
          final diff = dueDate.difference(now);
          if (diff.inDays > 0) {
            dueStr = green('in ${diff.inDays}d');
          } else if (diff.inHours > 0) {
            dueStr = green('in ${diff.inHours}h');
          } else {
            dueStr = green('in ${diff.inMinutes}m');
          }
        }
      }

      tableRows.add([card.id.substring(0, 8), front, dueStr]);
    }

    print('');
    print(bold(stripHtml(deckRow['name'] as String? ?? 'Deck')));
    print('');
    printTable(headers: ['ID', 'Front', 'Due'], rows: tableRows);
    print('');
    print(dim('${rows.length} card(s)'));
  }
}
