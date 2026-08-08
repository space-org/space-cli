import 'package:dart_mcp/server.dart';

final _readAnnotations = ToolAnnotations(
  readOnlyHint: true,
  destructiveHint: false,
  idempotentHint: true,
  openWorldHint: false,
);

final _createAnnotations = ToolAnnotations(
  readOnlyHint: false,
  destructiveHint: false,
  idempotentHint: false,
  openWorldHint: false,
);

final _updateAnnotations = ToolAnnotations(
  readOnlyHint: false,
  destructiveHint: true,
  idempotentHint: false,
  openWorldHint: false,
);

final _cardSchema = Schema.object(
  additionalProperties: false,
  properties: {
    'id': Schema.string(),
    'deck_id': Schema.string(),
    'group_id': Schema.string(),
    'position': Schema.int(),
    'front_raw': Schema.string(),
    'front_text': Schema.string(),
    'back_raw': Schema.string(),
    'back_text': Schema.string(),
  },
  required: [
    'id',
    'deck_id',
    'position',
    'front_raw',
    'front_text',
    'back_raw',
    'back_text',
  ],
);

final listDecksTool = Tool(
  name: 'list_decks',
  title: 'List Space decks',
  description:
      'List decks in the locally synced Space database. '
      'This tool is read-only.',
  inputSchema: Schema.object(additionalProperties: false),
  outputSchema: Schema.object(
    additionalProperties: false,
    properties: {
      'decks': Schema.list(
        items: Schema.object(
          additionalProperties: false,
          properties: {
            'id': Schema.string(),
            'name_raw': Schema.string(),
            'name_text': Schema.string(),
            'description_raw': Schema.string(),
            'description_text': Schema.string(),
            'card_count': Schema.int(),
            'due_count': Schema.int(),
            'is_active': Schema.bool(),
          },
          required: [
            'id',
            'name_raw',
            'name_text',
            'description_raw',
            'description_text',
            'card_count',
            'due_count',
            'is_active',
          ],
        ),
      ),
    },
    required: ['decks'],
  ),
  annotations: _readAnnotations,
);

final getDeckTool = Tool(
  name: 'get_deck',
  title: 'Get a Space deck',
  description:
      'Get deck metadata, groups, and a bounded page of cards from '
      'the local Space database.',
  inputSchema: Schema.object(
    additionalProperties: false,
    properties: {
      'deck_id': Schema.string(
        description: 'Full deck UUID or unambiguous prefix.',
        minLength: 1,
      ),
      'card_offset': Schema.int(minimum: 0),
      'card_limit': Schema.int(minimum: 1, maximum: 100),
    },
    required: ['deck_id'],
  ),
  outputSchema: Schema.object(
    additionalProperties: false,
    properties: {
      'deck': Schema.object(additionalProperties: true),
      'groups': Schema.list(items: Schema.object(additionalProperties: true)),
      'cards': Schema.list(items: _cardSchema),
      'card_offset': Schema.int(),
      'card_limit': Schema.int(),
      'returned_card_count': Schema.int(),
      'total_card_count': Schema.int(),
      'has_more': Schema.bool(),
    },
    required: [
      'deck',
      'groups',
      'cards',
      'card_offset',
      'card_limit',
      'returned_card_count',
      'total_card_count',
      'has_more',
    ],
  ),
  annotations: _readAnnotations,
);

final searchCardsTool = Tool(
  name: 'search_cards',
  title: 'Search Space cards',
  description:
      'Search card fronts and backs in all local decks or one deck. '
      'This tool is read-only.',
  inputSchema: Schema.object(
    additionalProperties: false,
    properties: {
      'query': Schema.string(minLength: 1),
      'deck_id': Schema.string(
        description: 'Optional full deck UUID or unambiguous prefix.',
        minLength: 1,
      ),
      'limit': Schema.int(minimum: 1, maximum: 100),
    },
    required: ['query'],
  ),
  outputSchema: Schema.object(
    additionalProperties: false,
    properties: {
      'cards': Schema.list(items: Schema.object(additionalProperties: true)),
    },
    required: ['cards'],
  ),
  annotations: _readAnnotations,
);

final createDeckTool = Tool(
  name: 'create_deck',
  title: 'Create a Space deck',
  description:
      'Create a new deck in the local Space database. '
      'This is additive and not retry-safe.',
  inputSchema: Schema.object(
    additionalProperties: false,
    properties: {
      'name': Schema.string(minLength: 1),
      'description': Schema.string(),
      'front_language': Schema.string(),
      'back_language': Schema.string(),
    },
    required: ['name'],
  ),
  outputSchema: Schema.object(
    additionalProperties: true,
    properties: {'deck': Schema.object(additionalProperties: true)},
    required: ['deck'],
  ),
  annotations: _createAnnotations,
);

final createCardsTool = Tool(
  name: 'create_cards',
  title: 'Create Space cards',
  description:
      'Atomically append 1 to 100 cards to a local Space deck. '
      'Input order is preserved. Retrying may create duplicates.',
  inputSchema: Schema.object(
    additionalProperties: false,
    properties: {
      'deck_id': Schema.string(
        description: 'Full deck UUID or unambiguous prefix.',
        minLength: 1,
      ),
      'cards': Schema.list(
        minItems: 1,
        maxItems: 100,
        items: Schema.object(
          additionalProperties: false,
          properties: {'front': Schema.string(), 'back': Schema.string()},
          required: ['front', 'back'],
        ),
      ),
    },
    required: ['deck_id', 'cards'],
  ),
  outputSchema: Schema.object(
    additionalProperties: false,
    properties: {
      'deck_id': Schema.string(),
      'created_count': Schema.int(),
      'cards': Schema.list(items: _cardSchema),
    },
    required: ['deck_id', 'created_count', 'cards'],
  ),
  annotations: _createAnnotations,
);

final updateCardTool = Tool(
  name: 'update_card',
  title: 'Update Space card content',
  description:
      'Replace the front, back, or both fields of one local Space '
      'card. This overwrites existing content and is not retry-safe.',
  inputSchema: Schema.object(
    additionalProperties: false,
    minProperties: 2,
    properties: {
      'card_id': Schema.string(
        description: 'Full card UUID or unambiguous prefix.',
        minLength: 1,
      ),
      'front': Schema.string(),
      'back': Schema.string(),
    },
    required: ['card_id'],
  ),
  outputSchema: Schema.object(
    additionalProperties: false,
    properties: {
      'card': _cardSchema,
      'changed_fields': Schema.list(items: Schema.string()),
    },
    required: ['card', 'changed_fields'],
  ),
  annotations: _updateAnnotations,
);

final spaceTools = [
  listDecksTool,
  getDeckTool,
  searchCardsTool,
  createDeckTool,
  createCardsTool,
  updateCardTool,
];
