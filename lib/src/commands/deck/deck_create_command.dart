import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../formatting/colors.dart';
import '../../operations/deck_operations.dart';
import '../../operations/operation_error.dart';
import '../../operations/operation_models.dart';

class DeckCreateCommand extends Command<void> {
  DeckCreateCommand(this.db) {
    argParser
      ..addOption('description', abbr: 'd', help: 'Deck description.')
      ..addOption('front-language', help: 'Front language code (e.g. en, de).')
      ..addOption('back-language', help: 'Back language code (e.g. en, de).');
  }

  final SpaceDatabase db;

  @override
  String get name => 'create';

  @override
  String get description => 'Create a new deck.';

  @override
  String get invocation => 'space deck create <name>';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException('Please provide a deck name.');
    }

    final deckName = args.join(' ');
    try {
      final deck = DeckOperations(db, db).createDeck(
        CreateDeckInput(
          name: deckName,
          description: argResults!.option('description') ?? '',
          frontLanguage: argResults!.option('front-language'),
          backLanguage: argResults!.option('back-language'),
        ),
      );
      print(green('Deck created: $deckName'));
      print('ID: ${deck.id.substring(0, 8)} (${deck.id})');
    } on SpaceOperationException catch (error) {
      if (error.code == SpaceOperationErrorCode.notFound) {
        throw SpaceDbException(
          'No user found. Has the Space app been synced at least once?',
        );
      }
      print(red(error.message));
    }
  }
}
