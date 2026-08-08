import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../formatting/colors.dart';
import '../../operations/card_operations.dart';
import '../../operations/operation_error.dart';

class CardEditCommand extends Command<void> {
  CardEditCommand(this.db) {
    argParser
      ..addOption('front', abbr: 'f', help: 'New front text.')
      ..addOption('back', abbr: 'b', help: 'New back text.')
      ..addOption('position', abbr: 'p', help: 'New position (0-based).')
      ..addOption('group', abbr: 'g', help: 'Group ID to move the card to.');
  }

  final SpaceDatabase db;

  @override
  String get name => 'edit';

  @override
  String get description => "Edit a card's front, back, position, or group.";

  @override
  String get invocation =>
      'space card edit <card-id> '
      '[--front "..."] [--back "..."] [--position N] [--group ID]';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException('Please provide a card ID.');
    }

    final front = argResults!.option('front');
    final back = argResults!.option('back');
    final posStr = argResults!.option('position');
    final group = argResults!.option('group');
    if (front == null && back == null && posStr == null && group == null) {
      usageException(
        'Provide at least one of '
        '--front, --back, --position, or --group.',
      );
    }

    int? position;
    if (posStr != null) {
      position = int.tryParse(posStr);
      if (position == null || position < 0) {
        usageException('Position must be a non-negative integer.');
      }
    }

    try {
      final result = CardOperations(db, db).updateCard(
        args.first,
        front: front,
        back: back,
        position: position,
        groupId: group,
      );
      final parts = <String>[];
      if (front != null) {
        parts.add('front');
      }
      if (back != null) {
        parts.add('back');
      }
      if (posStr != null) {
        parts.add('position → $posStr');
      }
      if (group != null) {
        parts.add('group');
      }
      print(green('Card updated: ${parts.join(', ')}'));
      print('ID: ${result.card.id.substring(0, 8)}');
    } on SpaceOperationException catch (error) {
      print(red(error.message));
    }
  }
}
