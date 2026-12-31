import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/domain/models/calendar_data.dart';

import 'helpers/profile_ready.dart';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toastification/toastification.dart';

import 'package:app/app/activity_monitor_app.dart';
import 'package:app/app/dependencies/people_repository_dependencies.dart';
import 'package:app/domain/models/person.dart';

import 'helpers/fake_people_repository.dart';

import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';

/// Today keeps a loading indicator here, so only the drawer motion is pumped.
Future<void> openDrawer(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Open menu'));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('shows the daily activity overview', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: profileReadyOverrides(),
        child: const ActivityMonitorApp(),
      ),
    );

    expect(
      find.textContaining(RegExp('Good (morning|afternoon|evening)')),
      findsOneWidget,
    );
    expect(find.byTooltip('Create task'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(
      Localizations.localeOf(tester.element(find.byType(Scaffold))),
      const Locale('en', 'US'),
    );
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.supportedLocales, contains(const Locale('pt', 'BR')));
    expect(find.byType(ToastificationWrapper), findsOneWidget);
  });

  testWidgets('uses a navigation rail in a wide window', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ProviderScope(
        overrides: profileReadyOverrides(),
        child: const ActivityMonitorApp(),
      ),
    );

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(BottomAppBar), findsNothing);
  });

  testWidgets('opens the People base screen from primary navigation', (
    WidgetTester tester,
  ) async {
    final people = FakePeopleRepository(PeopleSnapshot());
    addTearDown(people.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...profileReadyOverrides(),
          peopleRepositoryProvider.overrideWith((ref) async => people),
        ],
        child: const ActivityMonitorApp(),
      ),
    );

    await openDrawer(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationDrawer),
        matching: find.text('People'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('People'), findsWidgets);
    expect(find.text('New Person'), findsOneWidget);
  });

  testWidgets('uses the shared title area on the Calendar base screen', (
    WidgetTester tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...profileReadyOverrides(),
          calendarDataProvider.overrideWith(
            (_) async => const CalendarData([], []),
          ),
        ],
        child: const ActivityMonitorApp(),
      ),
    );

    await tester.tap(
      find.descendant(
        of: find.byType(BottomAppBar),
        matching: find.text('Calendar'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Calendar'), findsWidgets);
    expect(find.byTooltip('Open notifications'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Open profile for Robin Ward'),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('opens the Profile base screen from primary navigation', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: profileReadyOverrides(),
        child: const ActivityMonitorApp(),
      ),
    );

    await openDrawer(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationDrawer),
        matching: find.text('Profile'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('profile-name')), findsOneWidget);
  });

  testWidgets('opens Profile when the user avatar is tapped', (
    WidgetTester tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        overrides: profileReadyOverrides(),
        child: const ActivityMonitorApp(),
      ),
    );

    await tester.tap(find.bySemanticsLabel('Open profile for Robin Ward'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('profile-name')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('uses Today content insets on base destinations', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: profileReadyOverrides(),
        child: const ActivityMonitorApp(),
      ),
    );

    await openDrawer(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationDrawer),
        matching: find.text('Profile'),
      ),
    );
    await tester.pumpAndSettle();

    final content = tester.widget<ListView>(find.byType(ListView));
    expect(content.padding, const EdgeInsets.fromLTRB(16, 24, 16, 112));
  });

  testWidgets('uses high-contrast colors for the selected filter', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: profileReadyOverrides(),
        child: const ActivityMonitorApp(),
      ),
    );

    final selectedFilter = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'All activities'),
    );

    expect(selectedFilter.selectedColor, const Color(0xFF15422E));
    expect(selectedFilter.labelStyle?.color, Colors.white);
  });
  testWidgets('enlarged compact title uses the full content width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ActivityTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: ScreenTitleBar(
                title: 'Calendar',
                phrase: 'A gentler view ahead',
              ),
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.text('Calendar')).width,
      greaterThanOrEqualTo(280),
    );
    expect(tester.takeException(), isNull);
  });
}
