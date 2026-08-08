import 'package:args/command_runner.dart';

import '../../db/database.dart';
import 'card_add_media_command.dart';
import 'card_create_command.dart';
import 'card_delete_command.dart';
import 'card_edit_command.dart';
import 'card_reorder_command.dart';
import 'card_search_command.dart';
import 'card_show_command.dart';

class CardCommand extends Command<void> {
  CardCommand(SpaceDatabase readDb, SpaceDatabase writeDb, {String? mediaDir}) {
    addSubcommand(CardShowCommand(readDb));
    addSubcommand(CardCreateCommand(writeDb));
    addSubcommand(CardEditCommand(writeDb));
    addSubcommand(CardDeleteCommand(writeDb));
    addSubcommand(CardSearchCommand(readDb));
    addSubcommand(CardReorderCommand(writeDb));
    addSubcommand(CardAddMediaCommand(writeDb, mediaDirOverride: mediaDir));
  }

  @override
  String get name => 'card';

  @override
  String get description => 'Manage cards.';
}
