import 'dart:convert';

import 'package:args/command_runner.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../formatting/html_stripper.dart';
import '../../models/card.dart';
import '../../utils/id_resolver.dart';

class DeckExportCommand extends Command<void> {
  DeckExportCommand(this.db) {
    argParser.addOption(
      'format',
      abbr: 'f',
      help: 'Export format.',
      allowed: ['json', 'csv'],
      defaultsTo: 'json',
    );
  }

  final SpaceDatabase db;

  @override
  String get name => 'export';

  @override
  String get description => 'Export a deck as JSON or CSV.';

  @override
  String get invocation => 'space deck export <deck-id> [--format json|csv]';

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

    final rows = db.query(Queries.cardsForDeck, [deckId]);
    final format = argResults!['format'] as String;

    if (format == 'csv') {
      _exportCsv(rows);
    } else {
      _exportJson(deckRow, rows);
    }
  }

  void _exportJson(
    Map<String, dynamic> deckRow,
    List<Map<String, dynamic>> rows,
  ) {
    final cards =
        rows.map((row) {
          final card = SpaceCard.fromRow(row);
          return {
            'id': card.id,
            'front': card.front,
            'back': card.back,
            'position': card.position,
          };
        }).toList();

    final output = {
      'deck': {
        'id': deckRow['id'],
        'name': deckRow['name'],
        'description': deckRow['description'],
        'frontLanguage': deckRow['frontLanguage'],
        'backLanguage': deckRow['backLanguage'],
      },
      'cards': cards,
    };

    print(const JsonEncoder.withIndent('  ').convert(output));
  }

  void _exportCsv(List<Map<String, dynamic>> rows) {
    print('front,back');
    for (final row in rows) {
      final front = _escapeCsv(stripHtml(row['front'] as String? ?? ''));
      final back = _escapeCsv(stripHtml(row['back'] as String? ?? ''));
      print('$front,$back');
    }
  }

  String _escapeCsv(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
