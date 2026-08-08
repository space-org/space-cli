import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../operations/card_operations.dart';
import '../../operations/operation_error.dart';
import '../../operations/operation_models.dart';

class CardCreateCommand extends Command<void> {
  CardCreateCommand(this.db) {
    argParser
      ..addOption('front', abbr: 'f', help: 'Card front text.', mandatory: true)
      ..addOption('back', abbr: 'b', help: 'Card back text.', mandatory: true)
      ..addOption('group', abbr: 'g', help: 'Group ID to add the card to.');
  }

  final SpaceDatabase db;

  @override
  String get name => 'create';

  @override
  String get description => 'Create a new card in a deck.';

  @override
  String get invocation =>
      'space card create <deck-id> --front "..." --back "..."';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException(
        'Please provide a deck ID. '
        'Run "space deck list" to list decks.',
      );
    }

    try {
      final result = CardOperations(db, db).createCards(args.first, [
        NewCardInput(
          front: argResults!.option('front')!,
          back: argResults!.option('back')!,
          groupId: argResults!.option('group'),
        ),
      ]);
      final deckRow = db.queryOne(Queries.deckById, [result.deckId]);
      final deckName = stripHtml(deckRow?['name'] as String? ?? 'Deck');
      final cardId = result.cards.single.id;
      print(green('Card created in "$deckName"'));
      print('ID: ${cardId.substring(0, 8)} ($cardId)');
    } on SpaceOperationException catch (error) {
      print(red(error.message));
    }
  }
}
