/// Maturity stage of a card based on FSRS state and stability.
enum CardMaturity {
  newCard,
  learning,
  young,
  mature;

  String get label => switch (this) {
    newCard => 'New',
    learning => 'Learning',
    young => 'Young',
    mature => 'Mature',
  };
}

/// Computes card maturity from raw FSRS fields.
CardMaturity computeMaturity({
  int? streakKnown,
  double? fsrsStability,
  int? fsrsState,
}) {
  // New card detection
  if (fsrsState != null) {
    if (fsrsState == 0 && (streakKnown == null || streakKnown == 0)) {
      return CardMaturity.newCard;
    }
  } else if (streakKnown == null || streakKnown == 0) {
    return CardMaturity.newCard;
  }

  // Learning / Relearning
  if (fsrsState == 1 || fsrsState == 3) {
    return CardMaturity.learning;
  }

  // Review: stability < 30 days = young, else mature
  final days = fsrsStability ?? 0;
  if (days < 30) {
    return CardMaturity.young;
  }
  return CardMaturity.mature;
}
