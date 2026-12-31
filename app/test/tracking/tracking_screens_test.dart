import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/data/repositories/tracking_repository.dart';
import 'package:app/data/services/tracking_database.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/tracking_metrics.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/time_segment.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/tracking/view_models/log_editor_model.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';
import 'package:app/ui/tracking/views/activity_log_view.dart';
import 'package:app/ui/tracking/views/task_tracking_view.dart';
import 'package:app/ui/tracking/views/type_manager_view.dart';

import '../helpers/timer_controls.dart';

class _Repository extends TrackingRepository {
  _Repository() : super(const TrackingDatabase('unused'));
  final saved = <ActivityLog>[];
  @override
  Future<void> saveLog(
    ActivityLog log, {
    required int taskRevision,
    int? expected,
    required DateTime now,
  }) async => saved.add(log);
}

/// The app fonts make the layout and the review images realistic.
Future<void> _loadAppFonts() async {
  var directory = File(Platform.resolvedExecutable).parent;
  final files = <String, File>{
    'Manrope': File('assets/fonts/Manrope.ttf'),
    'Newsreader': File('assets/fonts/Newsreader.ttf'),
    'Roboto': File('assets/fonts/Manrope.ttf'),
  };
  for (var i = 0; i < 6; i++, directory = directory.parent) {
    final icons = File(
      '${directory.path}/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      files['MaterialIcons'] = icons;
      break;
    }
  }
  for (final MapEntry(key: family, value: file) in files.entries) {
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

const _delegates = GlobalMaterialLocalizations.delegates;

void main() {
  setUpAll(() async {
    var directory = File(Platform.resolvedExecutable).parent;
    for (var i = 0; i < 6; i++) {
      final icons = File(
        '${directory.path}/material_fonts/MaterialIcons-Regular.otf',
      );
      if (await icons.exists()) {
        await (FontLoader('MaterialIcons')..addFont(
              icons.readAsBytes().then((b) => ByteData.sublistView(b)),
            ))
            .load();
        break;
      }
      directory = directory.parent;
    }

    // Use available local fonts for review images; assertions do not require them.
    final sans = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
    final serif = File(
      '/usr/share/fonts/opentype/urw-base35/NimbusRoman-Regular.otf',
    );
    for (final entry in [
      ('Roboto', sans),
      ('Ahem', sans),
      ('Georgia', serif),
    ]) {
      if (await entry.$2.exists()) {
        final loader = FontLoader(
          entry.$1,
        )..addFont(entry.$2.readAsBytes().then((b) => ByteData.sublistView(b)));
        await loader.load();
      }
    }
  });
  for (final width in [390.0, 1000.0]) {
    for (final pt in [false, true]) {
      testWidgets(
        'task metrics and logs render at width $width Portuguese=$pt',
        (tester) async {
          tester.view.physicalSize = Size(width, 844);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetViewInsets);
          addTearDown(tester.view.resetDevicePixelRatio);
          final book = builtinTaskTypes().firstWhere((t) => t.icon == 'book');
          final repo = _Repository();
          addTearDown(repo.dispose);
          final model = TrackingViewModel(
            repo,
            newId: () => 'new',
            clock: () => DateTime(2026, 11, 19, 12),
          );
          addTearDown(model.dispose);
          model.detail = TrackingDetail(
            id: 'book',
            title: 'Read Dune',
            revision: 0,
            setup: TrackingSetup(
              type: book,
              values: {'totalPages': 300, 'startingPage': 40},
              finishDate: LocalDate(2026, 12, 9),
            ),
            logs: [
              ActivityLog(
                id: 'log',
                taskId: 'book',
                recordedAt: DateTime(2026, 11, 18, 10),
                type: book,
                values: {'currentPage': 60, 'sessionNotes': 'A quiet morning'},
              ),
            ],
          );
          final key = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: ActivityTheme.light(),
              locale: Locale(pt ? 'pt' : 'en', pt ? 'BR' : 'US'),
              supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
              localizationsDelegates: _delegates,
              builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c)
                    .copyWith(textScaler: TextScaler.linear(pt ? 2 : 1)),
                child: child!,
              ),
              home: RepaintBoundary(
                key: key,
                child: TaskTrackingView(model: model),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            find.text(pt ? 'Registrar progresso' : 'Record progress'),
            findsOneWidget,
          );
          expect(find.text('60 / 300'), findsOneWidget);
          if (!pt) {
            await tester.runAsync(() async {
              final boundary =
                  key.currentContext!.findRenderObject()
                      as RenderRepaintBoundary;
              final image = await boundary.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              await File(
                '../.scratches/custom-fields-detail-${width.toInt()}.png',
              ).writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.tap(
            find.text(pt ? 'Registrar progresso' : 'Record progress'),
          );
          await tester.pumpAndSettle();
          expect(
            find.text(pt ? 'Página atual *' : 'Current page *'),
            findsOneWidget,
          );
          tester.view.viewInsets = const FakeViewPadding(bottom: 340);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          tester.view.resetViewInsets();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        },
      );
    }
  }
  for (final pt in [false, true]) {
    testWidgets('task details offer no timer control Portuguese=$pt', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final study = builtinTaskTypes().firstWhere((t) => t.icon == 'study');
      final repo = _Repository();
      addTearDown(repo.dispose);
      final model = TrackingViewModel(
        repo,
        newId: () => 'new',
        clock: () => DateTime(2026, 11, 19, 12),
      );
      addTearDown(model.dispose);
      model.detail = TrackingDetail(
        id: 'study',
        title: 'Algebra',
        revision: 0,
        setup: TrackingSetup(type: study),
        logs: [],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ActivityTheme.light(),
          locale: Locale(pt ? 'pt' : 'en', pt ? 'BR' : 'US'),
          supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
          localizationsDelegates: _delegates,
          home: TaskTrackingView(model: model),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(pt ? 'Registrar progresso' : 'Record progress'),
        findsOneWidget,
      );
      expectNoTimerControl();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets(
    'type manager separates available and hidden types at large text',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = _Repository();
      addTearDown(repo.dispose);
      final model =
          TrackingViewModel(repo, newId: () => 'new', clock: DateTime.now)
            ..types = [
              generalTaskType(),
              TaskType(id: 'custom', name: 'Weekend reading', icon: 'book'),
              builtinTaskTypes()
                  .firstWhere((t) => t.icon == 'study')
                  .copyWith(hidden: true),
            ];
      addTearDown(model.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ActivityTheme.dark(),
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: _delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: TypeManagerView(model: model),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Personalizados (1)'), findsOneWidget);
      expect(find.text('Padrão (1)'), findsOneWidget);
      expect(find.text('Ocultos (1)'), findsOneWidget);
      expect(find.text('Mostrar'), findsOneWidget);
      expect(find.text('Editar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('type manager renders immutable defaults and custom creation', (
    tester,
  ) async {
    final repo = _Repository();
    addTearDown(repo.dispose);
    final model = TrackingViewModel(
      repo,
      newId: () => 'new',
      clock: DateTime.now,
    )..types = builtinTaskTypes();
    addTearDown(model.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ActivityTheme.light(),
        home: TypeManagerView(model: model),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create type'), findsOneWidget);
    expect(find.byTooltip('Edit'), findsNothing);
    await tester.tap(find.text('Create type'));
    await tester.pumpAndSettle();
    expect(find.text('Add field'), findsOneWidget);
    await tester.tap(find.text('Add field'));
    await tester.pumpAndSettle();
    expect(find.text('Field type'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
  test('a custom duration without a unit is measured in seconds', () {
    TrackingField field(FieldKind kind, [String unit = '']) => TrackingField(
      id: 'practice',
      label: 'Practice',
      kind: kind,
      scope: FieldScope.log,
      unit: unit,
    );
    expect(field(FieldKind.duration).measuredUnit, 'seconds');
    expect(field(FieldKind.duration, 'min').measuredUnit, 'min');
    expect(field(FieldKind.number).measuredUnit, isEmpty);

    final type = TaskType(
      id: 'guitar',
      name: 'Guitar',
      icon: 'music',
      fields: [field(FieldKind.duration)],
    );
    expect(trackingMetricName(type, type.fields.single).unit, 'seconds');
  });
  testWidgets('saving an incomplete type or field marks what is missing', (
    tester,
  ) async {
    final repo = _Repository();
    addTearDown(repo.dispose);
    final model = TrackingViewModel(
      repo,
      newId: () => 'new',
      clock: DateTime.now,
    )..types = builtinTaskTypes();
    addTearDown(model.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: ActivityTheme.light(),
        home: TypeManagerView(model: model),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required.'), findsOneWidget);
    await tester.tap(find.text('Add field'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    expect(find.text('This field is required.').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  group('log editor view', () {
    setUpAll(_loadAppFonts);
    final boundary = GlobalKey();
    final now = DateTime(2026, 11, 20, 18, 0, 30);
    DateTime at(int hour, [int minute = 0]) =>
        DateTime(2026, 11, 20, hour, minute);
    TimeSegment segment(DateTime start, DateTime end) =>
        TimeSegment(start, end);
    final study = builtinTaskTypes().singleWhere((t) => t.name == 'Study');
    LogEditorModel editor(TrackingViewModel owner, [ActivityLog? original]) {
      final model = LogEditorModel(owner, original: original);
      addTearDown(model.dispose);
      return model;
    }

    Future<(LogEditorModel, _Repository)> show(
      WidgetTester tester, {
      bool pt = false,
      bool compact = true,
      TaskType? type,
      List<TimeSegment> stored = const [],
      num storedDuration = 1800,
    }) async {
      tester.view.physicalSize = compact
          ? const Size(320, 640)
          : const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      type ??= study;
      final repository = _Repository();
      addTearDown(repository.dispose);
      final owner = TrackingViewModel(
        repository,
        newId: () => 'new',
        clock: () => now,
      );
      addTearDown(owner.dispose);
      owner.detail = TrackingDetail(
        id: 'task',
        title: 'Algebra',
        revision: 0,
        setup: TrackingSetup(type: type),
        logs: const [],
      );
      final model = editor(
        owner,
        stored.isEmpty
            ? null
            : ActivityLog(
                id: 'old',
                taskId: 'task',
                recordedAt: stored.first.start,
                type: type,
                values: {'duration': storedDuration},
                segments: stored,
              ),
      );
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            theme: ActivityTheme.light(),
            locale: Locale(pt ? 'pt' : 'en', pt ? 'BR' : 'US'),
            supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
            localizationsDelegates: _delegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(compact ? 2 : 1)),
              child: child!,
            ),
            home: ActivityLogView(model: model),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return (model, repository);
    }

    Future<void> capture(WidgetTester tester, String name) =>
        tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary;
          final image = await render.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await Directory('../.scratches/task9').create(recursive: true);
          await File('../.scratches/task9/$name.png')
              .writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });

    Finder durationInput() => find.byType(TextFormField).first;

    testWidgets(
      'duration display truncates while unchanged save preserves precision',
      (tester) async {
        final (model, repository) = await show(
          tester,
          compact: false,
          stored: [segment(at(14), at(15))],
          storedDuration: 1800.75,
        );
        expect(
          tester.widget<TextFormField>(durationInput()).initialValue,
          '1800',
        );
        expect(await model.save(), isTrue);
        expect(repository.saved.single.values['duration'], 1800.75);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    Future<void> reveal(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
    }

    for (final pt in [false, true]) {
      final locale = pt ? 'pt' : 'en';
      testWidgets('time fields and errors fit 320 px doubled text $locale', (
        tester,
      ) async {
        final (model, repository) = await show(tester, pt: pt);
        String tr(String en, String br) => pt ? br : en;
        final exceeds = find.text(
          tr(
            'The duration cannot be longer than the recorded time.',
            'A duração não pode ser maior que o tempo registrado.',
          ),
        );
        final order = find.text(
          tr(
            'The finish must be after the start.',
            'O término deve ser depois do início.',
          ),
        );
        final future = find.text(
          tr(
            'The session cannot end in the future. '
                'Choose an earlier time or a shorter duration.',
            'A atividade não pode terminar no futuro. '
                'Escolha um horário anterior ou uma duração menor.',
          ),
        );
        expect(
          find.text(tr('Start date and time', 'Data e hora de início')),
          findsOneWidget,
        );
        expect(
          find.text(tr('Add finish time', 'Adicionar término')),
          findsOneWidget,
        );
        await capture(tester, 'new-$locale');

        model
          ..changeDate(at(14))
          ..changeFinish(at(15));
        await tester.pumpAndSettle();
        expect(
          find.text(tr('Finish (optional)', 'Término (opcional)')),
          findsOneWidget,
        );
        expect(
          find.byTooltip(tr('Remove finish', 'Remover término')),
          findsOneWidget,
        );
        expect(find.text('3600'), findsOneWidget);
        await capture(tester, 'finish-$locale');
        final input = tester
            .state<EditableTextState>(find.byType(EditableText).first)
            .renderEditable;
        expect(
          input.getMaxIntrinsicWidth(double.infinity),
          lessThanOrEqualTo(input.size.width),
          reason: 'the unit must not clip the duration',
        );

        await reveal(tester, durationInput());
        await tester.enterText(durationInput(), '4200');
        await tester.pumpAndSettle();
        expect(exceeds, findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(exceeds).didExceedMaxLines,
          isFalse,
        );
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
        expect(repository.saved, isEmpty);
        await reveal(tester, exceeds);
        await capture(tester, 'exceeds-$locale');

        model.changeFinish(at(13));
        await tester.pumpAndSettle();
        await reveal(tester, order);
        await capture(tester, 'order-$locale');

        model
          ..changeFinish(null)
          ..changeDate(at(17, 30));
        await tester.pumpAndSettle();
        await reveal(tester, future);
        await capture(tester, 'future-$locale');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    testWidgets('saving brings an off-screen time error into view', (
      tester,
    ) async {
      final (model, repository) = await show(tester);
      // A start picked 30 minutes ago, so an hour ends in the future.
      model.changeDate(model.recordedAt.subtract(const Duration(minutes: 30)));
      await reveal(tester, durationInput());
      await tester.enterText(durationInput(), '3600');
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -2000),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();

      final error = find.textContaining('cannot end in the future');
      final view = tester.getRect(find.byType(SingleChildScrollView));
      expect(view.overlaps(tester.getRect(error)), isTrue);
      expect(repository.saved, isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a finish is added and removed with the pickers', (
      tester,
    ) async {
      final (model, _) = await show(tester, compact: false);

      await tester.tap(find.text('Add finish time'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(model.finish, model.recordedAt);
      expect(find.text('The finish must be after the start.'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove finish'));
      await tester.pumpAndSettle();
      expect(model.finish, isNull);
      expect(find.text('Add finish time'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('a finish moved past today can still be corrected', (
      tester,
    ) async {
      final (model, _) = await show(
        tester,
        compact: false,
        stored: [segment(at(14), at(15))],
      );
      model.changeDate(at(23, 30));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.event_available_outlined));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    for (final pt in [false, true]) {
      final locale = pt ? 'pt' : 'en';
      testWidgets('a type without Duration shows only the start $locale', (
        tester,
      ) async {
        await show(tester, pt: pt, type: generalTaskType());

        expect(
          find.text(pt ? 'Data e hora da atividade' : 'Session date and time'),
          findsOneWidget,
        );
        expect(
          find.text(pt ? 'Adicionar término' : 'Add finish time'),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });

      testWidgets('several periods are explained, not editable $locale', (
        tester,
      ) async {
        await show(
          tester,
          pt: pt,
          stored: [segment(at(9), at(10)), segment(at(11), at(12))],
        );

        final note = find.textContaining(
          pt ? 'Registrada em 2 períodos' : 'Recorded in 2 periods',
        );
        expect(note, findsOneWidget);
        expect(
          find.text(pt ? 'Adicionar término' : 'Add finish time'),
          findsNothing,
        );
        await reveal(tester, note);
        await capture(tester, 'periods-$locale');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  });

  testWidgets('compact details read durations in hours and minutes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final study = builtinTaskTypes().firstWhere((t) => t.icon == 'study');
    final duration = study.fields.firstWhere(
      (f) => f.kind == FieldKind.duration,
    );
    final repo = _Repository();
    addTearDown(repo.dispose);
    final model = TrackingViewModel(
      repo,
      newId: () => 'new',
      clock: () => DateTime(2026, 11, 19, 12),
    );
    addTearDown(model.dispose);
    model.detail = TrackingDetail(
      id: 'study',
      title: 'Study Dart',
      revision: 0,
      setup: TrackingSetup(type: study, values: const {}),
      logs: [
        ActivityLog(
          id: 'log',
          taskId: 'study',
          recordedAt: DateTime(2026, 11, 18, 10),
          type: study,
          values: {duration.id: 120.04},
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ActivityTheme.light(),
        home: TaskTrackingView(model: model),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Duration: 2 min'), findsOneWidget);
    expect(find.text('2 min'), findsWidgets);
    expect(find.textContaining('120'), findsNothing);
  });
}
