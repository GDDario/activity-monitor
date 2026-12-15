import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:app/data/services/database/migrations.dart';
import 'package:app/data/services/notification_database.dart';

void main() {
  late Directory dir;
  late String path;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('notification-db');
    path = '${dir.path}/test.db';
    final db = sqlite3.open(path);
    migrateDatabase(db);
    db.execute(
      "INSERT INTO local_profile(slot,id,display_name,appearance,language,revision) VALUES(1,'local','Robin','system','device',0)",
    );
    db.close();
  });
  tearDown(() => dir.deleteSync(recursive: true));
  test(
    'reopening preserves profile and durable opt-in and native mappings',
    () async {
      final db = sqlite3.open(path);
      migrateDatabase(db);
      expect(
        db
            .select('SELECT display_name FROM local_profile')
            .single['display_name'],
        'Robin',
      );
      db.close();
      final store = NotificationDatabase(path: path);
      expect(await store.readEnabled(), false);
      await store.writeEnabled(true);
      final ids = await store.allocate(['a', 'b']);
      expect(ids['a'], isNot(ids['b']));
      final reopened = NotificationDatabase(path: path);
      expect(await reopened.readEnabled(), true);
      expect((await reopened.allocate(['b', 'a']))['a'], ids['a']);
    },
  );
  test('invalid settings and duplicate native identifiers are constrained', () {
    final db = sqlite3.open(path);
    addTearDown(db.close);
    migrateDatabase(db);
    expect(
      () => db.execute('UPDATE notification_settings SET enabled=2'),
      throwsA(isA<SqliteException>()),
    );
    db.execute("INSERT INTO notification_ids(occurrence_id) VALUES('a')");
    expect(
      () =>
          db.execute("INSERT INTO notification_ids(occurrence_id) VALUES('a')"),
      throwsA(isA<SqliteException>()),
    );
  });
  test('a conflicting notification table rolls back the whole baseline', () {
    final db = sqlite3.openInMemory();
    addTearDown(db.close);
    db.execute('CREATE TABLE notification_ids (existing TEXT)');
    db.execute("INSERT INTO notification_ids VALUES ('kept')");
    expect(() => migrateDatabase(db), throwsA(isA<SqliteException>()));
    expect(db.select('PRAGMA user_version').single.values.single, 0);
    expect(db.select("SELECT name FROM sqlite_master WHERE type = 'table'"), [
      {'name': 'notification_ids'},
    ]);
    expect(
      db.select('PRAGMA table_info(notification_ids)').map((r) => r['name']),
      ['existing'],
    );
    expect(
      db.select('SELECT existing FROM notification_ids').single['existing'],
      'kept',
    );
  });
}
