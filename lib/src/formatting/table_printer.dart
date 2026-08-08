import 'colors.dart';

/// Prints data as an aligned terminal table.
void printTable({
  required List<String> headers,
  required List<List<String>> rows,
  List<bool>? rightAlign,
}) {
  if (rows.isEmpty) {
    return;
  }

  final colCount = headers.length;
  final widths = List<int>.generate(colCount, (i) => headers[i].length);

  for (final row in rows) {
    for (var i = 0; i < colCount && i < row.length; i++) {
      if (row[i].length > widths[i]) {
        widths[i] = row[i].length;
      }
    }
  }

  // Cap column widths at 50 for readability
  for (var i = 0; i < colCount; i++) {
    if (widths[i] > 50) {
      widths[i] = 50;
    }
  }

  String pad(String s, int width, {bool right = false}) {
    final truncated =
        s.length > width ? '${s.substring(0, width - 1)}\u2026' : s;
    return right ? truncated.padLeft(width) : truncated.padRight(width);
  }

  // Header
  final headerLine = StringBuffer();
  for (var i = 0; i < colCount; i++) {
    if (i > 0) {
      headerLine.write('  ');
    }
    headerLine.write(bold(pad(headers[i], widths[i])));
  }
  print(headerLine);

  // Separator
  final sep = StringBuffer();
  for (var i = 0; i < colCount; i++) {
    if (i > 0) {
      sep.write('  ');
    }
    sep.write('\u2500' * widths[i]);
  }
  print(dim(sep.toString()));

  // Rows
  for (final row in rows) {
    final line = StringBuffer();
    for (var i = 0; i < colCount; i++) {
      if (i > 0) {
        line.write('  ');
      }
      final isRight =
          rightAlign != null && i < rightAlign.length && rightAlign[i];
      line.write(pad(i < row.length ? row[i] : '', widths[i], right: isRight));
    }
    print(line);
  }
}

/// Prints a labeled key-value section.
void printKeyValue(String key, String value) {
  print('${bold(key)}: $value');
}
