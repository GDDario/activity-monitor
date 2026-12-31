import 'package:app/domain/models/task.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/ui/tasks/views/task_editor_sheet.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/tasks/view_models/task_editor_view_model.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/task_tracking.dart';
import 'package:app/ui/tracking/widgets/task_tracking_setup_panel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  for (final check in ['numbers', 'finish date', 'type menu', 'validation']) {
    testWidgets('compact setup $check', (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final type = TaskType(
        id: 'custom',
        name: 'Custom',
        icon: generalTaskType().icon,
        fields: [
          TrackingField(
            id: 'count',
            label: 'Count',
            kind: FieldKind.number,
            scope: FieldScope.setup,
            whole: true,
          ),
          TrackingField(
            id: 'length',
            label: 'Length',
            kind: FieldKind.number,
            scope: FieldScope.setup,
          ),
        ],
      );
      final date = LocalDate(2026, 12, 19);
      final model = TaskEditorViewModel(
        draft: TaskDraft.newTask(date: date, newId: () => 'a').copyWith(
          tracking: TrackingSetup(
            type: type,
            values: {'count': 12.0, 'length': 1.234},
            finishDate: date,
          ),
        ),
        newId: () => 'b',
        validate: (_) => {},
        save: (_) async => TaskError(
          TaskFailure.validation({'tracking.count': 'invalidSequence'}),
        ),
        loadTypes: () async => [type, generalTaskType()],
      );
      addTearDown(model.dispose);
      await model.refreshTypes();
      if (check == 'validation') {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: Scaffold(body: TaskEditorSheet(model: model)),
            ),
          ),
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Create task'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Pages must follow').hitTestable(),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextField>(find.widgetWithText(TextField, '12'))
              .focusNode!
              .hasFocus,
          isTrue,
        );
        return;
      }
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: TaskTrackingSetupPanel(model: model),
              ),
            ),
          ),
        ),
      );
      if (check == 'numbers') {
        expect(find.text('12'), findsOneWidget);
        expect(find.text('1.234'), findsOneWidget);
      } else if (check == 'finish date') {
        final clear = find.byIcon(Icons.close);
        expect(
          tester.getCenter(clear).dy,
          closeTo(tester.getCenter(find.byIcon(Icons.event_outlined)).dy, 1),
        );
        await tester.tap(clear);
        expect(model.state.draft.tracking.finishDate, isNull);
      } else {
        await tester.tap(find.text('Custom'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.check), findsOneWidget);
      }
    });
  }
}
