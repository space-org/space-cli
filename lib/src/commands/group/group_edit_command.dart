import 'dart:convert';

import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';

class GroupEditCommand extends Command<void> {
  GroupEditCommand(this.db) {
    argParser
      ..addOption('name', abbr: 'n', help: 'New group name.')
      ..addOption('color', help: 'New group color.')
      ..addOption('icon', help: 'New group icon.')
      ..addOption('front-language', help: 'New front language code.')
      ..addOption('back-language', help: 'New back language code.');
  }

  final SpaceDatabase db;

  @override
  String get name => 'edit';

  @override
  String get description => "Edit a group's name, color, or icon.";

  @override
  String get invocation =>
      'space group edit <group-id> '
      '[--name "..."] [--color ...] [--icon ...]';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException('Please provide a group ID.');
    }

    final nameOpt = argResults!.option('name');
    final color = argResults!.option('color');
    final icon = argResults!.option('icon');
    final frontLang = argResults!.option('front-language');
    final backLang = argResults!.option('back-language');

    if (nameOpt == null &&
        color == null &&
        icon == null &&
        frontLang == null &&
        backLang == null) {
      usageException(
        'Provide at least one of '
        '--name, --color, --icon, '
        '--front-language, or --back-language.',
      );
    }

    final groupId = _resolveGroupId(args.first);

    // Read existing raw data
    final rawRow = db.queryOne(Queries.cardGroupRawData, [groupId]);
    if (rawRow == null) {
      print(red("Group '${args.first}' not found."));
      return;
    }

    final existingData =
        jsonDecode(rawRow['data'] as String) as Map<String, dynamic>;
    final now = DateTime.now().toUtc().toIso8601String();

    final changedFields = <String, dynamic>{'updatedAt': now};
    if (nameOpt != null) {
      changedFields['name'] = nameOpt;
    }
    if (color != null) {
      changedFields['color'] = color;
    }
    if (icon != null) {
      changedFields['icon'] = icon;
    }
    if (frontLang != null) {
      changedFields['frontLanguage'] = frontLang;
    }
    if (backLang != null) {
      changedFields['backLanguage'] = backLang;
    }

    final updatedData = {...existingData, ...changedFields};

    db.transaction(() {
      final txRow = db.queryOne(Queries.getNextTxId);
      final txId = txRow?['next_tx - 1'] as int?;

      db
        ..execute(Queries.updateCardGroupData, [
          jsonEncode(updatedData),
          groupId,
        ])
        ..execute(Queries.insertCrudEntry, [
          jsonEncode({
            'op': 'PATCH',
            'type': 'CardGroup',
            'id': groupId,
            'data': changedFields,
          }),
          txId,
        ]);
    });

    final parts = <String>[];
    if (nameOpt != null) {
      parts.add('name → $nameOpt');
    }
    if (color != null) {
      parts.add('color');
    }
    if (icon != null) {
      parts.add('icon');
    }
    if (frontLang != null) {
      parts.add('front-language');
    }
    if (backLang != null) {
      parts.add('back-language');
    }
    print(green('Group updated: ${parts.join(', ')}'));
    print('ID: ${groupId.substring(0, 8)}');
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
