import 'package:args/command_runner.dart';
import 'package:intl/intl.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../formatting/table_printer.dart';

class GroupShowCommand extends Command<void> {
  GroupShowCommand(this.db);

  final SpaceDatabase db;

  @override
  String get name => 'show';

  @override
  String get description => 'Show details for a group.';

  @override
  String get invocation => 'space group show <group-id>';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException('Please provide a group ID.');
    }

    final groupId = _resolveGroupId(args.first);
    final row = db.queryOne(Queries.groupById, [groupId]);

    if (row == null) {
      print(red("Group '${args.first}' not found."));
      return;
    }

    final dateFormat = DateFormat('yyyy-MM-dd HH:mm');

    print('');
    printKeyValue('ID', row['id'] as String);
    printKeyValue('Name', stripHtml(row['name'] as String? ?? ''));
    printKeyValue('Deck ID', row['deckId'] as String? ?? 'N/A');

    final color = row['color'] as String?;
    if (color != null && color.isNotEmpty) {
      printKeyValue('Color', color);
    }

    final icon = row['icon'] as String?;
    if (icon != null && icon.isNotEmpty) {
      printKeyValue('Icon', icon);
    }

    final frontLang = row['frontLanguage'] as String?;
    final backLang = row['backLanguage'] as String?;
    if (frontLang != null || backLang != null) {
      printKeyValue('Languages', '${frontLang ?? '—'} → ${backLang ?? '—'}');
    }

    if (row['position'] != null) {
      printKeyValue('Position', '${row['position']}');
    }

    final createdAt = row['createdAt'] as String?;
    if (createdAt != null) {
      printKeyValue(
        'Created',
        dateFormat.format(DateTime.parse(createdAt).toLocal()),
      );
    }

    // Card count
    final cards = db.query(Queries.cardsForGroup, [groupId]);
    printKeyValue('Cards', '${cards.length}');

    print('');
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
