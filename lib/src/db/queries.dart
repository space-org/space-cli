/// SQL queries for reading Space data.
///
/// All queries use PowerSync views which auto-extract
/// JSON fields. All queries filter `deletedAt IS NULL`
/// for soft-delete support.
class Queries {
  /// Returns the current user's ID by finding the user
  /// with the most OWNER memberships (the local user
  /// always owns their own decks).
  static const currentUserId = '''
SELECT userId FROM "DeckMember"
WHERE roleId = 'OWNER' AND deletedAt IS NULL
GROUP BY userId
ORDER BY COUNT(*) DESC
LIMIT 1
''';

  static const allDecks = '''
SELECT d.id, d.name, d.description,
  d.frontLanguage, d.backLanguage,
  d.cardCount, d.createdAt, dm.isActive,
  (SELECT COUNT(*) FROM "Card" c
   WHERE c.deckId = d.id
     AND c.deletedAt IS NULL) AS actualCardCount,
  (SELECT COUNT(*) FROM "Card" c2
   LEFT JOIN "LearningState" ls ON ls.cardId = c2.id
     AND ls.createdAt = (
       SELECT MAX(ls2.createdAt)
       FROM "LearningState" ls2
       WHERE ls2.cardId = c2.id)
   WHERE c2.deckId = d.id AND c2.deletedAt IS NULL
     AND (ls.nextDueDate IS NULL
       OR ls.nextDueDate <= ?)) AS dueCount
FROM "Deck" d
JOIN "DeckMember" dm ON dm.deckId = d.id
  AND dm.deletedAt IS NULL
  AND dm.userId = ?
WHERE d.deletedAt IS NULL
ORDER BY d.name COLLATE NOCASE
''';

  static const cardsForDeck = '''
SELECT c.id, c.front, c.back, c.position,
  c.deckId, c.groupId,
  c.mirrorCardId, c.createdAt,
  ls.nextDueDate, ls.fsrsStability,
  ls.fsrsState, ls.streakKnown,
  ls.fsrsDifficulty, ls.fsrsReps,
  ls.fsrsLapses, ls.fsrsLastReview
FROM "Card" c
LEFT JOIN "LearningState" ls ON ls.cardId = c.id
  AND ls.createdAt = (
    SELECT MAX(ls2.createdAt)
    FROM "LearningState" ls2
    WHERE ls2.cardId = c.id)
WHERE c.deckId = ? AND c.deletedAt IS NULL
ORDER BY c.position ASC
''';

  static const cardsForDeckPage = '''
SELECT c.id, c.front, c.back, c.position,
  c.deckId, c.groupId,
  c.mirrorCardId, c.createdAt
FROM "Card" c
WHERE c.deckId = ? AND c.deletedAt IS NULL
ORDER BY c.position ASC
LIMIT ? OFFSET ?
''';

  static const cardCountForDeck = '''
SELECT COUNT(*) AS cardCount
FROM "Card"
WHERE deckId = ? AND deletedAt IS NULL
''';

  static const singleCard = '''
SELECT c.id, c.front, c.back, c.position,
  c.deckId, c.groupId,
  c.mirrorCardId, c.createdAt,
  ls.id AS lsId, ls.userId,
  ls.cardId AS lsCardId, ls.nextDueDate,
  ls.streakKnown, ls.fsrsStability,
  ls.fsrsDifficulty, ls.fsrsState,
  ls.fsrsReps, ls.fsrsLapses,
  ls.fsrsLastReview,
  ls.createdAt AS lsCreatedAt
FROM "Card" c
LEFT JOIN "LearningState" ls ON ls.cardId = c.id
  AND ls.createdAt = (
    SELECT MAX(ls2.createdAt)
    FROM "LearningState" ls2
    WHERE ls2.cardId = c.id)
WHERE c.id = ? AND c.deletedAt IS NULL
''';

  static const searchCards = '''
SELECT c.id, c.front, c.back, c.position,
  c.deckId, c.groupId,
  c.mirrorCardId, c.createdAt,
  d.name AS deckName,
  ls.nextDueDate, ls.fsrsStability,
  ls.fsrsState, ls.streakKnown
FROM "Card" c
JOIN "Deck" d ON d.id = c.deckId
  AND d.deletedAt IS NULL
LEFT JOIN "LearningState" ls ON ls.cardId = c.id
  AND ls.createdAt = (
    SELECT MAX(ls2.createdAt)
    FROM "LearningState" ls2
    WHERE ls2.cardId = c.id)
WHERE c.deletedAt IS NULL
  AND (c.front LIKE ? OR c.back LIKE ?)
ORDER BY d.name COLLATE NOCASE, c.position ASC
LIMIT ?
''';

  static const searchCardsInDeck = '''
SELECT c.id, c.front, c.back, c.position,
  c.deckId, c.groupId,
  c.mirrorCardId, c.createdAt,
  d.name AS deckName
FROM "Card" c
JOIN "Deck" d ON d.id = c.deckId
  AND d.deletedAt IS NULL
WHERE c.deletedAt IS NULL
  AND (c.front LIKE ? OR c.back LIKE ?)
  AND c.deckId = ?
ORDER BY c.position ASC
LIMIT ?
''';

  static const deckById = '''
SELECT d.id, d.name, d.description,
  d.frontLanguage, d.backLanguage,
  d.cardCount, d.createdAt
FROM "Deck" d
WHERE d.id = ? AND d.deletedAt IS NULL
''';

  static const nextDeckMemberPosition = '''
SELECT COALESCE(MAX(position), -1) + 1
  AS nextPosition
FROM "DeckMember"
WHERE userId = ? AND deletedAt IS NULL
''';

  static const nextCardPosition = '''
SELECT COALESCE(MAX(position), -1) + 1
  AS nextPosition
FROM "Card"
WHERE deckId = ? AND deletedAt IS NULL
''';

  // Write queries: bypass PowerSync views (which need
  // the SDK extension) and write directly to ps_data__*
  // tables + ps_crud for sync.

  static const insertDeckData = '''
INSERT OR REPLACE INTO "ps_data__Deck" (id, data) VALUES (?, ?)
''';

  static const insertDeckMemberData = '''
INSERT OR REPLACE INTO "ps_data__DeckMember"
  (id, data) VALUES (?, ?)
''';

  static const existingDeckMember = '''
SELECT id FROM "DeckMember"
WHERE deckId = ? AND userId = ? AND deletedAt IS NULL
LIMIT 1
''';

  static const insertCardData = '''
INSERT OR REPLACE INTO "ps_data__Card" (id, data) VALUES (?, ?)
''';

  static const nextCardGroupPosition = '''
SELECT COALESCE(MAX(position), -1) + 1
  AS nextPosition
FROM "CardGroup"
WHERE deckId = ?
''';

  static const insertCardGroupData = '''
INSERT OR REPLACE INTO "ps_data__CardGroup" (id, data) VALUES (?, ?)
''';

  /// Inserts a CRUD entry for PowerSync to sync to the
  /// server. data column format:
  /// `{"op":"PUT","type":"<Table>","id":"<uuid>","data":{}}`
  static const insertCrudEntry = '''
INSERT INTO ps_crud (data, tx_id) VALUES (?, ?)
''';

  static const cardRawData = '''
SELECT id, data FROM ps_data__Card WHERE id = ?
''';

  static const updateCardData = '''
UPDATE ps_data__Card SET data = ? WHERE id = ?
''';

  static const cardsInGroupRaw = r'''
SELECT id, data FROM ps_data__Card
WHERE json_extract(data, '$.groupId') = ?
  AND json_extract(data, '$.deletedAt') IS NULL
''';

  static const resolveCardId = '''
SELECT id FROM "Card"
WHERE id LIKE ? AND deletedAt IS NULL
''';

  static const resolveGroupId = '''
SELECT id FROM "CardGroup"
WHERE id LIKE ? AND deckId = ?
''';

  static const resolveAnyGroupId = '''
SELECT id FROM "CardGroup"
WHERE id LIKE ?
''';

  static const cardIdsForDeck = '''
SELECT id FROM "Card"
WHERE deckId = ? AND deletedAt IS NULL
ORDER BY position ASC
''';

  /// Gets the next transaction ID from ps_tx and
  /// increments it.
  static const getNextTxId = '''
UPDATE ps_tx SET next_tx = next_tx + 1
WHERE id = 1 RETURNING next_tx - 1
''';

  static const groupsForDeck = '''
SELECT cg.id, cg.name, cg.color, cg.icon,
  cg.frontLanguage, cg.backLanguage,
  cg.deckId, cg.position, cg.createdAt,
  (SELECT COUNT(*) FROM "Card" c
   WHERE c.groupId = cg.id
     AND c.deletedAt IS NULL) AS cardCount
FROM "CardGroup" cg
WHERE cg.deckId = ?
ORDER BY cg.position ASC
''';

  static const groupById = '''
SELECT cg.id, cg.name, cg.color, cg.icon,
  cg.frontLanguage, cg.backLanguage,
  cg.deckId, cg.position, cg.createdAt
FROM "CardGroup" cg
WHERE cg.id = ?
''';

  static const cardsForGroup = '''
SELECT c.id, c.front, c.back, c.position,
  c.deckId, c.groupId,
  c.mirrorCardId, c.createdAt,
  ls.nextDueDate, ls.fsrsStability,
  ls.fsrsState, ls.streakKnown,
  ls.fsrsDifficulty, ls.fsrsReps,
  ls.fsrsLapses, ls.fsrsLastReview
FROM "Card" c
LEFT JOIN "LearningState" ls ON ls.cardId = c.id
  AND ls.createdAt = (
    SELECT MAX(ls2.createdAt)
    FROM "LearningState" ls2
    WHERE ls2.cardId = c.id)
WHERE c.groupId = ? AND c.deletedAt IS NULL
ORDER BY c.position ASC
''';

  static const cardGroupRawData = '''
SELECT id, data FROM ps_data__CardGroup WHERE id = ?
''';

  static const updateCardGroupData = '''
UPDATE ps_data__CardGroup SET data = ? WHERE id = ?
''';

  static const deleteCardGroupData = '''
DELETE FROM ps_data__CardGroup WHERE id = ?
''';

  static const cardIdsForGroup = '''
SELECT id FROM "Card"
WHERE groupId = ? AND deletedAt IS NULL
''';

  /// Sets groupId to NULL on all cards currently in the
  /// given group. Operates on raw ps_data__Card so the
  /// PowerSync view auto-extracts the change.
  static const unassignCardsFromGroup = r'''
UPDATE ps_data__Card
SET data = json_set(data, '$.groupId', NULL,
                          '$.updatedAt', ?)
WHERE json_extract(data, '$.groupId') = ?
''';

  /// Drift-local table holding per-user deactivated
  /// groups. Cleaned up when a CardGroup is deleted.
  static const deleteDeactivatedGroupByGroupId = '''
DELETE FROM DeactivatedGroup WHERE groupId = ?
''';

  static const repetitionsForDeck30Days = '''
SELECT r.confidence, r.createdAt
FROM "Repetition" r
JOIN "Card" c ON c.id = r.cardId
  AND c.deletedAt IS NULL
WHERE c.deckId = ?
  AND r.createdAt >= ?
ORDER BY r.createdAt ASC
''';
}
