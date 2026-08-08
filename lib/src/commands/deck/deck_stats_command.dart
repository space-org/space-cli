import 'package:args/command_runner.dart';
import 'package:intl/intl.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../formatting/table_printer.dart';
import '../../utils/card_maturity.dart';
import '../../utils/fsrs.dart';
import '../../utils/id_resolver.dart';
import '../../utils/utc_datetime.dart';

class DeckStatsCommand extends Command<void> {
  DeckStatsCommand(this.db);

  final SpaceDatabase db;

  @override
  String get name => 'stats';

  @override
  String get description => 'Show learning statistics for a deck.';

  @override
  String get invocation => 'space deck stats <deck-id>';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException(
        'Please provide a deck ID. '
        'Run "space deck list" to list.',
      );
    }

    final deckId = resolveDeckId(db, args.first);
    final deckRow = db.queryOne(Queries.deckById, [deckId]);
    if (deckRow == null) {
      print(
        red(
          "Deck '${args.first}' not found. "
          "Run 'space deck list' to list available decks.",
        ),
      );
      return;
    }

    print('');
    print(bold(stripHtml(deckRow['name'] as String? ?? 'Deck')));
    print('');

    // Get cards with learning state
    final cards = db.query(Queries.cardsForDeck, [deckId]);

    if (cards.isEmpty) {
      print('No cards in this deck.');
      return;
    }

    // Maturity distribution
    var newCount = 0;
    var learningCount = 0;
    var youngCount = 0;
    var matureCount = 0;
    var totalRetrievability = 0.0;
    var totalStrength = 0.0;
    var cardsWithStability = 0;
    final now = DateTime.now().toUtc();
    var dueCount = 0;

    for (final row in cards) {
      final streakKnown = (row['streakKnown'] as int?) ?? 0;
      final fsrsStability =
          row['fsrsStability'] != null
              ? (row['fsrsStability'] as num).toDouble()
              : null;
      final fsrsState = row['fsrsState'] as int?;

      final maturity = computeMaturity(
        streakKnown: streakKnown,
        fsrsStability: fsrsStability,
        fsrsState: fsrsState,
      );

      switch (maturity) {
        case CardMaturity.newCard:
          newCount++;
        case CardMaturity.learning:
          learningCount++;
        case CardMaturity.young:
          youngCount++;
        case CardMaturity.mature:
          matureCount++;
      }

      // Retrievability
      if (fsrsStability != null &&
          fsrsStability > 0 &&
          row['fsrsLastReview'] != null) {
        final lastReview = parseUtcDateTime(row['fsrsLastReview'] as String);
        final elapsed = now.difference(lastReview).inHours / 24.0;
        final r = calculateRetrievability(fsrsStability, elapsed);
        totalRetrievability += r;
        totalStrength += calculateStrength(fsrsStability, r);
        cardsWithStability++;
      }

      // Due count
      if (row['nextDueDate'] == null) {
        dueCount++;
      } else {
        final dueDate = parseUtcDateTime(row['nextDueDate'] as String);
        if (dueDate.isBefore(now) || dueDate.isAtSameMomentAs(now)) {
          dueCount++;
        }
      }
    }

    // Print maturity distribution
    print(bold('Maturity Distribution'));
    _printBar('New', newCount, cards.length, cyan);
    _printBar('Learning', learningCount, cards.length, yellow);
    _printBar('Young', youngCount, cards.length, green);
    _printBar('Mature', matureCount, cards.length, blue);
    print('');

    // Print stats
    printKeyValue('Total Cards', '${cards.length}');
    printKeyValue('Due Now', dueCount > 0 ? yellow('$dueCount') : green('0'));

    if (cardsWithStability > 0) {
      final avgR = totalRetrievability / cardsWithStability;
      final avgS = totalStrength / cardsWithStability;
      printKeyValue(
        'Avg Retrievability',
        '${(avgR * 100).toStringAsFixed(1)}%',
      );
      printKeyValue('Avg Strength', '${(avgS * 100).toStringAsFixed(1)}%');
    }

    // Review history (30 days)
    print('');
    print(bold('Review History (30 days)'));

    final thirtyDaysAgo =
        now.subtract(const Duration(days: 30)).toIso8601String();
    final reps = db.query(Queries.repetitionsForDeck30Days, [
      deckId,
      thirtyDaysAgo,
    ]);

    if (reps.isEmpty) {
      print(dim('  No reviews in the last 30 days.'));
    } else {
      var knownCount = 0;
      var unknownCount = 0;

      // Group by day
      final byDay = <String, int>{};
      for (final rep in reps) {
        final confidence = rep['confidence'] as String?;
        if (confidence == 'known') {
          knownCount++;
        } else {
          unknownCount++;
        }
        if (rep['createdAt'] != null) {
          final date = parseUtcDateTime(rep['createdAt'] as String);
          final key = DateFormat('MM-dd').format(date);
          byDay[key] = (byDay[key] ?? 0) + 1;
        }
      }

      printKeyValue('  Total Reviews', '${reps.length}');
      printKeyValue('  Known', green('$knownCount'));
      printKeyValue('  Unknown', red('$unknownCount'));

      if (reps.isNotEmpty) {
        final accuracy = knownCount / reps.length * 100;
        printKeyValue('  Accuracy', '${accuracy.toStringAsFixed(1)}%');
      }
    }

    print('');
  }

  void _printBar(
    String label,
    int count,
    int total,
    String Function(String) colorFn,
  ) {
    final pct = total > 0 ? count / total : 0.0;
    const barWidth = 30;
    final filled = (pct * barWidth).round();
    final bar = '\u2588' * filled + '\u2591' * (barWidth - filled);
    final pctStr = '${(pct * 100).toStringAsFixed(0)}%'.padLeft(4);
    print(
      '  ${label.padRight(10)} ${colorFn(bar)}'
      ' $pctStr  ($count)',
    );
  }
}
