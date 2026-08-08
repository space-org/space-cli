import '../utils/utc_datetime.dart';

class Deck {
  const Deck({
    required this.id,
    required this.name,
    required this.cardCount,
    required this.createdAt,
    this.description,
    this.frontLanguage,
    this.backLanguage,
  });

  factory Deck.fromRow(Map<String, dynamic> row) {
    return Deck(
      id: row['id'] as String,
      name: (row['name'] as String?) ?? '',
      description: row['description'] as String?,
      frontLanguage: row['frontLanguage'] as String?,
      backLanguage: row['backLanguage'] as String?,
      cardCount: (row['cardCount'] as int?) ?? 0,
      createdAt:
          row['createdAt'] != null
              ? parseUtcDateTime(row['createdAt'] as String)
              : DateTime.now(),
    );
  }

  final String id;
  final String name;
  final String? description;
  final String? frontLanguage;
  final String? backLanguage;
  final int cardCount;
  final DateTime createdAt;
}
