import 'package:args/command_runner.dart';
import 'package:intl/intl.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../formatting/table_printer.dart';
import '../../models/deck.dart';

class DeckListCommand extends Command<void> {
  DeckListCommand(this.db);

  final SpaceDatabase db;

  @override
  String get name => 'list';

  @override
  String get description => 'List all decks with card counts and due status.';

  @override
  void run() {
    final userRows = db.query(Queries.currentUserId);
    if (userRows.isEmpty) {
      print('No user found in database.');
      return;
    }
    final userId = userRows.first['userId'] as String;

    final now = DateTime.now().toUtc().toIso8601String();
    final rows = db.query(Queries.allDecks, [now, userId]);

    if (rows.isEmpty) {
      print('No decks found.');
      return;
    }

    final activeRows = <Map<String, dynamic>>[];
    var deactivatedCount = 0;

    for (final row in rows) {
      final isActive = row['isActive'] as int? ?? 1;
      if (isActive == 1) {
        activeRows.add(row);
      } else {
        deactivatedCount++;
      }
    }

    if (activeRows.isEmpty) {
      print('No active decks found.');
      if (deactivatedCount > 0) {
        print(dim('$deactivatedCount deaktivierte Decks'));
      }
      return;
    }

    final dateFormat = DateFormat('yyyy-MM-dd');
    final tableRows = <List<String>>[];

    for (final row in activeRows) {
      final deck = Deck.fromRow(row);
      final actualCount = row['actualCardCount'] as int? ?? 0;
      final dueCount = row['dueCount'] as int? ?? 0;

      final dueStr = dueCount > 0 ? yellow('$dueCount due') : green('0 due');
      final nameStr = stripHtml(deck.name);

      tableRows.add([
        deck.id.substring(0, 8),
        nameStr,
        '$actualCount',
        dueStr,
        dateFormat.format(deck.createdAt),
      ]);
    }

    print('');
    printTable(
      headers: ['ID', 'Name', 'Cards', 'Due', 'Created'],
      rows: tableRows,
      rightAlign: [false, false, true, false, false],
    );
    print('');
    final summary = StringBuffer('${activeRows.length} deck(s) total');
    if (deactivatedCount > 0) {
      summary.write(', $deactivatedCount deaktivierte Decks');
    }
    print(dim(summary.toString()));
  }
}
