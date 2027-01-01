import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/app_database.dart';
import 'package:app/data/services/database/migrations.dart';

import 'helpers/schema_listing.dart';

/// What migrations 0001-0005 built, captured before they became one.
Map<String, String> _version5Schema() =>
    parseSchemaListing(File('test/fixtures/schema_v5.sql').readAsStringSync());

const _version5History = [
  '0001_baseline',
  '0002_indicator_panels',
  '0003_focus_revision',
  '0004_goal_kinds',
  '0005_open_overdue',
];

Future<String> _databasePath() async {
  final directory = await Directory('../.scratches').createTemp('schema-');
  addTearDown(() => directory.delete(recursive: true));
  return '${directory.path}/activity_monitor.db';
}

/// A database with a history from before the migrations became one.
void _createEarlierDatabase(String path, List<String> history) {
  final db = sqlite3.open(path);
  db.execute(_version5Schema()['table migrations']!);
  db.execute('CREATE TABLE existing (value TEXT)');
  db.execute("INSERT INTO existing VALUES ('kept')");
  for (final name in history) {
    db.execute('INSERT INTO migrations (migration, batch) VALUES (?, 1)', [
      name,
    ]);
  }
  db.execute('PRAGMA user_version = ${history.length}');
  db.close();
}

void main() {
  test('one migration builds the schema the earlier five built', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);

    migrateDatabase(db);

    expect(schemaObjects(db), _version5Schema());
    expect(db.select('PRAGMA user_version').single.values.single, 1);
    expect(db.select('SELECT migration, batch FROM migrations'), [
      {'migration': '0001_initial_schema', 'batch': 1},
    ]);
  });

  test('a new installation starts twice with no example records', () async {
    final path = await _databasePath();

    initializeDatabaseAtPath(path);
    initializeDatabaseAtPath(path);

    final db = sqlite3.open(path);
    addTearDown(db.close);
    for (final table in [
      'tasks',
      'task_occurrences',
      'task_participants',
      'calendar_participants',
    ]) {
      expect(db.select('SELECT * FROM $table'), isEmpty, reason: table);
    }
    expect(db.select('SELECT * FROM migrations'), hasLength(1));
    // Required rows are not examples: they stay as an upgrade left them.
    expect(db.select('SELECT slot, enabled FROM notification_settings'), [
      {'slot': 1, 'enabled': 0},
    ]);
    final types = db.select('SELECT builtin, notice FROM task_types');
    expect(types, isNotEmpty);
    expect(types.every((t) => t['builtin'] == 1 && t['notice'] == 0), isTrue);
  });

  for (final (version, message) in [
    (1, 'Database migration history does not match version'),
    (2, 'Unsupported database version'),
    (5, 'Unsupported database version'),
  ]) {
    test('a version-$version database from before the migrations became one is '
        'rejected and left byte-identical', () async {
      final path = await _databasePath();
      _createEarlierDatabase(path, _version5History.take(version).toList());
      final before = File(path).readAsBytesSync();

      expect(
        () => initializeDatabaseAtPath(path),
        throwsA(isA<StateError>().having((e) => e.message, 'message', message)),
      );

      expect(File(path).readAsBytesSync(), before);
      expect(File(path).parent.listSync(), hasLength(1));
    });
  }

  test('a version-1 database without migration history is rejected and left '
      'byte-identical', () async {
    final path = await _databasePath();
    final db = sqlite3.open(path);
    db.execute('CREATE TABLE existing (value TEXT)');
    db.execute("INSERT INTO existing VALUES ('kept')");
    db.execute('PRAGMA user_version = 1');
    db.close();
    final before = File(path).readAsBytesSync();

    expect(
      () => initializeDatabaseAtPath(path),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'Database migration history is missing',
        ),
      ),
    );

    expect(File(path).readAsBytesSync(), before);
    expect(File(path).parent.listSync(), hasLength(1));
  });
}
