import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:dart_mcp/stdio.dart';

import '../db/database.dart';
import '../mcp/space_mcp_server.dart';
import '../operations/card_operations.dart';
import '../operations/deck_operations.dart';

class McpCommand extends Command<void> {
  McpCommand(this.readDb, this.writeDb);

  final SpaceDatabase readDb;
  final SpaceDatabase writeDb;

  @override
  String get name => 'mcp';

  @override
  String get description => 'Run the local Space MCP server over stdio.';

  @override
  Future<void> run() async {
    final server = SpaceMcpServer(
      stdioChannel(input: stdin, output: stdout),
      deckOperations: DeckOperations(readDb, writeDb),
      cardOperations: CardOperations(readDb, writeDb),
    );
    await server.done;
  }
}
