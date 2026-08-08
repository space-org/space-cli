import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../db/database.dart';
import '../../db/queries.dart';
import '../../formatting/colors.dart';
import '../../utils/id_resolver.dart';
import '../../utils/pending_media_paths.dart';

/// Extensions the Space frontend accepts for card media. Kept in sync with
/// `space-frontend/lib/services/media/card_media_handler.dart`.
const _allowedExtensions = {
  'jpg',
  'jpeg',
  'png',
  'svg',
  'gif',
  'webp',
  'mp4',
  'mov',
  'webm',
};

/// Matches the frontend's per-file limit (10 MB).
const _maxFileBytes = 10 * 1024 * 1024;

class CardAddMediaCommand extends Command<void> {
  CardAddMediaCommand(this.db, {String? mediaDirOverride})
    : _mediaDirOverride = mediaDirOverride {
    argParser
      ..addOption(
        'side',
        abbr: 's',
        help: 'Which side to attach the media to.',
        allowed: ['front', 'back'],
        defaultsTo: 'back',
      )
      ..addOption(
        'alt',
        abbr: 'a',
        help: 'Alt text for the embedded markdown image.',
        defaultsTo: '',
      );
  }

  final SpaceDatabase db;
  final String? _mediaDirOverride;

  @override
  String get name => 'add-media';

  @override
  String get description =>
      'Attach a media file (image/video) to a card. The file is copied '
      "to the app's pending_media folder; the running app uploads it to "
      'S3 on the next sync.';

  @override
  String get invocation =>
      'space card add-media <card-id> <file> '
      '[--side front|back] [--alt "..."]';

  @override
  void run() {
    final args = argResults!.rest;
    if (args.length < 2) {
      usageException('Please provide a card ID and a file path.');
    }

    final side = argResults!.option('side')!;
    final alt = argResults!.option('alt') ?? '';

    final sourceFile = File(args[1]);
    if (!sourceFile.existsSync()) {
      print(red('File not found: ${args[1]}'));
      return;
    }

    final ext =
        p.extension(sourceFile.path).replaceFirst('.', '').toLowerCase();
    if (ext.isEmpty || !_allowedExtensions.contains(ext)) {
      print(
        red(
          'Unsupported extension ".$ext". '
          'Allowed: ${_allowedExtensions.join(", ")}',
        ),
      );
      return;
    }

    final size = sourceFile.lengthSync();
    if (size > _maxFileBytes) {
      final mb = (size / (1024 * 1024)).toStringAsFixed(1);
      print(red('File too large ($mb MB, max 10 MB).'));
      return;
    }

    final cardId = resolveCardId(db, args.first);
    final rawRow = db.queryOne(Queries.cardRawData, [cardId]);
    if (rawRow == null) {
      print(red("Card '${args.first}' not found."));
      return;
    }

    final existingData =
        jsonDecode(rawRow['data'] as String) as Map<String, dynamic>;
    if (existingData['deletedAt'] != null) {
      print(red('Card is deleted; cannot attach media.'));
      return;
    }

    final mediaDir = Directory(
      _mediaDirOverride ?? getDefaultPendingMediaDir(),
    );
    if (!mediaDir.existsSync()) {
      mediaDir.createSync(recursive: true);
    }

    final fileName = '${const Uuid().v1()}.$ext';
    final tmp = File(p.join(mediaDir.path, '$fileName.tmp'));
    final dst = File(p.join(mediaDir.path, fileName));
    tmp
      ..writeAsBytesSync(sourceFile.readAsBytesSync(), flush: true)
      ..renameSync(dst.path);

    final localhostUrl = 'http://localhost/$fileName';
    final embed = '![$alt]($localhostUrl)';

    final existingSide = (existingData[side] as String?) ?? '';
    final separator = existingSide.isEmpty ? '' : '\n\n';
    final newSide = '$existingSide$separator$embed';

    final now = DateTime.now().toUtc().toIso8601String();
    final changedFields = <String, dynamic>{side: newSide, 'updatedAt': now};
    final updatedData = {...existingData, ...changedFields};

    db.transaction(() {
      final txRow = db.queryOne(Queries.getNextTxId);
      final txId = txRow?['next_tx - 1'] as int?;

      db
        ..execute(Queries.updateCardData, [jsonEncode(updatedData), cardId])
        ..execute(Queries.insertCrudEntry, [
          jsonEncode({
            'op': 'PATCH',
            'type': 'Card',
            'id': cardId,
            'data': changedFields,
          }),
          txId,
        ]);
    });

    print(green('Media attached to $side of card ${cardId.substring(0, 8)}'));
    print('File:  ${dst.path}');
    print('Embed: $embed');
    print('The running Space app will upload this to S3 on the next sync.');
  }
}
