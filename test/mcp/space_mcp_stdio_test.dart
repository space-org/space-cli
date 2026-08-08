import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/client.dart';
import 'package:dart_mcp/stdio.dart';
import 'package:test/test.dart';

import '../support/space_database_fixture.dart';

void main() {
  test(
    'serves all six tools through stdio and persists writes',
    () async {
      final temp = Directory.systemTemp.createTempSync('space-mcp-test-');
      final dbPath = '${temp.path}/space.db';
      SpaceDatabaseFixture.file(dbPath)
        ..addDeck(
          id: '11111111-1111-4111-8111-111111111111',
          name: '<b>Seed</b>',
        )
        ..addCard(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          deckId: '11111111-1111-4111-8111-111111111111',
          front: '<b>Hello</b>',
          back: 'Hallo',
        )
        ..addCard(
          id: 'aaaabbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
          deckId: '11111111-1111-4111-8111-111111111111',
          front: 'Different',
          back: 'Anders',
          position: 1,
        )
        ..dispose();

      final process = await Process.start(Platform.resolvedExecutable, [
        'run',
        'bin/space.dart',
        '--db-path',
        dbPath,
        'mcp',
      ]);
      final stderrLines = <String>[];
      final stderrSubscription = process.stderr
          .transform(const SystemEncoding().decoder)
          .transform(const LineSplitter())
          .listen(stderrLines.add);
      final client = MCPClient(
        Implementation(name: 'space-cli test', version: '0.1.0'),
      );
      final connection = client.connectServer(
        stdioChannel(input: process.stdout, output: process.stdin),
      );

      try {
        final initialized = await connection.initialize(
          InitializeRequest(
            protocolVersion: ProtocolVersion.latestSupported,
            capabilities: client.capabilities,
            clientInfo: client.implementation,
          ),
        );
        expect(initialized.serverInfo.name, 'space');
        expect(initialized.capabilities.tools, isNotNull);
        expect(initialized.capabilities.resources, isNull);
        connection.notifyInitialized(InitializedNotification());

        final tools = await connection.listTools();
        expect(tools.tools.map((tool) => tool.name), [
          'list_decks',
          'get_deck',
          'search_cards',
          'create_deck',
          'create_cards',
          'update_card',
        ]);
        expect(tools.tools.first.toolAnnotations?.readOnlyHint, isTrue);
        expect(tools.tools.last.toolAnnotations?.destructiveHint, isTrue);

        final listed = await connection.callTool(
          CallToolRequest(name: 'list_decks', arguments: const {}),
        );
        final listedDecks = listed.structuredContent!['decks']! as List;
        expect(listedDecks, hasLength(1));

        final ambiguous = await connection.callTool(
          CallToolRequest(
            name: 'update_card',
            arguments: const {'card_id': 'aaaa', 'back': 'No change'},
          ),
        );
        expect(ambiguous.isError, isTrue);
        final ambiguousError = ambiguous.structuredContent!['error']! as Map;
        expect(ambiguousError['code'], 'ambiguous_id');

        final invalid = await connection.callTool(
          CallToolRequest(
            name: 'update_card',
            arguments: const {
              'card_id': 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            },
          ),
        );
        expect(invalid.isError, isTrue);
        final invalidError = invalid.structuredContent!['error']! as Map;
        expect(invalidError['code'], 'invalid_argument');

        final createdDeck = await connection.callTool(
          CallToolRequest(
            name: 'create_deck',
            arguments: const {'name': 'Generated'},
          ),
        );
        expect(createdDeck.isError, isNot(true));
        final deck = createdDeck.structuredContent!['deck']! as Map;
        final createdDeckId = deck['id']! as String;

        final createdCards = await connection.callTool(
          CallToolRequest(
            name: 'create_cards',
            arguments: {
              'deck_id': createdDeckId,
              'cards': const [
                {'front': '<b>One</b>', 'back': 'Eins'},
                {'front': 'Two', 'back': 'Zwei'},
              ],
            },
          ),
        );
        expect(createdCards.structuredContent!['created_count'], 2);
        final cards = createdCards.structuredContent!['cards']! as List;
        final firstCard = cards.first as Map;
        expect(firstCard['front_raw'], '<b>One</b>');
        expect(firstCard['front_text'], 'One');

        final fetched = await connection.callTool(
          CallToolRequest(
            name: 'get_deck',
            arguments: {'deck_id': createdDeckId, 'card_limit': 1},
          ),
        );
        expect(fetched.structuredContent!['returned_card_count'], 1);
        expect(fetched.structuredContent!['has_more'], isTrue);

        final searched = await connection.callTool(
          CallToolRequest(
            name: 'search_cards',
            arguments: {'query': 'One', 'deck_id': createdDeckId},
          ),
        );
        expect(searched.structuredContent!['cards']! as List, hasLength(1));

        final updated = await connection.callTool(
          CallToolRequest(
            name: 'update_card',
            arguments: {'card_id': firstCard['id'], 'back': '<i>Updated</i>'},
          ),
        );
        final updatedCard = updated.structuredContent!['card']! as Map;
        expect(updatedCard['back_raw'], '<i>Updated</i>');
        expect(updatedCard['back_text'], 'Updated');

        final tooLarge = await connection.callTool(
          CallToolRequest(
            name: 'create_cards',
            arguments: {
              'deck_id': createdDeckId,
              'cards': List.generate(
                101,
                (index) => {'front': '$index', 'back': '$index'},
              ),
            },
          ),
        );
        expect(tooLarge.isError, isTrue);
        final error = tooLarge.structuredContent!['error']! as Map;
        expect(error['code'], 'limit_exceeded');

        final stillUsable = await connection.callTool(
          CallToolRequest(name: 'list_decks', arguments: const {}),
        );
        expect(stillUsable.isError, isNot(true));
      } finally {
        await client.shutdown();
        await process.stdin.close();
        final exitCode = await process.exitCode.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            process.kill();
            return process.exitCode;
          },
        );
        await stderrSubscription.cancel();
        expect(exitCode, 0, reason: stderrLines.join('\n'));

        final persisted = SpaceDatabaseFixture.openExisting(dbPath);
        expect(persisted.query('SELECT * FROM ps_data__Deck'), hasLength(2));
        expect(persisted.query('SELECT * FROM ps_data__Card'), hasLength(4));
        expect(persisted.query('SELECT * FROM ps_crud'), hasLength(5));
        persisted.dispose();
        temp.deleteSync(recursive: true);
      }
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    'reports a missing database without breaking the protocol',
    () async {
      final temp = Directory.systemTemp.createTempSync('space-mcp-missing-');
      final missingPath = '${temp.path}/missing.db';
      final process = await Process.start(Platform.resolvedExecutable, [
        'run',
        'bin/space.dart',
        '--db-path',
        missingPath,
        'mcp',
      ]);
      final client = MCPClient(
        Implementation(name: 'space-cli test', version: '0.1.0'),
      );
      final connection = client.connectServer(
        stdioChannel(input: process.stdout, output: process.stdin),
      );

      try {
        await connection.initialize(
          InitializeRequest(
            protocolVersion: ProtocolVersion.latestSupported,
            capabilities: client.capabilities,
            clientInfo: client.implementation,
          ),
        );
        connection.notifyInitialized(InitializedNotification());

        final failed = await connection.callTool(
          CallToolRequest(name: 'list_decks', arguments: const {}),
        );
        expect(failed.isError, isTrue);
        final error = failed.structuredContent!['error']! as Map;
        expect(error['code'], 'database_not_found');

        final tools = await connection.listTools();
        expect(tools.tools, hasLength(6));
      } finally {
        await client.shutdown();
        await process.stdin.close();
        await process.exitCode.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            process.kill();
            return process.exitCode;
          },
        );
        temp.deleteSync(recursive: true);
      }
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    'reports a locked database and succeeds after the lock clears',
    () async {
      final temp = Directory.systemTemp.createTempSync('space-mcp-locked-');
      final dbPath = '${temp.path}/space.db';
      final locker =
          SpaceDatabaseFixture.file(dbPath)
            ..addDeck(
              id: '11111111-1111-4111-8111-111111111111',
              name: 'Locked',
            )
            ..execute('BEGIN EXCLUSIVE');
      final process = await Process.start(Platform.resolvedExecutable, [
        'run',
        'bin/space.dart',
        '--db-path',
        dbPath,
        'mcp',
      ]);
      final client = MCPClient(
        Implementation(name: 'space-cli test', version: '0.1.0'),
      );
      final connection = client.connectServer(
        stdioChannel(input: process.stdout, output: process.stdin),
      );

      try {
        await connection.initialize(
          InitializeRequest(
            protocolVersion: ProtocolVersion.latestSupported,
            capabilities: client.capabilities,
            clientInfo: client.implementation,
          ),
        );
        connection.notifyInitialized(InitializedNotification());

        final locked = await connection.callTool(
          CallToolRequest(name: 'list_decks', arguments: const {}),
        );
        expect(locked.isError, isTrue);
        final error = locked.structuredContent!['error']! as Map;
        expect(error['code'], 'database_locked');

        locker.execute('ROLLBACK');
        final recovered = await connection.callTool(
          CallToolRequest(name: 'list_decks', arguments: const {}),
        );
        expect(recovered.isError, isNot(true));
      } finally {
        locker.dispose();
        await client.shutdown();
        await process.stdin.close();
        await process.exitCode.timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            process.kill();
            return process.exitCode;
          },
        );
        temp.deleteSync(recursive: true);
      }
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
