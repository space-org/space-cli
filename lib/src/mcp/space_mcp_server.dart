import 'dart:io';

import 'package:dart_mcp/server.dart';

import '../db/database.dart';
import '../formatting/html_stripper.dart';
import '../models/card.dart';
import '../models/card_group.dart';
import '../models/deck.dart';
import '../operations/card_operations.dart';
import '../operations/deck_operations.dart';
import '../operations/operation_error.dart';
import '../operations/operation_models.dart';
import 'tool_schemas.dart';

base class SpaceMcpServer extends MCPServer with ToolsSupport {
  SpaceMcpServer(
    super.channel, {
    required this.deckOperations,
    required this.cardOperations,
  }) : super.fromStreamChannel(
         implementation: Implementation(name: 'space', version: '0.1.0'),
         instructions:
             'Use these tools to inspect and edit the locally '
             'synced Space flashcard database.',
       ) {
    _register(listDecksTool, _listDecks);
    _register(getDeckTool, _getDeck);
    _register(searchCardsTool, _searchCards);
    _register(createDeckTool, _createDeck);
    _register(createCardsTool, _createCards);
    _register(updateCardTool, _updateCard);
  }

  final DeckOperations deckOperations;
  final CardOperations cardOperations;

  void _register(Tool tool, CallToolResult Function(CallToolRequest) handler) {
    registerTool(tool, (request) {
      final errors = tool.inputSchema.validate(
        request.arguments ?? const <String, Object?>{},
      );
      if (errors.isNotEmpty) {
        final exceedsLimit = errors.any(
          (error) =>
              error.error == ValidationErrorType.maxItemsExceeded ||
              error.error == ValidationErrorType.maximumExceeded,
        );
        return _error(
          exceedsLimit ? 'limit_exceeded' : 'invalid_argument',
          exceedsLimit
              ? 'A tool input exceeded its allowed limit.'
              : 'Tool arguments did not match the required schema.',
        );
      }
      return handler(request);
    }, validateArguments: false);
  }

  CallToolResult _listDecks(CallToolRequest request) =>
      _guard('list_decks', () {
        final decks = deckOperations.listDecks();
        return _success({
          'decks': [for (final item in decks) _deckListItem(item)],
        }, 'Found ${decks.length} Space deck(s).');
      });

  CallToolResult _getDeck(CallToolRequest request) => _guard('get_deck', () {
    final arguments = request.arguments!;
    final page = deckOperations.getDeck(
      arguments['deck_id']! as String,
      cardOffset: arguments['card_offset'] as int? ?? 0,
      cardLimit: arguments['card_limit'] as int? ?? 25,
    );
    return _success(
      {
        'deck': _deck(page.deck),
        'groups': [for (final group in page.groups) _group(group)],
        'cards': [for (final card in page.cards) _card(card)],
        'card_offset': page.cardOffset,
        'card_limit': page.cardLimit,
        'returned_card_count': page.cards.length,
        'total_card_count': page.totalCardCount,
        'has_more': page.hasMore,
      },
      'Loaded ${page.cards.length} of ${page.totalCardCount} card(s) from '
      '${stripHtml(page.deck.name)}.',
    );
  });

  CallToolResult _searchCards(CallToolRequest request) =>
      _guard('search_cards', () {
        final arguments = request.arguments!;
        final items = cardOperations.searchCards(
          arguments['query']! as String,
          deckId: arguments['deck_id'] as String?,
          limit: arguments['limit'] as int? ?? 20,
        );
        return _success({
          'cards': [
            for (final item in items)
              {..._card(item.card), 'deck_name': stripHtml(item.deckName)},
          ],
        }, 'Found ${items.length} matching Space card(s).');
      });

  CallToolResult _createDeck(CallToolRequest request) =>
      _guard('create_deck', () {
        final arguments = request.arguments!;
        final deck = deckOperations.createDeck(
          CreateDeckInput(
            name: arguments['name']! as String,
            description: arguments['description'] as String? ?? '',
            frontLanguage: arguments['front_language'] as String?,
            backLanguage: arguments['back_language'] as String?,
          ),
        );
        return _success({
          'deck': _deck(deck),
        }, 'Created Space deck ${stripHtml(deck.name)} (${deck.id}).');
      });

  CallToolResult _createCards(CallToolRequest request) =>
      _guard('create_cards', () {
        final arguments = request.arguments!;
        final cardMaps = (arguments['cards']! as List).cast<Map>();
        final result = cardOperations
            .createCards(arguments['deck_id']! as String, [
              for (final card in cardMaps)
                NewCardInput(
                  front: card['front'] as String,
                  back: card['back'] as String,
                ),
            ]);
        return _success(
          {
            'deck_id': result.deckId,
            'created_count': result.cards.length,
            'cards': [for (final card in result.cards) _card(card)],
          },
          'Created ${result.cards.length} Space card(s) in deck '
          '${result.deckId}.',
        );
      });

  CallToolResult _updateCard(CallToolRequest request) =>
      _guard('update_card', () {
        final arguments = request.arguments!;
        final result = cardOperations.updateCard(
          arguments['card_id']! as String,
          front: arguments['front'] as String?,
          back: arguments['back'] as String?,
        );
        return _success(
          {'card': _card(result.card), 'changed_fields': result.changedFields},
          'Updated ${result.changedFields.join(' and ')} on Space card '
          '${result.card.id}.',
        );
      });

  CallToolResult _guard(String toolName, CallToolResult Function() body) {
    try {
      return body();
    } on SpaceOperationException catch (error) {
      return _error(error.code.value, error.message);
    } on SpaceDbException catch (error) {
      final code = switch (error.code) {
        SpaceDbErrorCode.notFound => 'database_not_found',
        SpaceDbErrorCode.locked => 'database_locked',
        SpaceDbErrorCode.invalid => 'database_invalid',
      };
      return _error(code, error.message);
    } on Object {
      stderr.writeln('Space MCP tool $toolName failed: internal_error');
      return _error(
        'internal_error',
        'The Space MCP tool failed unexpectedly.',
      );
    }
  }
}

CallToolResult _success(Map<String, Object?> data, String summary) =>
    CallToolResult(
      content: [TextContent(text: summary)],
      structuredContent: data,
    );

CallToolResult _error(String code, String message) => CallToolResult(
  isError: true,
  content: [TextContent(text: message)],
  structuredContent: {
    'error': {'code': code, 'message': message},
  },
);

Map<String, Object?> _deckListItem(DeckListItem item) => {
  'id': item.deck.id,
  'name_raw': item.deck.name,
  'name_text': stripHtml(item.deck.name),
  'description_raw': item.deck.description ?? '',
  'description_text': stripHtml(item.deck.description ?? ''),
  'card_count': item.actualCardCount,
  'due_count': item.dueCount,
  'is_active': item.isActive,
};

Map<String, Object?> _deck(Deck deck) => {
  'id': deck.id,
  'name_raw': deck.name,
  'name_text': stripHtml(deck.name),
  'description_raw': deck.description ?? '',
  'description_text': stripHtml(deck.description ?? ''),
  if (deck.frontLanguage != null) 'front_language': deck.frontLanguage,
  if (deck.backLanguage != null) 'back_language': deck.backLanguage,
  'card_count': deck.cardCount,
  'created_at': deck.createdAt.toUtc().toIso8601String(),
};

Map<String, Object?> _group(CardGroup group) => {
  'id': group.id,
  'deck_id': group.deckId,
  'name_raw': group.name,
  'name_text': stripHtml(group.name),
  if (group.color != null) 'color': group.color,
  if (group.icon != null) 'icon': group.icon,
  if (group.position != null) 'position': group.position,
};

Map<String, Object?> _card(SpaceCard card) => {
  'id': card.id,
  'deck_id': card.deckId,
  if (card.groupId != null) 'group_id': card.groupId,
  'position': card.position,
  'front_raw': card.front,
  'front_text': stripHtml(card.front),
  'back_raw': card.back,
  'back_text': stripHtml(card.back),
};
