import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'helpers/schema_listing.dart';

void main() {
  Database open() {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    return db;
  }

  test('ignores creation order, layout, and stored rows', () {
    final compact = open()
      ..execute('CREATE TABLE a(id TEXT,n INTEGER CHECK(n IN(0,1)))')
      ..execute('CREATE INDEX a_n ON a(n,id)')
      ..execute('CREATE TABLE b(id TEXT)');
    final spread = open()
      ..execute('CREATE TABLE b (\n  id TEXT\n)')
      ..execute(
        'CREATE TABLE a (\n  id TEXT ,\n  n INTEGER CHECK ( n IN (0, 1) )\n)',
      )
      ..execute('CREATE INDEX a_n ON a (n, id)')
      ..execute("INSERT INTO b VALUES ('Example: row')");

    expect(schemaListing(spread), schemaListing(compact));
  });

  test('lists one block per object with one line per column or constraint', () {
    final db = open()
      ..execute("CREATE TABLE a(x TEXT DEFAULT ' ( , ) ', y, UNIQUE(x, y))")
      ..execute(
        'CREATE TRIGGER a_t AFTER INSERT ON a BEGIN\n  DELETE FROM a;\nEND',
      );

    expect(
      schemaListing(db),
      '-- table a\n'
      'CREATE TABLE a(\n'
      "  x TEXT DEFAULT ' ( , ) ',\n"
      '  y,\n'
      '  UNIQUE(x, y)\n'
      ');\n'
      '\n'
      '-- trigger a_t\n'
      'CREATE TRIGGER a_t AFTER INSERT ON a BEGIN DELETE FROM a; END;\n',
    );
  });
}
