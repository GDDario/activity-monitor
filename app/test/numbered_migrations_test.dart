import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/migrations.dart';

void main() {
  test('numbered migrations preserve their persistent history identifiers', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    migrateDatabase(db);
    migrateDatabase(db);
    expect(
      db
          .select('SELECT migration FROM migrations ORDER BY id')
          .map((row) => row['migration']),
      [
        '0001_baseline',
        '0002_indicator_panels',
        '0003_focus_revision',
        '0004_goal_kinds',
        '0005_open_overdue',
      ],
    );
  });
}
