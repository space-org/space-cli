import 'dart:io';

import 'package:path/path.dart' as p;

/// Returns the default path to the Space frontend's `pending_media/`
/// directory.
///
/// Mirrors what Flutter's `path_provider.getApplicationDocumentsDirectory()`
/// returns on each platform, with the `pending_media` subdir appended.
/// The CLI writes localhost-URL files here so the running app picks them
/// up via `MediaUploadService` on the next connectivity/sync event.
///
/// On macOS, checks the sandboxed Containers path first (App Store build)
/// and falls back to the non-sandboxed user Documents path (dev build).
String getDefaultPendingMediaDir() {
  if (Platform.isMacOS) {
    final home = Platform.environment['HOME']!;

    final sandboxed = p.join(
      home,
      'Library',
      'Containers',
      'app.getspace.space',
      'Data',
      'Documents',
      'pending_media',
    );
    if (Directory(p.dirname(sandboxed)).existsSync()) {
      return sandboxed;
    }

    return p.join(home, 'Documents', 'pending_media');
  } else if (Platform.isLinux) {
    final home = Platform.environment['HOME']!;
    final xdgData =
        Platform.environment['XDG_DATA_HOME'] ??
        p.join(home, '.local', 'share');
    return p.join(xdgData, 'app.getspace.space', 'pending_media');
  } else if (Platform.isWindows) {
    final appData = Platform.environment['APPDATA']!;
    return p.join(appData, 'app.getspace.space', 'pending_media');
  }
  throw UnsupportedError('Unsupported platform: ${Platform.operatingSystem}');
}
