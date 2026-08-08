import 'dart:convert';

import 'package:args/command_runner.dart';
import 'package:uuid/uuid.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../utils/id_resolver.dart';

class GroupCreateCommand extends Command<void> {
  GroupCreateCommand(this.db) {
    argParser
      ..addOption('name', abbr: 'n', help: 'Group name.', mandatory: true)
      ..addOption('color', help: 'Group color.')
      ..addOption('icon', help: 'Group icon.')
      ..addOption('front-language', help: 'Front language code (e.g. en, de).')
      ..addOption('back-language', help: 'Back language code (e.g. en, de).');
  }

  final SpaceDatabase db;

  @override
  String get name => 'create';

  @override
  String get description => 'Create a new group in a deck.';

  @override
  String get invocation => 'space group create <deck-id> --name "..."';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException(
        'Please provide a deck ID. '
        'Run "space deck list" to list decks.',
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

    final groupName = argResults!.option('name')!;
    final color = argResults!.option('color');
    final icon = argResults!.option('icon');
    final frontLang = argResults!.option('front-language');
    final backLang = argResults!.option('back-language');

    final groupId = const Uuid().v4();
    final now = DateTime.now().toUtc().toIso8601String();

    // Get next position in deck
    final posRow = db.queryOne(Queries.nextCardGroupPosition, [deckId]);
    final position = (posRow?['nextPosition'] as int?) ?? 0;

    final groupData = {
      'name': groupName,
      'color': color,
      'icon': icon,
      'frontLanguage': frontLang,
      'backLanguage': backLang,
      'deckId': deckId,
      'position': position,
      'createdAt': now,
      'updatedAt': now,
      'deletedAt': null,
    };

    db.transaction(() {
      final txRow = db.queryOne(Queries.getNextTxId);
      final txId = txRow?['next_tx - 1'] as int?;

      db
        ..execute(Queries.insertCardGroupData, [groupId, jsonEncode(groupData)])
        ..execute(Queries.insertCrudEntry, [
          jsonEncode({
            'op': 'PUT',
            'type': 'CardGroup',
            'id': groupId,
            'data': groupData,
          }),
          txId,
        ]);
    });

    final deckName = stripHtml(deckRow['name'] as String? ?? 'Deck');
    print(green('Group created in "$deckName"'));
    print('ID: ${groupId.substring(0, 8)} ($groupId)');
  }
}
