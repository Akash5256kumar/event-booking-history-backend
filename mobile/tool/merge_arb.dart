// Merges every `l10n_parts/*.arb` into `lib/l10n/app_en.arb` (guide §9.2).
//
// Usage: dart run tool/merge_arb.dart
//
// Fails (exit code 1) when two parts define the same key, so parallel feature
// owners cannot silently overwrite each other's strings.
import 'dart:convert';
import 'dart:io';

/// Thrown when two ARB parts define the same message (or `@` metadata) key.
class DuplicateArbKeyException implements Exception {
  /// Creates the exception for [key] defined in both [firstPart] and [secondPart].
  const DuplicateArbKeyException(this.key, this.firstPart, this.secondPart);

  /// The duplicated key.
  final String key;

  /// The part that defined [key] first.
  final String firstPart;

  /// The part that defined [key] again.
  final String secondPart;

  @override
  String toString() =>
      'Duplicate ARB key "$key" in "$secondPart" (already defined in "$firstPart")';
}

/// Merges ARB [parts] (part name → raw JSON) into one ordered map.
///
/// `@@locale` is taken once; message keys are sorted alphabetically with each
/// `@key` metadata entry directly after its message.
Map<String, Object?> mergeArbParts(Map<String, String> parts, {String locale = 'en'}) {
  final owners = <String, String>{};
  final merged = <String, Object?>{};
  final names = parts.keys.toList()..sort();
  for (final name in names) {
    final decoded = jsonDecode(parts[name]!) as Map<String, dynamic>;
    for (final entry in decoded.entries) {
      if (entry.key == '@@locale') continue;
      final owner = owners[entry.key];
      if (owner != null) throw DuplicateArbKeyException(entry.key, owner, name);
      owners[entry.key] = name;
      merged[entry.key] = entry.value;
    }
  }
  final messageKeys = merged.keys.where((k) => !k.startsWith('@')).toList()..sort();
  return <String, Object?>{
    '@@locale': locale,
    for (final key in messageKeys) ...{
      key: merged[key],
      if (merged.containsKey('@$key')) '@$key': merged['@$key'],
    },
  };
}

Future<void> main(List<String> args) async {
  final partsDir = Directory('l10n_parts');
  final output = File('lib/l10n/app_en.arb');
  if (!partsDir.existsSync()) {
    stderr.writeln('merge_arb: l10n_parts/ not found (run from the project root)');
    exit(1);
  }
  final files = partsDir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.arb'))
      .toList();
  final parts = <String, String>{
    for (final f in files) f.uri.pathSegments.last: f.readAsStringSync(),
  };
  try {
    final merged = mergeArbParts(parts);
    output.parent.createSync(recursive: true);
    output.writeAsStringSync('${const JsonEncoder.withIndent('  ').convert(merged)}\n');
    stdout.writeln(
      'merge_arb: ${files.length} parts → ${output.path} '
      '(${merged.keys.where((k) => !k.startsWith('@')).length} messages)',
    );
  } on DuplicateArbKeyException catch (e) {
    stderr.writeln('merge_arb: $e');
    exit(1);
  } on FormatException catch (e) {
    stderr.writeln('merge_arb: invalid JSON — $e');
    exit(1);
  }
}
