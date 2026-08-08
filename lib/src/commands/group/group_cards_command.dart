import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../formatting/table_printer.dart';
import '../../models/card.dart';
import '../../utils/utc_datetime.dart';

class GroupCardsCommand extends Command<void> {
  GroupCardsCommand(this.db);

  final SpaceDatabase db;

  @override
  String get name => 'cards';

  @override
  String get description => 'List cards in a group.';

  @override
  String get invocation => 'space group cards <group-id>';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException('Please provide a group ID.');
    }

    final groupId = _resolveGroupId(args.first);
    final groupRow = db.queryOne(Queries.groupById, [groupId]);
    if (groupRow == null) {
      print(red("Group '${args.first}' not found."));
      return;
    }

    final rows = db.query(Queries.cardsForGroup, [groupId]);

    if (rows.isEmpty) {
      print('No cards in this group.');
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
    print(bold(stripHtml(groupRow['name'] as String? ?? 'Group')));
    print('');
    printTable(headers: ['ID', 'Front', 'Due'], rows: tableRows);
    print('');
    print(dim('${rows.length} card(s)'));
  }

  String _resolveGroupId(String partial) {
    if (partial.length >= 36) {
      return partial;
    }

    final matches = db.query(
      'SELECT id FROM "CardGroup" '
      'WHERE id LIKE ?',
      ['$partial%'],
    );

    if (matches.length == 1) {
      return matches.first['id'] as String;
    }
    return partial;
  }
}
