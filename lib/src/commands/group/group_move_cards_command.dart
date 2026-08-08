import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../utils/id_resolver.dart';

class GroupMoveCardsCommand extends Command<void> {
  GroupMoveCardsCommand(this.db) {
    argParser
      ..addOption(
        'to',
        help: 'Target group ID (may be a prefix).',
        mandatory: true,
      )
      ..addFlag(
        'yes',
        abbr: 'y',
        help: 'Skip confirmation prompt for bulk moves.',
        negatable: false,
      );
  }

  final SpaceDatabase db;

  @override
  String get name => 'move-cards';

  @override
  String get description =>
      'Move all cards from one group to another within the same deck.';

  @override
  String get invocation =>
      'space group move-cards <from-group-id> --to <to-group-id>';

  static const _confirmThreshold = 10;

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException('Please provide a source group ID.');
    }
    final fromPartial = args.first;
    final toPartial = argResults!.option('to')!;

    final fromId = resolveAnyGroupId(db, fromPartial);
    final fromRaw = db.queryOne(Queries.cardGroupRawData, [fromId]);
    if (fromRaw == null) {
      print(red("Source group '$fromPartial' not found."));
      return;
    }
    final fromData =
        jsonDecode(fromRaw['data'] as String) as Map<String, dynamic>;
    final deckId = fromData['deckId'] as String;

    final toId = resolveGroupId(db, toPartial, deckId);
    final toRaw = db.queryOne(Queries.cardGroupRawData, [toId]);
    if (toRaw == null) {
      print(
        red(
          "Target group '$toPartial' not found in deck "
          '${deckId.substring(0, 8)}.',
        ),
      );
      return;
    }

    if (fromId == toId) {
      print(yellow('Source and target group are the same — nothing to do.'));
      return;
    }

    final cards = db.query(Queries.cardsInGroupRaw, [fromId]);
    if (cards.isEmpty) {
      print('Source group is empty — nothing to move.');
      return;
    }

    final skipPrompt = argResults!.flag('yes');
    if (!skipPrompt && cards.length >= _confirmThreshold) {
      stdout.write(
        'Move ${cards.length} cards from ${fromId.substring(0, 8)} '
        'to ${toId.substring(0, 8)}? [y/N] ',
      );
      final answer = stdin.readLineSync()?.trim().toLowerCase();
      if (answer != 'y' && answer != 'yes') {
        print('Cancelled.');
        return;
      }
    }

    final now = DateTime.now().toUtc().toIso8601String();
    db.transaction(() {
      for (final row in cards) {
        final cardId = row['id'] as String;
        final existing =
            jsonDecode(row['data'] as String) as Map<String, dynamic>;
        final changed = <String, dynamic>{'groupId': toId, 'updatedAt': now};
        final merged = {...existing, ...changed};

        final txRow = db.queryOne(Queries.getNextTxId);
        final txId = txRow?['next_tx - 1'] as int?;

        db
          ..execute(Queries.updateCardData, [jsonEncode(merged), cardId])
          ..execute(Queries.insertCrudEntry, [
            jsonEncode({
              'op': 'PATCH',
              'type': 'Card',
              'id': cardId,
              'data': changed,
            }),
            txId,
          ]);
      }
    });

    print(
      green(
        'Moved ${cards.length} '
        '${cards.length == 1 ? 'card' : 'cards'} '
        'from ${fromId.substring(0, 8)} to ${toId.substring(0, 8)}.',
      ),
    );
  }
}
