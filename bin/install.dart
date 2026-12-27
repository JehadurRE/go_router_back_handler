/// Removes the pre-1.1 manual `onBackPressed` override from the
/// app's `MainActivity.kt`. Since 1.1 the plugin intercepts back
/// presses itself (predictive back included), so the override is
/// dead code.
///
/// Usage, from the app root:
///
/// ```sh
/// dart run go_router_back_handler:install          # patch
/// dart run go_router_back_handler:install --check  # CI check
/// dart run go_router_back_handler:install --path path/to/MainActivity.kt
/// ```
///
/// Exit codes: 0 = clean/patched, 1 = --check found the legacy
/// override (or no MainActivity was found), 2 = bad arguments.
library;

import 'dart:io';

import 'package:go_router_back_handler/src/install/'
    'main_activity_patcher.dart';

Future<void> main(List<String> args) async {
  var checkOnly = false;
  String? explicitPath;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--check':
        checkOnly = true;
      case '--path':
        if (i + 1 >= args.length) {
          stderr.writeln('--path needs a value');
          exitCode = 2;
          return;
        }
        explicitPath = args[++i];
      case '--help':
      case '-h':
        stdout.writeln('Usage: dart run '
            'go_router_back_handler:install [--check] '
            '[--path MainActivity.kt]');
        return;
      default:
        stderr.writeln('Unknown argument: ${args[i]}');
        exitCode = 2;
        return;
    }
  }

  final file = explicitPath != null
      ? File(explicitPath)
      : _findMainActivity(Directory.current);
  if (file == null || !file.existsSync()) {
    stderr.writeln('No MainActivity.kt found under '
        'android/app/src/main/kotlin. Run from the app root or '
        'pass --path.');
    exitCode = 1;
    return;
  }

  final source = await file.readAsString();
  final result = patchMainActivity(source);
  for (final note in result.notes) {
    stdout.writeln('${file.path}: $note');
  }
  if (!result.changed) return;
  if (checkOnly) {
    stdout.writeln('Legacy override present. Run without '
        '--check to remove it.');
    exitCode = 1;
    return;
  }
  await file.writeAsString(result.source);
  stdout.writeln('${file.path}: patched. The plugin now handles '
      'back presses with no MainActivity code.');
}

File? _findMainActivity(Directory root) {
  final kotlinRoot = Directory(
    '${root.path}/android/app/src/main/kotlin',
  );
  if (!kotlinRoot.existsSync()) return null;
  for (final entity in kotlinRoot.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('MainActivity.kt')) {
      return entity;
    }
  }
  return null;
}
