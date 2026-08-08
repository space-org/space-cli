import '../utils/utc_datetime.dart';

class CardGroup {
  const CardGroup({
    required this.id,
    required this.name,
    required this.deckId,
    required this.createdAt,
    this.color,
    this.icon,
    this.frontLanguage,
    this.backLanguage,
    this.position,
  });

  factory CardGroup.fromRow(Map<String, dynamic> row) {
    return CardGroup(
      id: row['id'] as String,
      name: (row['name'] as String?) ?? '',
      color: row['color'] as String?,
      icon: row['icon'] as String?,
      frontLanguage: row['frontLanguage'] as String?,
      backLanguage: row['backLanguage'] as String?,
      deckId: (row['deckId'] as String?) ?? '',
      position: row['position'] as int?,
      createdAt:
          row['createdAt'] != null
              ? parseUtcDateTime(row['createdAt'] as String)
              : DateTime.now(),
    );
  }

  final String id;
  final String name;
  final String? color;
  final String? icon;
  final String? frontLanguage;
  final String? backLanguage;
  final String deckId;
  final int? position;
  final DateTime createdAt;
}
