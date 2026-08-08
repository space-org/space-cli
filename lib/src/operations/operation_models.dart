import '../models/card.dart';
import '../models/card_group.dart';
import '../models/deck.dart';

class DeckListItem {
  const DeckListItem({
    required this.deck,
    required this.actualCardCount,
    required this.dueCount,
    required this.isActive,
  });

  final Deck deck;
  final int actualCardCount;
  final int dueCount;
  final bool isActive;
}

class DeckPage {
  const DeckPage({
    required this.deck,
    required this.groups,
    required this.cards,
    required this.cardOffset,
    required this.cardLimit,
    required this.totalCardCount,
  });

  final Deck deck;
  final List<CardGroup> groups;
  final List<SpaceCard> cards;
  final int cardOffset;
  final int cardLimit;
  final int totalCardCount;

  bool get hasMore => cardOffset + cards.length < totalCardCount;
}

class CardSearchItem {
  const CardSearchItem({required this.card, required this.deckName});

  final SpaceCard card;
  final String deckName;
}

class CreateDeckInput {
  const CreateDeckInput({
    required this.name,
    this.description = '',
    this.frontLanguage,
    this.backLanguage,
  });

  final String name;
  final String description;
  final String? frontLanguage;
  final String? backLanguage;
}

class NewCardInput {
  const NewCardInput({required this.front, required this.back, this.groupId});

  final String front;
  final String back;
  final String? groupId;
}

class CreatedCards {
  const CreatedCards({required this.deckId, required this.cards});

  final String deckId;
  final List<SpaceCard> cards;
}

class UpdatedCard {
  const UpdatedCard({required this.card, required this.changedFields});

  final SpaceCard card;
  final List<String> changedFields;
}
