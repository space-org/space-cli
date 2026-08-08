import '../db/database.dart';
import '../formatting/colors.dart';

/// Resolves a partial deck ID (prefix match) to the full ID.
String resolveDeckId(SpaceDatabase db, String partial) {
  if (partial.length >= 36) {
    return partial;
  }

  final matches = db.query(
    'SELECT id FROM "Deck" '
    'WHERE id LIKE ? AND deletedAt IS NULL',
    ['$partial%'],
  );

  if (matches.length == 1) {
    return matches.first['id'] as String;
  }
  return partial;
}

/// Resolves a partial card ID (prefix match) to the full ID.
///
/// Prints a warning if the ID is ambiguous.
String resolveCardId(SpaceDatabase db, String partial) {
  if (partial.length >= 36) {
    return partial;
  }

  final matches = db.query(
    'SELECT id FROM "Card" '
    'WHERE id LIKE ? AND deletedAt IS NULL',
    ['$partial%'],
  );

  if (matches.length == 1) {
    return matches.first['id'] as String;
  }
  if (matches.length > 1) {
    print(
      red(
        "Ambiguous card ID '$partial' — "
        'matches ${matches.length} cards. '
        'Provide more characters.',
      ),
    );
  }
  return partial;
}

/// Resolves a partial group ID (prefix match) within a deck.
String resolveGroupId(SpaceDatabase db, String partial, String deckId) {
  if (partial.length >= 36) {
    return partial;
  }

  final matches = db.query(
    'SELECT id FROM "CardGroup" '
    'WHERE id LIKE ? AND deckId = ?',
    ['$partial%', deckId],
  );

  if (matches.length == 1) {
    return matches.first['id'] as String;
  }
  return partial;
}

/// Resolves a partial group ID (prefix match) across all decks.
///
/// Use when the caller does not yet know the deck context (e.g. when
/// the group itself is the starting point for deriving the deck).
/// Prints a warning if the ID is ambiguous.
String resolveAnyGroupId(SpaceDatabase db, String partial) {
  if (partial.length >= 36) {
    return partial;
  }

  final matches = db.query('SELECT id FROM "CardGroup" WHERE id LIKE ?', [
    '$partial%',
  ]);

  if (matches.length == 1) {
    return matches.first['id'] as String;
  }
  if (matches.length > 1) {
    print(
      red(
        "Ambiguous group ID '$partial' — "
        'matches ${matches.length} groups. '
        'Provide more characters.',
      ),
    );
  }
  return partial;
}
