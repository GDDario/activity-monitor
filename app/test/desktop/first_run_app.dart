import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/activity_monitor_app.dart';
import 'package:app/app/dependencies/profile_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';

import '../helpers/fake_profile_repository.dart';
import '../helpers/fake_task_repository.dart';

/// The application with no saved profile yet, following the device.
Future<FakeProfileRepository> pumpFirstRun(
  WidgetTester tester, {
  Size size = const Size(1280, 720),
  double scale = 1,
  bool pt = false,
  bool dark = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  tester.platformDispatcher.localesTestValue = [
    pt ? const Locale('pt', 'BR') : const Locale('en', 'US'),
  ];
  tester.platformDispatcher.platformBrightnessTestValue = dark
      ? Brightness.dark
      : Brightness.light;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  final repo = FakeProfileRepository(), tasks = FakeTaskRepository();
  addTearDown(repo.dispose);
  addTearDown(tasks.dispose);
  addTearDown(() => tester.pumpWidget(const SizedBox()));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWith((ref) async => repo),
        taskRepositoryProvider.overrideWith((ref) async => tasks),
        taskClockProvider.overrideWithValue(() => DateTime(2026, 11, 18, 9)),
      ],
      child: const ActivityMonitorApp(),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}
