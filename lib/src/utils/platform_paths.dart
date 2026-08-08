import 'dart:io';

import 'package:path/path.dart' as p;

/// Returns the default path to the Space SQLite database.
///
/// On macOS, checks both the sandboxed Containers path
/// (App Store build) and the non-sandboxed Application
/// Support path (dev build).
String getDefaultDbPath() {
  if (Platform.isMacOS) {
    final home = Platform.environment['HOME']!;

    // Sandboxed (App Store) path — check first as this
    // is most common
    final sandboxed = p.join(
      home,
      'Library',
      'Containers',
      'app.getspace.space',
      'Data',
      'Library',
      'Application Support',
      'app.getspace.space',
      'space.db',
    );
    if (File(sandboxed).existsSync()) {
      return sandboxed;
    }

    // Non-sandboxed (dev build) path
    final nonSandboxed = p.join(
      home,
      'Library',
      'Application Support',
      'app.getspace.space',
      'space.db',
    );
    if (File(nonSandboxed).existsSync()) {
      return nonSandboxed;
    }

    // Return the sandboxed path as default
    // (better error message)
    return sandboxed;
  } else if (Platform.isLinux) {
    final home = Platform.environment['HOME']!;
    return p.join(home, '.local', 'share', 'app.getspace.space', 'space.db');
  } else if (Platform.isWindows) {
    final appData = Platform.environment['APPDATA']!;
    return p.join(appData, 'app.getspace.space', 'space.db');
  }
  throw UnsupportedError('Unsupported platform: ${Platform.operatingSystem}');
}
