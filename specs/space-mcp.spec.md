# Space Local MCP Server Specification

- Status: Implemented
- Date: 2026-08-08
- Target repository: `space-cli`
- Target transport: local stdio

## Summary

Add a local Model Context Protocol server to the existing `space` executable. A
user can configure an MCP-capable desktop or coding client to launch
`space mcp`, then let that client inspect decks, search cards, create decks,
create cards in batches, and update card content in the user's locally synced
Space database.

The MCP server is a transport adapter over the same application operations used
by the human-facing CLI. It does not call the CLI as a subprocess, parse CLI
output, access the Space backend directly, or introduce a second implementation
of Space's PowerSync write protocol.

Version 1 is deliberately local-only. It supports Claude Code, Claude Desktop,
Codex, and other clients that can launch stdio MCP servers. It does not claim
support for ChatGPT web, Claude web, remote HTTP MCP, or multi-user service
hosting.

## Context

`space-cli` already reads and writes the local PowerSync SQLite database. Write
commands update `ps_data__*` state and append the matching `ps_crud` operation in
one SQLite transaction so the Space app can sync the change normally.

An MCP adapter makes these supported operations discoverable to AI clients
without granting raw SQL access or introducing cloud credentials. The existing
native binary remains the distribution unit.

## Goals

1. Let a local MCP client discover and call a small, purpose-built Space tool
   surface.
2. Support the complete "create a new deck and populate it" workflow.
3. Preserve existing PowerSync transaction and synchronization behavior.
4. Keep all Space data access local, with no new telemetry or network calls.
5. Make read and write risk legible through tool names, descriptions, MCP tool
   annotations, validation, bounded inputs, and structured results.
6. Keep CLI and MCP behavior aligned through shared application operations.
7. Continue shipping one native `space` executable on all existing release
   platforms.

## Non-goals

- Remote or hosted MCP over Streamable HTTP or SSE.
- OAuth, API keys, Space backend authentication, or multi-user tenancy.
- Direct support for ChatGPT web or Claude web.
- Raw SQL, arbitrary file access, or arbitrary PowerSync operations.
- Deleting decks or cards.
- Creating, editing, deleting, or moving card groups.
- Adding or reading media files.
- Studying cards, grading repetitions, or changing learning state.
- MCP resources, prompts, sampling, or elicitation.
- Usage telemetry or analytics.
- Automatic edits to a client's MCP configuration.

## Supported user workflows

### Inspect existing material

The user can ask an MCP client to list their Space decks, inspect a deck and a
bounded page of its cards, or search for cards across one deck or all decks.

### Generate a new deck

The client can create a deck, receive its full ID, then create up to 100 cards
in it in a single atomic call.

### Add to an existing deck

The client can resolve an existing deck, check for related cards, and append a
validated batch of cards at contiguous positions after the current final card.

### Correct card content

The client can update the front, back, or both fields of an existing card. It
cannot change position or group membership through MCP v1.

## Invocation and lifecycle

The existing executable gains an `mcp` command:

```text
space mcp
space --db-path /path/to/space.db mcp
```

Requirements:

- The command runs an MCP server over stdin/stdout until the client closes the
  connection or the process receives a termination signal.
- Stdout is reserved exclusively for protocol messages. Help text, diagnostics,
  logs, and uncaught-error summaries must never be printed there.
- Operational diagnostics go to stderr and must not include card content.
- The database is opened lazily so MCP initialization and tool discovery can
  complete before a database is available. A database problem is returned by
  the affected tool call instead of corrupting the protocol stream.
- `--db-path` remains a process-start option. It is never accepted as a tool
  argument.
- Read and write connections are disposed when the server shuts down.

## Tool surface

All identifiers returned by tools are full UUIDs. Identifier inputs accept a
full UUID or an unambiguous prefix, matching the existing CLI. A missing or
ambiguous prefix is an explicit tool error and never selects an arbitrary row.

Every successful tool response provides:

- `structuredContent`: the canonical JSON object described below.
- A short text content block summarizing the result for clients that do not use
  structured content.

Card reads expose both the stored representation and readable plain text:

```json
{
  "front_raw": "<b>Question</b>",
  "front_text": "Question",
  "back_raw": "Answer",
  "back_text": "Answer"
}
```

Writes preserve `front` and `back` exactly as provided. The server does not
silently convert, sanitize, normalize, or translate HTML, Markdown, or plain
text.

### `list_decks`

Purpose: list decks visible to the current local user.

Input:

```json
{}
```

Output:

```json
{
  "decks": [
    {
      "id": "uuid",
      "name_raw": "Deck name",
      "name_text": "Deck name",
      "description_raw": "Description",
      "description_text": "Description",
      "card_count": 42,
      "due_count": 3,
      "is_active": true
    }
  ]
}
```

Annotations:

- `readOnlyHint: true`
- `destructiveHint: false`
- `idempotentHint: true`
- `openWorldHint: false`

### `get_deck`

Purpose: return one deck, its groups, and one bounded page of cards.

Input:

```json
{
  "deck_id": "uuid-or-prefix",
  "card_offset": 0,
  "card_limit": 25
}
```

`card_offset` defaults to `0`. `card_limit` defaults to `25` and must be between
`1` and `100`.

Output includes deck metadata, all non-deleted groups in display order, cards in
position order, `card_offset`, `card_limit`, `returned_card_count`,
`total_card_count`, and `has_more`.

Annotations are the same as `list_decks`.

### `search_cards`

Purpose: find cards whose stored front or back contains a text query.

Input:

```json
{
  "query": "search text",
  "deck_id": "optional-uuid-or-prefix",
  "limit": 20
}
```

`query` must contain non-whitespace text. `limit` defaults to `20` and must be
between `1` and `100`. If `deck_id` is absent, the search covers all visible,
non-deleted decks. Matching is consistent with SQLite `LIKE`; v1 does not claim
linguistic stemming, fuzzy matching, or relevance ranking.

Output contains a `cards` array with full IDs, deck ID and readable deck name,
position, optional group ID, and raw/plain card content.

Annotations are the same as `list_decks`.

### `create_deck`

Purpose: create a deck owned by the current local user.

Input:

```json
{
  "name": "Deck name",
  "description": "optional description",
  "front_language": "optional language code",
  "back_language": "optional language code"
}
```

`name` must contain non-whitespace text. Optional string fields preserve their
supplied value. Creation uses the same default deck fields and cover-selection
policy as `space deck create`.

Output contains the created deck's full ID and stored metadata.

Annotations:

- `readOnlyHint: false`
- `destructiveHint: false`
- `idempotentHint: false`
- `openWorldHint: false`

### `create_cards`

Purpose: append an ordered batch of cards to an existing deck.

Input:

```json
{
  "deck_id": "uuid-or-prefix",
  "cards": [
    {"front": "Question", "back": "Answer"}
  ]
}
```

Requirements:

- `cards` must contain between 1 and 100 items.
- Every item must contain string `front` and `back` fields. Empty strings are
  allowed because the existing Space data model permits them; absent or
  non-string fields are rejected.
- MCP v1 does not accept group IDs in this tool.
- The deck and complete batch are validated before the first write.
- All cards are written in one SQLite transaction or none are written.
- Positions are contiguous, preserve input order, and begin after the current
  final non-deleted card.
- Every card receives a unique ID and timestamps. Retrying the same call may
  create duplicates; the description and annotation must not imply idempotency.
- Each card state write and its PowerSync CRUD record share the transaction.

Output contains the deck ID, `created_count`, and an ordered `cards` array with
each full card ID, position, and raw/plain content.

Annotations are the same as `create_deck`.

### `update_card`

Purpose: replace the front, back, or both content fields of an existing card.

Input examples:

```json
{"card_id": "uuid-or-prefix", "front": "Corrected question"}
```

```json
{
  "card_id": "uuid-or-prefix",
  "front": "Corrected question",
  "back": "Corrected answer"
}
```

At least one of `front` and `back` must be present and must be a string. Empty
strings are allowed. Position, deck, group, media, and learning-state changes
are not accepted.

The state update and PowerSync PATCH record occur in one transaction. Output
contains the card's full ID, changed field names, and final raw/plain content.

Annotations:

- `readOnlyHint: false`
- `destructiveHint: true`
- `idempotentHint: false`
- `openWorldHint: false`

The operation is marked non-idempotent because each successful call updates the
timestamp and appends a synchronization operation, even if the supplied content
matches the current value.

## Approval and safety model

MCP annotations communicate intent but are not an authorization boundary.
Different hosts may display or enforce them differently.

The server therefore also enforces deterministic controls:

- No raw SQL or generic mutation tool.
- A fixed allowlist of six tools.
- No database-path argument inside a tool call.
- Strict JSON Schema for every input.
- Bounded result and batch sizes.
- Complete pre-validation and atomic batch writes.
- No delete operations.
- No network access or telemetry.
- Error responses contain no stack trace or card content.

Documentation must tell users that their MCP host controls approval prompts and
that enabling write tools grants that host the ability to modify local Space
data.

## Architecture

### Shared application operations

Reusable operations sit between presentation adapters and the database:

```text
Human CLI commands ─┐
                    ├─> Space application operations ─> SpaceDatabase
Local MCP tools ────┘                                  ├─> ps_data__*
                                                       └─> ps_crud
```

Requirements:

- Extract only the operations needed by the six MCP tools and their equivalent
  CLI commands; do not introduce a repository framework for unrelated commands.
- Operations return typed data or domain errors and contain no ANSI formatting,
  `print`, process exit, or MCP types.
- CLI commands remain responsible for argument parsing and terminal rendering.
- MCP handlers remain responsible for JSON Schema, MCP annotations, structured
  content, and mapping domain errors to MCP errors.
- PowerSync transaction details live in one implementation shared by both
  adapters.
- MCP handlers must not spawn `space` subprocesses or parse terminal output.

### MCP dependency boundary

- Use `dart_mcp` version `0.5.2`, pinned exactly in `pubspec.yaml` because the
  package is experimental and protocol behavior should not change implicitly.
- Raise the package's Dart SDK requirement from `^3.4.0` to `^3.7.0`, the
  minimum supported by `dart_mcp 0.5.2`.
- Keep all `dart_mcp` types inside the MCP adapter so a future SDK replacement
  does not affect application operations or existing command classes.
- Register tools only; do not advertise unused MCP capabilities.

### Database and concurrency

- Continue using the local PowerSync SQLite database and the existing platform
  path resolution.
- Continue using separate lazy read-only and read-write database wrappers.
- Write transactions retain the existing busy timeout behavior.
- A write either updates local state and appends all matching CRUD records, or
  rolls back both.
- MCP responses promise successful local persistence, not immediate remote sync.
  Normal Space/PowerSync synchronization remains responsible for remote delivery.

## Error contract

Expected failures return a tool result with `isError: true`, a concise text
message, and structured content shaped as:

```json
{
  "error": {
    "code": "not_found",
    "message": "Deck 'abc' was not found."
  }
}
```

Allowed stable error codes:

- `invalid_argument`
- `limit_exceeded`
- `not_found`
- `ambiguous_id`
- `database_not_found`
- `database_locked`
- `database_invalid`
- `write_failed`
- `internal_error`

Requirements:

- Input-shape failures use protocol/JSON Schema validation where possible;
  semantic validation uses `invalid_argument` or `limit_exceeded`.
- A failed batch reports no created IDs because it leaves no created cards.
- Database errors do not terminate the MCP process unless the protocol channel
  itself is unusable.
- Unexpected exceptions are logged to stderr without card content and returned
  as `internal_error` without a stack trace.
- Error codes are stable API; human messages may improve without constituting a
  breaking change.

## Privacy and security

- The MCP implementation adds no HTTP client, analytics SDK, remote endpoint, or
  credential handling.
- Tool data travels between the local database and the local MCP client process.
  The chosen client/model may transmit it according to that product's own
  privacy settings; documentation must make this boundary explicit.
- Logs must contain tool name, outcome, and safe error category only. They must
  not include card fronts, card backs, deck descriptions, or database rows.
- Read content is untrusted user data. It is returned as data and never
  interpreted by the server as instructions.
- The server does not follow URLs or load local paths found in card content.

## Documentation and client support

The README and CLI help must document:

1. What `space mcp` exposes and that it uses the local synced Space database.
2. The six available tools and which ones can modify data.
3. Tested stdio configuration snippets for Claude Code, Claude Desktop, and
   Codex, using the installed `space` executable.
4. How to pass `--db-path` in the server command configuration.
5. That approval behavior belongs to the MCP host.
6. That local MCP v1 does not work directly with ChatGPT web or other clients
   that require a remotely reachable HTTP server.
7. That the server itself performs no network requests or telemetry.
8. That the Space app remains responsible for syncing local writes.

Configuration remains manual in v1. The CLI must not modify Claude, Codex, or
other client configuration files.

## Compatibility and distribution

- Existing deck, card, and group CLI invocations and output remain compatible.
- `space --help` includes the new `mcp` command without opening the database.
- `space --version` remains usable without a database.
- The same native executable contains both CLI and MCP functionality.
- Existing macOS ARM64, Linux ARM64, Linux x86_64, and Windows x86_64 release
  builds must still compile.
- Native-binary users do not need Dart installed. Source builders need Dart
  3.7 or newer.
- Publishing a release, changing the package version, and adding hosted MCP are
  separate tasks from implementing this specification.

## Testing strategy

### Application-operation tests

Use a real temporary SQLite database or the narrow existing database test seam
to verify externally visible behavior:

- list and fetch results exclude soft-deleted data;
- unique and ambiguous ID prefixes behave correctly;
- raw content is preserved and plain text is derived correctly;
- deck creation writes deck, membership, and matching CRUD entries atomically;
- batch creation preserves order and produces contiguous positions;
- batch validation failure writes no cards or CRUD entries;
- a 100-card batch succeeds and a 101-card batch fails before writing;
- card update changes only allowed fields and appends the matching CRUD entry;
- transaction failures roll back both local state and CRUD records.

Tests assert results and persisted state, not private method calls.

### MCP adapter tests

- Initialize a server through an in-memory channel or spawned stdio process.
- Verify tool discovery returns exactly the six specified names, schemas, and
  annotations.
- Call at least one read, one additive write, the 100-card boundary, and the
  destructive update through MCP rather than invoking operations directly.
- Verify successful results contain structured content and a concise text
  fallback.
- Verify expected failures return `isError: true` and a stable error code while
  the server remains usable for a subsequent request.
- Verify stdout contains protocol frames only.

### Regression and build checks

- `dart format --output=none --set-exit-if-changed .`
- `dart analyze --fatal-infos`
- `dart test`
- `dart compile exe bin/space.dart -o build/space`
- Existing CI and the four-platform release matrix remain green.

## Acceptance criteria

The feature is complete when all of the following are true:

1. An MCP client can launch `space mcp`, initialize successfully, and discover
   exactly the six specified tools.
2. Tool schemas, descriptions, and annotations match this specification.
3. All read tools return bounded structured data with raw and plain-text content
   where applicable.
4. A client can create a deck and atomically create an ordered batch of up to
   100 cards in it.
5. A client can update only a card's front and/or back.
6. Every successful write produces correct local PowerSync state and CRUD data
   in one transaction.
7. Invalid, ambiguous, locked, or missing-database cases return stable tool
   errors without terminating the server or contaminating stdout.
8. Existing CLI behavior and tests remain green after operations are shared.
9. The executable compiles and the documentation contains tested setup examples
   for Claude Code, Claude Desktop, and Codex.
10. Code inspection and dependency changes confirm the MCP feature introduces
    no server-side network or telemetry path.

## Future extensions

The following require a separate specification and are intentionally deferred:

- hosted Streamable HTTP MCP;
- Space authentication and OAuth authorization;
- ChatGPT web and Claude web integrations;
- per-tool or per-deck authorization policies;
- idempotency keys for retry-safe create operations;
- group and media mutations;
- deletion or bulk replacement;
- opt-in, privacy-preserving adoption measurement.
