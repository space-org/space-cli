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

class CardShowCommand extends Command<void> {
  CardShowCommand(this.db);

  final SpaceDatabase db;

  @override
  String get name => 'show';

  @override
  String get description => 'Show full details for a single card.';

  @override
  String get invocation => 'space card show <card-id>';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.isEmpty) {
      usageException('Please provide a card ID.');
    }

    final cardId = resolveCardId(db, args.first);
    final row = db.queryOne(Queries.singleCard, [cardId]);

    if (row == null) {
      print(red("Card '${args.first}' not found."));
      return;
    }

    final dateFormat = DateFormat('yyyy-MM-dd HH:mm');

    print('');
    printKeyValue('ID', row['id'] as String);
    printKeyValue('Deck ID', row['deckId'] as String? ?? 'N/A');
    printKeyValue('Position', '${row['position'] ?? 0}');
    print('');
    printKeyValue('Front', stripHtml(row['front'] as String? ?? ''));
    printKeyValue('Back', stripHtml(row['back'] as String? ?? ''));

    if (row['groupId'] != null) {
      printKeyValue('Group', row['groupId'] as String);
    }
    if (row['mirrorCardId'] != null) {
      printKeyValue('Mirror Card', row['mirrorCardId'] as String);
    }

    print('');
    print(bold('Learning State'));

    if (row['lsId'] == null) {
      print(dim('  No learning state (new card)'));
    } else {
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

      printKeyValue('  Maturity', maturity.label);
      printKeyValue('  Streak Known', '$streakKnown');

      if (row['nextDueDate'] != null) {
        final dueDate = parseUtcDateTime(row['nextDueDate'] as String);
        final now = DateTime.now().toUtc();
        final isDue = dueDate.isBefore(now) || dueDate.isAtSameMomentAs(now);
        final dueStr = dateFormat.format(dueDate.toLocal());
        printKeyValue('  Due', isDue ? yellow(dueStr) : green(dueStr));
      }

      if (fsrsStability != null) {
        printKeyValue(
          '  Stability',
          '${fsrsStability.toStringAsFixed(1)} days',
        );

        // Calculate current retrievability
        if (row['fsrsLastReview'] != null) {
          final lastReview = parseUtcDateTime(row['fsrsLastReview'] as String);
          final elapsed =
              DateTime.now().toUtc().difference(lastReview).inHours / 24.0;
          final r = calculateRetrievability(fsrsStability, elapsed);
          final strength = calculateStrength(fsrsStability, r);
          printKeyValue('  Retrievability', '${(r * 100).toStringAsFixed(1)}%');
          printKeyValue(
            '  Strength',
            '${(strength * 100).toStringAsFixed(1)}%',
          );
        }
      }

      if (row['fsrsDifficulty'] != null) {
        printKeyValue(
          '  Difficulty',
          (row['fsrsDifficulty'] as num).toStringAsFixed(2),
        );
      }
      if (row['fsrsReps'] != null) {
        printKeyValue('  Reps', '${row['fsrsReps']}');
      }
      if (row['fsrsLapses'] != null) {
        printKeyValue('  Lapses', '${row['fsrsLapses']}');
      }
    }
    print('');
  }
}
