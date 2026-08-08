import 'package:args/command_runner.dart';
import 'package:intl/intl.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../formatting/table_printer.dart';
import '../../utils/id_resolver.dart';

class DeckShowCommand extends Command<void> {
  DeckShowCommand(this.db);

  final SpaceDatabase db;

  @override
  String get name => 'show';

  @override
  String get description => 'Show details for a deck.';

  @override
  String get invocation => 'space deck show <deck-id>';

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

    final dateFormat = DateFormat('yyyy-MM-dd HH:mm');

    print('');
    printKeyValue('ID', deckRow['id'] as String);
    printKeyValue('Name', stripHtml(deckRow['name'] as String? ?? ''));

    final description = deckRow['description'] as String?;
    if (description != null && description.isNotEmpty) {
      printKeyValue('Description', stripHtml(description));
    }

    final frontLang = deckRow['frontLanguage'] as String?;
    final backLang = deckRow['backLanguage'] as String?;
    if (frontLang != null || backLang != null) {
      printKeyValue('Languages', '${frontLang ?? '—'} → ${backLang ?? '—'}');
    }

    final createdAt = deckRow['createdAt'] as String?;
    if (createdAt != null) {
      printKeyValue(
        'Created',
        dateFormat.format(DateTime.parse(createdAt).toLocal()),
      );
    }

    // Card count
    final cards = db.query(Queries.cardsForDeck, [deckId]);
    printKeyValue('Cards', '${cards.length}');

    // Group count
    final groups = db.query(Queries.groupsForDeck, [deckId]);
    if (groups.isNotEmpty) {
      printKeyValue('Groups', '${groups.length}');
    }

    print('');
  }
}
