# Space Local MCP Server Implementation Plan

- Status: Completed
- Date: 2026-08-08
- Specification: `specs/space-mcp.spec.md`
- Repository: `space-cli`

## Outcome

Ship a tested `space mcp` stdio server in the existing native executable with
exactly six tools:

- `list_decks`
- `get_deck`
- `search_cards`
- `create_deck`
- `create_cards`
- `update_card`

The implementation preserves current CLI behavior, keeps PowerSync writes in a
single shared implementation, and adds no network or telemetry path.

## Baseline

The repository has no `scripts/check_all.sh`. Its documented equivalent was run
before planning on 2026-08-08:

- `dart pub get`: passed
- `dart analyze`: passed with no issues
- `dart test`: passed, 33 tests
- Worktree at baseline: clean apart from the approved specification work
- Branch: `main`, one existing local commit ahead of `origin/main`

## Design choices guiding the work

1. **Preparatory refactoring before protocol code.** Extract the existing deck
   and card behavior into testable operations first, while keeping CLI output
   stable. This makes the MCP adapter small and prevents duplicate PowerSync
   logic.
2. **Domain modules, not a generic repository framework.** Use one deck
   operations module and one card operations module. The codebase is too small
   to justify dependency injection infrastructure, generic repositories, or a
   command bus.
3. **Behavior tests at managed boundaries.** Test persisted SQLite state and MCP
   results rather than private calls. Use a real temporary SQLite fixture for
   transaction and query behavior.
4. **MCP SDK as an adapter detail.** Pin `dart_mcp` and contain its types under
   `lib/src/mcp/`. In particular, guard every registered handler so the SDK's
   default exception fallback cannot expose a stack trace.
5. **Integrity before convenience.** Validate complete batches before writing,
   keep state and CRUD records in one transaction, and fail explicitly on
   ambiguous IDs.

## Planned file structure

New production files:

```text
lib/src/operations/card_operations.dart
lib/src/operations/deck_operations.dart
lib/src/operations/operation_error.dart
lib/src/operations/operation_models.dart
lib/src/mcp/space_mcp_server.dart
lib/src/mcp/tool_schemas.dart
lib/src/commands/mcp_command.dart
```

New test support and test files:

```text
test/support/space_database_fixture.dart
test/operations/card_operations_test.dart
test/operations/deck_operations_test.dart
test/mcp/space_mcp_server_test.dart
test/mcp/space_mcp_stdio_test.dart
```

Existing files expected to change:

```text
bin/space.dart
lib/src/db/database.dart
lib/src/db/queries.dart
lib/src/utils/id_resolver.dart
lib/src/commands/deck/deck_create_command.dart
lib/src/commands/deck/deck_list_command.dart
lib/src/commands/deck/deck_show_command.dart
lib/src/commands/card/card_create_command.dart
lib/src/commands/card/card_edit_command.dart
lib/src/commands/card/card_search_command.dart
pubspec.yaml
README.md
```

This list may shrink during implementation. New abstraction files should only
be added when they keep MCP types, terminal formatting, or database mutation
knowledge from leaking across boundaries.

## Implementation sequence

### 1. Build the reusable SQLite test fixture

Create `test/support/space_database_fixture.dart` with the minimum realistic
PowerSync raw tables, views, `ps_tx`, and `ps_crud` required by all six tools.
Move the reusable in-memory `SpaceDatabase` adapter out of the media-command
test instead of creating multiple divergent fakes.

Add fixture helpers for users, decks, memberships, groups, cards, deleted rows,
and CRUD inspection. Keep test data explicit and local to each test.

Verification:

- Existing 33 tests remain green.
- A fixture smoke test proves transactions commit and roll back against real
  SQLite behavior.

### 2. Introduce typed operation results, errors, and ID resolution

Add plain Dart input/result types for the approved tool data and a
`SpaceOperationException` carrying one stable error code plus a safe message.
No operation type imports `args`, terminal formatting, or `dart_mcp`.

Add pure unique-prefix resolution that distinguishes:

- one match;
- no match;
- multiple matches.

Update the existing CLI resolver helpers to delegate to the shared resolution
logic while retaining their current user-facing behavior where compatibility
requires it.

Classify database-open failures in `database.dart` without parsing display text
inside MCP handlers. Preserve existing `SpaceDbException.toString()` output for
CLI callers.

Verification:

- Operation-level tests cover full IDs, unique prefixes, missing IDs, and
  ambiguous prefixes.
- Existing CLI tests and output behavior remain unchanged.

### 3. Extract and complete deck operations

Create `DeckOperations` with methods for:

- listing decks for the inferred current user;
- fetching deck metadata, all groups, and a bounded card page;
- creating a deck with the existing defaults, membership, cover policy,
  position allocation, and PowerSync CRUD records.

Add or adjust SQL in `queries.dart` for bounded card reads and exact counts.
Keep current-user resolution and active/deleted filtering consistent with the
existing commands.

Refactor `deck list`, `deck show`, and `deck create` to consume these operations
and render the same terminal output as before.

Verification:

- Tests cover soft-delete filtering, active state, empty data, pagination,
  groups, raw content, and plain-text derivation.
- Deck creation state and membership CRUD entries share one transaction.
- A forced second-write failure rolls back the full deck creation.
- Focused CLI regression tests protect existing output and exit behavior.

### 4. Extract and complete card operations

Create `CardOperations` with methods for:

- searching cards across all visible decks or one resolved deck with a bounded
  result limit;
- creating one or more cards atomically, preserving order and allocating
  contiguous positions;
- updating allowed card fields and appending the matching PowerSync PATCH.

The shared operation may continue to support the existing CLI's optional group,
position, and single-card behavior, but the MCP adapter exposes only the
approved subset. All MCP batch validation occurs before the first write.

Refactor `card search`, `card create`, and `card edit` to call the shared
operations while preserving their arguments and terminal output.

Verification:

- Search tests cover deck scoping, limits, raw/plain content, and deleted data.
- Batch tests cover 1, 100, 0, and 101 cards.
- Tests prove order, contiguous positions, unique IDs, and one transaction ID
  across the batch's CRUD entries.
- A validation or injected write failure leaves both card state and CRUD data
  unchanged.
- Update tests prove only requested fields change and front/back content is
  preserved exactly.

### 5. Add the MCP dependency and walking skeleton

Update package constraints:

- Dart SDK: `^3.7.0`
- `dart_mcp: 0.5.2` exactly

Run `dart pub get` to refresh the locally ignored lockfile and verify dependency
resolution. Preserve the repository's existing policy of not tracking
`pubspec.lock`.

Add `McpCommand` to the existing command runner and create a minimal
`SpaceMcpServer` over `stdioChannel(input: stdin, output: stdout)`. The command
must remain alive until the protocol channel closes, then dispose through the
existing `main` lifecycle.

Before adding tool behavior, add a protocol test that initializes the server,
lists its capabilities, closes the connection, and confirms:

- the server advertises tools only;
- `space --help` and `space --version` still work without a database;
- stdout contains newline-delimited protocol messages only;
- startup and shutdown do not open the database eagerly.

### 6. Register the six tools and map results

Define each tool once in `tool_schemas.dart`, including:

- stable name and human-readable title;
- precise description, including write and retry behavior;
- strict input schema with no unexpected properties;
- output schema matching the specification;
- all four approved annotations.

Implement handlers in `space_mcp_server.dart` that:

1. read already schema-validated arguments;
2. apply semantic limits and approved defaults;
3. call deck or card operations;
4. map typed results to `structuredContent`;
5. add a concise text fallback;
6. map expected failures to `isError: true` with a stable code;
7. catch unexpected exceptions before they reach the SDK's default handler.

Do not log inputs, card content, deck descriptions, rows, or stack traces. Safe
stderr diagnostics contain only tool name, success/failure, and error category.

Verification:

- Tool discovery returns exactly six tools with the expected schemas and
  annotations.
- MCP calls cover every success path and every stable error-code category that
  can be induced locally.
- After an expected and unexpected tool error, a subsequent tool call succeeds.
- No test observes a stack trace or private content in stdout, stderr, or an
  error response.

### 7. Add end-to-end stdio and persistence coverage

Spawn `dart run bin/space.dart --db-path <fixture> mcp` from a test and connect
with the `dart_mcp` client over the process streams. Exercise a representative
sequence through the actual protocol boundary:

1. initialize and list tools;
2. list existing decks;
3. create a deck;
4. create a batch in that deck;
5. fetch and search those cards;
6. update one card;
7. inspect the SQLite state and CRUD rows;
8. close cleanly.

Add focused boundary cases for a missing database, an ambiguous prefix, and a
101-card batch. Avoid duplicating all operation tests at the slower process
level.

### 8. Document installation, trust boundary, and clients

Update `README.md` and command help with:

- the local-only MCP model;
- the six tools and which modify data;
- tested Claude Code, Claude Desktop, and Codex stdio configurations;
- `--db-path` configuration;
- host-controlled approvals and retry/duplicate behavior;
- the distinction between local database access and what the chosen AI client
  may transmit;
- normal Space app/PowerSync synchronization behavior;
- the Dart 3.7 source-build requirement;
- the explicit absence of ChatGPT web support in v1.

Validate every documented command against installed client help or official
client documentation. Do not add an automatic config writer.

### 9. Run the complete acceptance gate

Run, in order:

```text
dart format .
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart test
dart compile exe bin/space.dart -o build/space
build/space --help
build/space --version
git diff --check
```

Then perform a manual local MCP smoke test against a temporary database using
at least one installed client when available. The smoke test must not use the
user's live Space database for writes.

Review the final diff for:

- only specification-owned and feature-owned files;
- no network or telemetry dependency;
- no raw SQL tool or unapproved mutation;
- no protocol output written through ordinary `print` calls;
- no generated build artifact selected for commit.

### 10. Commit the completed feature

After all gates pass, use explicit paths only and follow the repository's shared
worktree rules. Include the approved specification, plan, implementation,
tests, dependency declaration, and documentation in one coherent feature
commit. Do not stage or commit the ignored lockfile, unrelated work, or build
artifacts, and do not push or release unless the user separately requests it.

Suggested commit message:

```text
Add local MCP server for Space
```

## Risks and mitigations

### Experimental SDK changes

Risk: `dart_mcp` is experimental and may change APIs or protocol behavior.

Mitigation: pin `0.5.2`, isolate SDK types under `lib/src/mcp/`, test the actual
stdio protocol, and upgrade deliberately in a separate change.

### Stack-trace or content leakage

Risk: the SDK's default uncaught-handler response includes exception text and a
stack trace.

Mitigation: wrap every tool handler at the adapter boundary, return controlled
errors, keep safe logs content-free, and test both expected and unexpected
exceptions.

### PowerSync data corruption or partial writes

Risk: batch creation or refactoring existing writes could separate local state
from CRUD entries.

Mitigation: use one transaction per aggregate operation and assert both state
and CRUD persistence plus rollback with real SQLite tests.

### CLI regressions during extraction

Risk: sharing operations could accidentally alter arguments, output, or ID
prefix behavior.

Mitigation: characterize the existing commands first, refactor in small steps,
and keep terminal formatting outside operations.

### Duplicate cards after retries

Risk: `create_cards` is intentionally non-idempotent in v1.

Mitigation: label it non-idempotent in schema annotations and descriptions,
return all created IDs, document retry behavior, and defer idempotency keys to a
separate design.

### Slow or noisy integration tests

Risk: process-level stdio tests can be slower and more fragile than operation
tests.

Mitigation: keep most coverage at the SQLite operation layer and use one narrow
end-to-end sequence for transport wiring.

## Completion gate

Implementation is complete only when every acceptance criterion in
`specs/space-mcp.spec.md` is satisfied, the full local gate is green, the
compiled binary completes a protocol smoke test, and the final diff contains no
unrelated files.
