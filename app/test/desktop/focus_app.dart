import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/task.dart';
import 'package:app/domain/value_objects/subtask_id.dart';
import 'package:app/domain/value_objects/subtask_title.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/core/theme/wide_theme.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';
import 'package:app/ui/focus/views/focus_view.dart';

import '../helpers/fake_focus_store.dart';
import '../helpers/home_fixture.dart';

const focusNotes = 'Look back first, then choose three things that matter.';

TaskAggregate _planning() {
  final base = homeTask('plan', title: 'Plan the week', notes: focusNotes);
  return TaskAggregate(
    task: Task(
      id: base.task.id,
      title: base.task.title,
      notes: focusNotes,
      schedule: base.task.schedule,
      subtasks: [
        TaskSubtask(
          id: SubtaskId('review'),
          title: SubtaskTitle('Review last week'),
          position: 0,
        ),
      ],
    ),
    occurrence: base.occurrence,
  );
}

/// The focus screen over a session with notes and a step, or for a task alone.
class FocusApp {
  var now = DateTime.utc(2026, 12, 3, 12);
  var recorded = 0;
  late final harness = FocusHarness(FakeFocusStore(), () => now);
  late final FocusViewModel model = harness.model();

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1280, 720),
    double scale = 1,
    bool pt = false,
    bool dark = false,
    bool taskOnly = false,
    bool start = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(model.dispose);
    if (start) {
      if (taskOnly) {
        harness.titles['plan'] = 'Plan the week';
        await model.beginTask('plan', 'Plan the week');
      } else {
        harness.add(_planning());
        await model.begin(harness.task('plan'));
      }
    }
    await tester.pumpWidget(
      MaterialApp(
        locale: pt ? const Locale('pt', 'BR') : const Locale('en', 'US'),
        supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (_, child) => WideTheme(child: child!),
        theme: dark ? ActivityTheme.dark() : ActivityTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (route) => FocusView(
                  model: model,
                  onRecord: () {
                    recorded++;
                    showDialog<void>(
                      context: route,
                      builder: (_) => const Dialog(child: TextField()),
                    );
                  },
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }
}
