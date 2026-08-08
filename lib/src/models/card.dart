import '../utils/utc_datetime.dart';

class SpaceCard {
  const SpaceCard({
    required this.id,
    required this.front,
    required this.back,
    required this.position,
    required this.deckId,
    required this.createdAt,
    this.groupId,
    this.mirrorCardId,
  });

  factory SpaceCard.fromRow(Map<String, dynamic> row) {
    return SpaceCard(
      id: row['id'] as String,
      front: (row['front'] as String?) ?? '',
      back: (row['back'] as String?) ?? '',
      position: (row['position'] as int?) ?? 0,
      deckId: (row['deckId'] as String?) ?? '',
      groupId: row['groupId'] as String?,
      mirrorCardId: row['mirrorCardId'] as String?,
      createdAt:
          row['createdAt'] != null
              ? parseUtcDateTime(row['createdAt'] as String)
              : DateTime.now(),
    );
  }

  final String id;
  final String front;
  final String back;
  final int position;
  final String deckId;
  final String? groupId;
  final String? mirrorCardId;
  final DateTime createdAt;
}
