import '../db/database.dart';
import 'operation_error.dart';

String resolveDeckIdStrict(SpaceDatabase db, String partial) =>
    _resolveUniqueId(db, entity: 'Deck', partial: partial);

String resolveCardIdStrict(SpaceDatabase db, String partial) =>
    _resolveUniqueId(db, entity: 'Card', partial: partial);

String resolveGroupIdStrict(
  SpaceDatabase db,
  String partial, {
  required String deckId,
}) =>
    _resolveUniqueId(db, entity: 'CardGroup', partial: partial, deckId: deckId);

String _resolveUniqueId(
  SpaceDatabase db, {
  required String entity,
  required String partial,
  String? deckId,
}) {
  final trimmed = partial.trim();
  if (trimmed.isEmpty) {
    throw const SpaceOperationException(
      SpaceOperationErrorCode.invalidArgument,
      'ID must not be empty.',
    );
  }

  final rows =
      deckId == null
          ? db.query(
            'SELECT id FROM "$entity" '
            'WHERE id LIKE ? AND deletedAt IS NULL',
            ['$trimmed%'],
          )
          : db.query(
            'SELECT id FROM "$entity" '
            'WHERE id LIKE ? AND deckId = ? AND deletedAt IS NULL',
            ['$trimmed%', deckId],
          );

  final label = entity == 'CardGroup' ? 'Group' : entity;
  if (rows.isEmpty) {
    throw SpaceOperationException(
      SpaceOperationErrorCode.notFound,
      "$label '$trimmed' was not found.",
    );
  }
  if (rows.length > 1) {
    throw SpaceOperationException(
      SpaceOperationErrorCode.ambiguousId,
      "$label ID '$trimmed' matches ${rows.length} records. "
      'Provide more characters.',
    );
  }
  return rows.single['id'] as String;
}
