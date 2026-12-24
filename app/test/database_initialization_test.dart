import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'package:app/data/services/database/app_database.dart';
import 'package:app/data/services/database/migrations.dart';

void main() {
  test(
    'initializes a fresh database and preserves data on reopening',
    () async {
      Directory('../.scratches').createSync(recursive: true);
      final directory = await Directory('../.scratches')
          .createTemp('activity_database_');
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/activity_monitor.db';
      initializeDatabaseAtPath(path);
      final first = sqlite3.open(path);
      expect(first.select('PRAGMA user_version').single.values.single, 1);
      first.execute(
        "INSERT INTO tasks (id, title, start_date, cadence) VALUES ('id', 'Walk', '2024-02-29', 'daily')",
      );
      first.close();
      initializeDatabaseAtPath(path);
      final reopened = sqlite3.open(path);
      addTearDown(reopened.close);
      expect(
        reopened
            .select("SELECT title FROM tasks WHERE id = 'id'")
            .single['title'],
        'Walk',
      );
    },
  );

  test('rejects newer schemas without modifying data', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    db.execute('CREATE TABLE preserved (value TEXT)');
    db.execute("INSERT INTO preserved VALUES ('kept')");
    db.execute('PRAGMA user_version = 99');
    expect(() => migrateDatabase(db), throwsStateError);
    expect(db.select('PRAGMA user_version').single.values.single, 99);
    expect(db.select('SELECT value FROM preserved').single['value'], 'kept');
  });

  test(
    'enforces persisted schema constraints on a reopened database',
    () async {
      Directory('../.scratches').createSync(recursive: true);
      final directory = await Directory('../.scratches')
          .createTemp('activity_integrity_');
      addTearDown(() => directory.delete(recursive: true));
      final path = '${directory.path}/activity_monitor.db';
      initializeDatabaseAtPath(path);
      final db = sqlite3.open(path);
      addTearDown(db.close);
      db.execute('PRAGMA foreign_keys = ON');
      expect(
        () => db.execute(
          "INSERT INTO tasks (id, title, start_date, cadence) VALUES ('invalid', '', '2024-01-01', 'daily')",
        ),
        throwsA(isA<SqliteException>()),
      );
      expect(
        () => db.execute(
          "INSERT INTO task_participants VALUES ('missing', 'missing')",
        ),
        throwsA(isA<SqliteException>()),
      );
    },
  );

  test('reports a lock that is never released after the time limit', () {
    final root = Directory('../.scratches')..createSync(recursive: true);
    final directory = root.createTempSync('activity_lock_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final path = '${directory.path}/activity_monitor.db';
    initializeDatabaseAtPath(path);
    final other = sqlite3.open(path);
    addTearDown(other.close);
    other.execute('BEGIN IMMEDIATE');

    const limit = Duration(milliseconds: 300);
    final waited = Stopwatch()..start();
    expect(
      () => initializeDatabaseAtPath(path, lockTimeout: limit),
      throwsA(
        isA<SqliteException>().having(
          (e) => e.resultCode,
          'resultCode',
          SqlError.SQLITE_BUSY,
        ),
      ),
    );
    expect(waited.elapsed, greaterThanOrEqualTo(limit));
    // Well below the default limit of 5 seconds.
    expect(waited.elapsed, lessThan(const Duration(seconds: 3)));
  });

  test('applies only pending migrations to an existing database', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    db.execute('CREATE TABLE existing (value TEXT)');
    db.execute("INSERT INTO existing VALUES ('kept')");
    db.execute(
      'CREATE TABLE migrations (id INTEGER PRIMARY KEY AUTOINCREMENT, migration TEXT NOT NULL UNIQUE, batch INTEGER NOT NULL CHECK(batch > 0))',
    );
    db.execute(
      "INSERT INTO migrations (migration, batch) VALUES ('migration_0001', 1)",
    );
    db.execute('PRAGMA user_version = 1');
    migrateDatabase(
      db,
      migrations: [
        DatabaseMigration(1, (_) => throw StateError('already applied')),
        DatabaseMigration(
          2,
          (database) => database.execute(
            'ALTER TABLE existing ADD COLUMN added INTEGER DEFAULT 7',
          ),
        ),
      ],
    );
    expect(db.select('PRAGMA user_version').single.values.single, 2);
    expect(
      db.select('SELECT value, added FROM existing').single['value'],
      'kept',
    );
    expect(db.select('SELECT added FROM existing').single['added'], 7);
  });

  test(
    'rejects inconsistent migration history without changing existing records',
    () {
      final db = sqlite3.openInMemory();
      addTearDown(db.close);
      migrateDatabase(db);
      db.execute(
        "INSERT INTO tasks (id, title, start_date) VALUES ('kept', 'Walk', '2024-02-29')",
      );
      db.execute(
        'DELETE FROM migrations WHERE id = (SELECT MIN(id) FROM migrations)',
      );
      expect(() => migrateDatabase(db), throwsStateError);
      expect(db.select('SELECT title FROM tasks').single['title'], 'Walk');
    },
  );

  test('an injected migration runs once', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    var runs = 0;
    final migrations = [
      DatabaseMigration(1, (database) {
        runs++;
        database.execute('CREATE TABLE added (value TEXT)');
        database.execute("INSERT INTO added VALUES ('stored')");
      }),
    ];
    migrateDatabase(db, migrations: migrations);
    migrateDatabase(db, migrations: migrations);
    expect(runs, 1);
    expect(db.select('SELECT value FROM added').single['value'], 'stored');
  });

  test('rolls back schema and version when a migration fails', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    expect(
      () => migrateDatabase(
        db,
        migrations: [
          DatabaseMigration(1, (database) {
            database.execute('CREATE TABLE partial (id INTEGER)');
            throw StateError('failure');
          }),
        ],
      ),
      throwsStateError,
    );
    expect(db.select('PRAGMA user_version').single.values.single, 0);
    expect(
      db.select("SELECT name FROM sqlite_master WHERE name = 'partial'"),
      isEmpty,
    );
  });
}
