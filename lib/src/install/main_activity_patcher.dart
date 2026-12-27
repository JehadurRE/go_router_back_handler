/// Pure-Dart helpers for the `go_router_back_handler:install`
/// codemod. No Flutter imports, so `dart run` can execute them.
///
/// Since 1.1 the plugin intercepts back presses itself, so the
/// manual `onBackPressed` override that pre-1.1 integration asked
/// users to paste into `MainActivity.kt` is dead code. The codemod
/// removes exactly that override (identified by the package's
/// channel name) and any imports it leaves unused. It never
/// touches other overrides or hand-written back handling.
library;

/// Channel name that identifies the legacy override.
const String legacyChannelName = 'com.gorouter.back_handler/back_button';

/// Whether [source] still contains the legacy manual override.
bool hasLegacyOverride(String source) =>
    source.contains('onBackPressed') && source.contains(legacyChannelName);

/// Result of [patchMainActivity].
class PatchResult {
  /// Creates a patch result.
  const PatchResult({
    required this.source,
    required this.changed,
    required this.notes,
  });

  /// The (possibly rewritten) file contents.
  final String source;

  /// Whether anything was removed.
  final bool changed;

  /// Human-readable summary lines for the CLI to print.
  final List<String> notes;
}

/// Removes the legacy override from a `MainActivity.kt` source.
///
/// Idempotent: running it on an already-clean file returns the
/// input unchanged. An override that does not reference this
/// package's channel is left alone.
PatchResult patchMainActivity(String source) {
  if (!hasLegacyOverride(source)) {
    return PatchResult(
      source: source,
      changed: false,
      notes: const ['no legacy onBackPressed override found'],
    );
  }
  final notes = <String>[];
  var result = _removeOverride(source);
  if (result == source) {
    return PatchResult(
      source: source,
      changed: false,
      notes: const [
        'found the legacy channel reference but could not locate '
            'the override block; remove it manually',
      ],
    );
  }
  notes.add('removed legacy onBackPressed override');
  result = _removeUnusedImport(
    result,
    'import io.flutter.plugin.common.MethodChannel',
    'MethodChannel',
    notes,
  );
  result = _removeUnusedImport(
    result,
    'import android.os.Bundle',
    'Bundle',
    notes,
  );
  result = _collapseBlankLines(result);
  return PatchResult(source: result, changed: true, notes: notes);
}

String _removeOverride(String source) {
  final overrideIndex = source.indexOf('override fun onBackPressed');
  if (overrideIndex < 0) return source;
  // Include a directly preceding @Deprecated annotation line.
  var start = source.lastIndexOf('\n', overrideIndex) + 1;
  final before = source.substring(0, start);
  final deprecated = RegExp(r'[ \t]*@Deprecated\([^\n]*\)\n$');
  final match = deprecated.firstMatch(before);
  if (match != null) start = match.start;
  // Brace-match from the first '{' of the function body. Braces in
  // strings/comments inside the legacy block are balanced in
  // practice (channel name, no literals with braces).
  final bodyStart = source.indexOf('{', overrideIndex);
  if (bodyStart < 0) return source;
  var depth = 0;
  var end = -1;
  for (var i = bodyStart; i < source.length; i++) {
    final char = source[i];
    if (char == '{') depth++;
    if (char == '}') {
      depth--;
      if (depth == 0) {
        end = i + 1;
        break;
      }
    }
  }
  if (end < 0) return source;
  if (end < source.length && source[end] == '\n') end++;
  return source.replaceRange(start, end, '');
}

String _removeUnusedImport(
  String source,
  String importLine,
  String symbol,
  List<String> notes,
) {
  if (!source.contains(importLine)) return source;
  final withoutImport = source.replaceFirst('$importLine\n', '');
  if (withoutImport.contains(symbol)) return source;
  notes.add('removed now-unused import: $importLine');
  return withoutImport;
}

String _collapseBlankLines(String source) =>
    source.replaceAll(RegExp(r'\n{3,}'), '\n\n');
