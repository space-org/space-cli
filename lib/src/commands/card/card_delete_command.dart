import 'dart:convert';

import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../utils/id_resolver.dart';

class CardDeleteCommand extends Command<void> {
  CardDeleteCommand(this.db) {
    argParser.addFlag(
      'dry-run',
      negatable: false,
      help: 'Show what would happen without writing.',
    );
  }

  final SpaceDatabase db;

  @override
  String get name => 'delete';

  @override
  String get description =>
      'Soft-delete one or more cards (sets deletedAt). '
      'LearningState and Repetition history are preserved.';

  @override
  String get invocation =>
      'space card delete <card-id> [<card-id>...] [--dry-run]';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException('Please provide at least one card ID.');
    }

    final dryRun = argResults!.flag('dry-run');

    final resolved = <_ResolvedCard>[];
    for (final partial in args) {
      final cardId = resolveCardId(db, partial);
      final raw = db.queryOne(Queries.cardRawData, [cardId]);
      if (raw == null) {
        print(red("Card '$partial' not found."));
        return;
      }
      final data = jsonDecode(raw['data'] as String) as Map<String, dynamic>;
      resolved.add(
        _ResolvedCard(
          id: cardId,
          frontPreview: stripHtml(data['front'] as String? ?? ''),
        ),
      );
    }

    if (dryRun) {
      print('[dry-run] Would delete ${resolved.length} card(s):');
      for (final c in resolved) {
        print('  - ${_short(c.id)}: ${_truncate(c.frontPreview, 60)}');
      }
      return;
    }

    final now = DateTime.now().toUtc().toIso8601String();

    db.transaction(() {
      final txRow = db.queryOne(Queries.getNextTxId);
      final txId = txRow?['next_tx - 1'] as int?;

      for (final c in resolved) {
        // Re-read inside the transaction to avoid TOCTOU
        // with a concurrent Flutter client (WAL mode).
        final raw = db.queryOne(Queries.cardRawData, [c.id]);
        if (raw == null) {
          continue;
        }
        final existing =
            jsonDecode(raw['data'] as String) as Map<String, dynamic>;
        final updated = {...existing, 'deletedAt': now, 'updatedAt': now};

        db
          ..execute(Queries.updateCardData, [jsonEncode(updated), c.id])
          ..execute(Queries.insertCrudEntry, [
            jsonEncode({
              'op': 'PATCH',
              'type': 'Card',
              'id': c.id,
              'data': {'deletedAt': now, 'updatedAt': now},
            }),
            txId,
          ]);
      }
    });

    if (resolved.length == 1) {
      final c = resolved.first;
      print(
        green(
          'Deleted 1 card: ${_short(c.id)} '
          '(${_truncate(c.frontPreview, 60)})',
        ),
      );
    } else {
      print(green('Deleted ${resolved.length} cards:'));
      for (final c in resolved) {
        print('  - ${_short(c.id)}: ${_truncate(c.frontPreview, 60)}');
      }
    }
  }

  String _short(String id) => id.length >= 8 ? id.substring(0, 8) : id;

  String _truncate(String s, int max) =>
      s.length <= max ? s : '${s.substring(0, max - 1)}…';
}

class _ResolvedCard {
  _ResolvedCard({required this.id, required this.frontPreview});

  final String id;
  final String frontPreview;
}
