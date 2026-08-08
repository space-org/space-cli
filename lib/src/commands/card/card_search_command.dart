import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../formatting/table_printer.dart';
import '../../operations/card_operations.dart';
import '../../operations/operation_error.dart';
import '../../operations/operation_models.dart';

class CardSearchCommand extends Command<void> {
  CardSearchCommand(this.db);

  final SpaceDatabase db;

  @override
  String get name => 'search';

  @override
  String get description => 'Search across all cards (front + back).';

  @override
  String get invocation => 'space card search <query>';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException('Please provide a search query.');
    }

    final query = args.join(' ');
    late final List<CardSearchItem> items;
    try {
      items = CardOperations(db, db).searchCards(query, limit: 50);
    } on SpaceOperationException catch (error) {
      print(red(error.message));
      return;
    }
    if (items.isEmpty) {
      print("No cards matching '$query'.");
      return;
    }

    print('');
    printTable(
      headers: ['ID', 'Deck', 'Front'],
      rows: [
        for (final item in items)
          [
            item.card.id.substring(0, 8),
            stripHtml(item.deckName),
            stripHtml(item.card.front),
          ],
      ],
    );
    print('');
    print(dim('${items.length} result(s) for "$query"'));
  }
}
