import 'dart:convert';

import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';

class GroupDeleteCommand extends Command<void> {
  GroupDeleteCommand(this.db) {
    argParser
      ..addFlag(
        'force',
        abbr: 'f',
        negatable: false,
        help:
            'Delete groups even if they contain cards. '
            'Cards are unassigned (groupId set to null).',
      )
      ..addFlag(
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
      'Delete one or more groups. '
      'Cards keep existing (groupId is unassigned).';

  @override
  String get invocation =>
      'space group delete <group-id> [<group-id>...] '
      '[--force] [--dry-run]';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException('Please provide at least one group ID.');
    }

    final force = argResults!.flag('force');
    final dryRun = argResults!.flag('dry-run');

    final resolved = <_ResolvedGroup>[];
    for (final partial in args) {
      final groupId = _resolveGroupId(partial);
      final row = db.queryOne(Queries.groupById, [groupId]);
      if (row == null) {
        print(red("Group '$partial' not found."));
        return;
      }
      final cardIds =
          db
              .query(Queries.cardIdsForGroup, [groupId])
              .map((r) => r['id'] as String)
              .toList();
      resolved.add(
        _ResolvedGroup(
          id: groupId,
          name: stripHtml(row['name'] as String? ?? ''),
          cardIds: cardIds,
        ),
      );
    }

    final nonEmpty = resolved.where((g) => g.cardIds.isNotEmpty).toList();
    if (nonEmpty.isNotEmpty && !force) {
      for (final g in nonEmpty) {
        print(
          red(
            "Cannot delete: '${g.name}' has "
            '${g.cardIds.length} cards.',
          ),
        );
      }
      print('Use --force to delete and unassign them.');
      return;
    }

    if (dryRun) {
      final totalCards = resolved.fold<int>(
        0,
        (sum, g) => sum + g.cardIds.length,
      );
      print(
        '[dry-run] Would delete ${resolved.length} '
        'group(s) ($totalCards card(s) to unassign):',
      );
      for (final g in resolved) {
        print('  - ${g.name} (${g.cardIds.length} cards)');
      }
      return;
    }

    final now = DateTime.now().toUtc().toIso8601String();

    db.transaction(() {
      final txRow = db.queryOne(Queries.getNextTxId);
      final txId = txRow?['next_tx - 1'] as int?;

      for (final g in resolved) {
        // Unassign cards locally + queue PATCH per card.
        if (g.cardIds.isNotEmpty) {
          db.execute(Queries.unassignCardsFromGroup, [now, g.id]);
          for (final cardId in g.cardIds) {
            db.execute(Queries.insertCrudEntry, [
              jsonEncode({
                'op': 'PATCH',
                'type': 'Card',
                'id': cardId,
                'data': {'groupId': null, 'updatedAt': now},
              }),
              txId,
            ]);
          }
        }

        // Hard-delete CardGroup + queue DELETE.
        db
          ..execute(Queries.deleteCardGroupData, [g.id])
          ..execute(Queries.insertCrudEntry, [
            jsonEncode({
              'op': 'DELETE',
              'type': 'CardGroup',
              'id': g.id,
              'data': null,
            }),
            txId,
          ]);

        // Best-effort cleanup of local-only Drift table.
        try {
          db.execute(Queries.deleteDeactivatedGroupByGroupId, [g.id]);
        } on Object {
          // Table may not exist on older DBs — ignore.
        }
      }
    });

    if (resolved.length == 1) {
      final g = resolved.first;
      final suffix =
          g.cardIds.isEmpty
              ? '${g.cardIds.length} cards'
              : '${g.cardIds.length} cards unassigned';
      print(green('Deleted 1 group: ${g.name} ($suffix)'));
    } else {
      print(green('Deleted ${resolved.length} groups:'));
      for (final g in resolved) {
        final suffix =
            g.cardIds.isEmpty
                ? '${g.cardIds.length} cards'
                : '${g.cardIds.length} cards unassigned';
        print('  - ${g.name} ($suffix)');
      }
    }
  }

  String _resolveGroupId(String partial) {
    if (partial.length >= 36) {
      return partial;
    }

    final matches = db.query('SELECT id FROM "CardGroup" WHERE id LIKE ?', [
      '$partial%',
    ]);

    if (matches.length == 1) {
      return matches.first['id'] as String;
    }
    return partial;
  }
}

class _ResolvedGroup {
  _ResolvedGroup({required this.id, required this.name, required this.cardIds});

  final String id;
  final String name;
  final List<String> cardIds;
}
