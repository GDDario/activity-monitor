import 'package:sqlite3/sqlite3.dart';

/// The normalized SQL of every object declared in [db], keyed by
/// `<type> <name>` and sorted by that key. Stored rows are never read.
///
/// Automatic indexes are omitted: SQLite stores no SQL for them, and the
/// table constraints that create them are already listed.
Map<String, String> schemaObjects(Database db) => {
  for (final row in db.select(
    'SELECT type, name, sql FROM sqlite_master WHERE sql IS NOT NULL '
    'ORDER BY type, name',
  ))
    '${row['type']} ${row['name']}': _normalize(
      row['sql'] as String,
      onePartPerLine: row['type'] == 'table',
    ),
};

/// [schemaObjects] as text, one block per object, so differences are local.
String schemaListing(Database db) =>
    schemaObjects(db).entries
        .map((object) => '-- ${object.key}\n${object.value};\n')
        .join('\n');

/// Reads the objects back from the text written by [schemaListing].
Map<String, String> parseSchemaListing(String listing) => Map.fromEntries(
  listing.replaceAll('\r\n', '\n').trimRight().split('\n\n').map((block) {
    final header = block.indexOf('\n');
    return MapEntry(
      block.substring('-- '.length, header),
      block.substring(header + 1, block.length - ';'.length),
    );
  }),
);

// Quoted text is matched first so that its contents are never rewritten.
final _token = RegExp(
  r'''('(?:[^']|'')*'|"(?:[^"]|"")*"|`[^`]*`|\[[^\]]*\])|(\s+)|([(),])|([^'"`\[\s(),]+)''',
);

/// Collapses whitespace and gives parentheses and commas a single spelling.
/// With [onePartPerLine], each top-level part of the first parentheses (a
/// table's columns and constraints) goes on its own line.
String _normalize(String sql, {required bool onePartPerLine}) {
  final result = StringBuffer();
  var depth = 0;
  var space = false;
  var previous = '';
  for (final match in _token.allMatches(sql)) {
    if (match[2] != null) {
      space = true;
      continue;
    }
    final text = match[0]!;
    if (text == ')') depth--;
    final breaksLine =
        onePartPerLine &&
        ((depth == 0 && text == ')') ||
            (depth == 1 && (previous == '(' || previous == ',')));
    if (breaksLine) {
      result.write(depth == 0 ? '\n' : '\n  ');
    } else if (previous == ',' ||
        (space && previous != '(' && !const ['(', ')', ','].contains(text))) {
      result.write(' ');
    }
    result.write(text);
    if (text == '(') depth++;
    space = false;
    previous = text;
  }
  return result.toString();
}
