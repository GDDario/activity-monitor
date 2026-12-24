import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'helpers/profile_ready.dart';

import 'package:app/app/activity_monitor_app.dart';
import 'package:app/app/runtime_profile.dart';
import 'package:app/app/dependencies/app_dependencies.dart';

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

  testWidgets('calendar shows unavailable when startup initialization fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...profileReadyOverrides(),
          databaseInitializationProvider.overrideWith(
            (ref) async => throw StateError('private database detail'),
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
