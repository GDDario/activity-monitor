import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'helpers/profile_ready.dart';

import 'package:app/app/activity_monitor_app.dart';
import 'package:app/app/runtime_profile.dart';
import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/data/services/database/app_database.dart';
import 'package:app/domain/models/task_result.dart';

void main() {
  test(
    'startup defaults to development and leaves the release file intact',
    () async {
      Directory('../.scratches').createSync(recursive: true);
      final directory = await Directory('../.scratches')
          .createTemp('activity_boot_');
      addTearDown(() => directory.delete(recursive: true));
      final release = File('${directory.path}/activity_monitor.db');
      final container = ProviderContainer(
        overrides: [
          ...profileReadyOverrides(),
          databaseDirectoryProvider.overrideWithValue(() async => directory),
        ],
      );
      addTearDown(container.dispose);
      final path = await container.read(databaseInitializationProvider.future);
      expect(path, '${directory.path}/dev/activity_monitor.db');
      expect(release.existsSync(), isFalse);
      expect(await File(path).exists(), isTrue);
      final db = sqlite3.open(path);
      addTearDown(db.close);
      expect(db.select('PRAGMA user_version').single.values.single, 1);
      expect(db.select('SELECT * FROM migrations').length, 1);
      expect(db.select('SELECT * FROM tasks'), isEmpty);
    },
  );
  test(
    'named development startup migrates only the selected database',
    () async {
      final root = Directory('../.scratches')..createSync(recursive: true);
      final directory = root.createTempSync('named-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final release = File('${directory.path}/activity_monitor.db')
        ..writeAsStringSync('release');
      final profile = RuntimeProfile.detect(
        isRelease: false,
        environment: const {'ACTIVITY_MONITOR_PROFILE': 'demo'},
        start: null,
      );
      final container = ProviderContainer(
        overrides: [
          runtimeProfileProvider.overrideWithValue(profile),
          databaseDirectoryProvider.overrideWithValue(() async => directory),
        ],
      );
      addTearDown(container.dispose);
      final path = await container.read(databaseInitializationProvider.future);
      expect(path, '${directory.path}/dev/worktrees/demo/activity_monitor.db');
      expect(File(path).existsSync(), isTrue);
      expect(release.readAsStringSync(), 'release');
    },
  );

  for (final hasRelease in [false, true]) {
    final state = hasRelease ? 'existing' : 'missing';
    test('a corrupt development database is reported and leaves the $state '
        'release file as it was', () async {
      final root = Directory('../.scratches')..createSync(recursive: true);
      final directory = root.createTempSync('corrupt-');
      addTearDown(() => directory.deleteSync(recursive: true));
      final releaseFile = File('${directory.path}/activity_monitor.db');
      // A usable release database, so that falling back to it would succeed.
      if (hasRelease) initializeDatabaseAtPath(releaseFile.path);
      final release = hasRelease ? releaseFile.readAsBytesSync() : null;
      final corrupt = 'not a database ' * 100;
      final development = File('${directory.path}/dev/activity_monitor.db')
        ..createSync(recursive: true)
        ..writeAsStringSync(corrupt);
      final container = ProviderContainer(
        overrides: [
          databaseDirectoryProvider.overrideWithValue(() async => directory),
        ],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(databaseInitializationProvider.future),
        throwsA(isA<SqliteException>()),
      );

      expect(
        directory
            .listSync(recursive: true)
            .whereType<File>()
            // Windows lists them with its own separator.
            .map((file) => file.path.replaceAll(r'\', '/')),
        unorderedEquals([
          for (final file in [development, if (hasRelease) releaseFile])
            file.path.replaceAll(r'\', '/'),
        ]),
      );
      expect(development.readAsStringSync(), corrupt);
      if (hasRelease) expect(releaseFile.readAsBytesSync(), release);
    });
  }

  testWidgets(
    'starts database initialization on Today without opening calendar',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...profileReadyOverrides(),
            databaseInitializationProvider.overrideWith((ref) async {
              calls++;
              return '/unused';
            }),
          ],
          child: const ActivityMonitorApp(),
        ),
      );
      await tester.pump();
      expect(calls, 1);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
        'Activity Monitor - dev',
      );
      expect(
        find.textContaining(RegExp('Good (morning|afternoon|evening)')),
        findsOneWidget,
      );
    },
  );

  test('calendar loading waits for a write on another connection', () async {
    final root = Directory('../.scratches')..createSync(recursive: true);
    final directory = root.createTempSync('calendar-lock-');
    addTearDown(() => directory.deleteSync(recursive: true));
    final path = '${directory.path}/activity_monitor.db';
    initializeDatabaseAtPath(path);
    final writer = sqlite3.open(path);
    addTearDown(writer.close);
    writer.execute('BEGIN EXCLUSIVE');
    final container = ProviderContainer(
      overrides: [
        ...profileReadyOverrides(),
        databaseInitializationProvider.overrideWith((ref) async => path),
        ensureTaskRangeProvider.overrideWithValue(
          (range) async => const TaskSuccess([]),
        ),
      ],
    );
    addTearDown(container.dispose);
    Timer(const Duration(milliseconds: 700), () => writer.execute('COMMIT'));
    final data = await container.read(calendarDataProvider.future);
    expect(data.entries, isEmpty);
  });

  test('calendar loading propagates database initialization failure', () async {
    final container = ProviderContainer(
      overrides: [
        ...profileReadyOverrides(),
        databaseInitializationProvider.overrideWith(
          (ref) async => throw StateError('failed'),
        ),
      ],
    );
    addTearDown(container.dispose);
    await expectLater(
      container.read(calendarDataProvider.future),
      throwsStateError,
    );
  });

  testWidgets('a corrupt development database is reported on the first screen, '
      'and Retry opens it after a repair', (tester) async {
    final development = _developmentDatabase(corrupt: true);
    await _startApp(tester, development);
    await _waitFor(tester, _unavailable);

    development.deleteSync();
    await tester.tap(find.text('Retry'));
    await _waitFor(tester, _welcome);
  });

  testWidgets('selecting Retry twice at once starts the database once', (
    tester,
  ) async {
    var starts = 0;
    final development = _developmentDatabase(corrupt: true);
    await _startApp(tester, development, onStart: () => starts++);
    await _waitFor(tester, _unavailable);
    expect(starts, 1);

    development.deleteSync();
    await tester.tap(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    await _waitFor(tester, _welcome);

    expect(starts, 2);
  });

  testWidgets('startup waits for a short lock and shows no error', (
    tester,
  ) async {
    final development = _developmentDatabase();
    final other = sqlite3.open(development.path);
    addTearDown(other.close);
    other.execute('BEGIN IMMEDIATE');

    await _startApp(tester, development);
    for (var i = 0; i < 10; i++) {
      await _pumpRealTime(tester);
      expect(_unavailable, findsNothing);
    }
    expect(_welcome, findsNothing);

    other.execute('COMMIT');
    await _waitFor(tester, _welcome);
  });

  testWidgets('calendar shows unavailable when startup initialization fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...profileReadyOverrides(),
          databaseInitializationProvider.overrideWith(
            // Riverpod retries exceptions by default, but not errors.
            (ref) async => throw SqliteException(
              extendedResultCode: SqlError.SQLITE_NOTADB,
              message: 'private database detail',
            ),
          ),
        ],
        child: const ActivityMonitorApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(BottomAppBar),
        matching: find.text('Calendar'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Calendar data is currently unavailable.'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(
      find.text('Calendar data is currently unavailable.'),
      findsOneWidget,
    );
    expect(find.textContaining('private database detail'), findsNothing);
  });
}

final _unavailable = find.text(
  'Your profile is unavailable. Please try again.',
);
final _welcome = find.text('Welcome to your rhythm');

/// The database that an unnamed development run opens, in a temporary directory.
File _developmentDatabase({bool corrupt = false}) {
  final root = Directory('../.scratches')..createSync(recursive: true);
  final directory = root.createTempSync('startup-');
  addTearDown(() => directory.deleteSync(recursive: true));
  final file = File('${directory.path}/dev/activity_monitor.db');
  file.parent.createSync();
  if (corrupt) {
    file.writeAsStringSync('not a database ' * 100);
  } else {
    initializeDatabaseAtPath(file.path);
  }
  return file;
}

Future<void> _startApp(
  WidgetTester tester,
  File development, {
  void Function()? onStart,
}) => tester.pumpWidget(
  ProviderScope(
    overrides: [
      databaseDirectoryProvider.overrideWithValue(() async {
        onStart?.call();
        return development.parent.parent;
      }),
    ],
    child: const ActivityMonitorApp(),
  ),
);

/// The database opens in an isolate, which needs real time. The clock of the app
/// does not advance, so a failure that waits for a retry stays hidden.
Future<void> _pumpRealTime(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump();
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await _pumpRealTime(tester);
  }
  expect(finder, findsOneWidget);
}
