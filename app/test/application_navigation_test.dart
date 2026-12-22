import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/app/activity_monitor_app.dart';
import 'package:app/app/dependencies/app_dependencies.dart';
import 'package:app/app/dependencies/goal_dependencies.dart';
import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/app/profile_route_policy.dart';
import 'package:app/domain/models/local_profile.dart';
import 'package:app/ui/profile/view_models/profile_view_model.dart';

import 'helpers/fake_goal_sources.dart';
import 'helpers/fake_profile_repository.dart';
import 'helpers/profile_ready.dart';

/// Drawer and rail order, as (English, Portuguese, path).
const _destinations = [
  ('Today', 'Hoje', '/'),
  ('People', 'Pessoas', '/people'),
  ('Calendar', 'Calendário', '/calendar'),
  ('Progress', 'Progresso', '/progress'),
  ('Profile', 'Perfil', '/profile'),
];
const _bottomPaths = ['/', '/calendar', '/progress'];

List<String> _labels(bool pt, Iterable<String> paths) => [
  for (final path in paths)
    for (final (en, br, p) in _destinations)
      if (p == path) pt ? br : en,
];

List<String?> _textsIn(WidgetTester tester, Finder container) => tester
    .widgetList<Text>(
      find.descendant(of: container, matching: find.byType(Text)),
    )
    .map((text) => text.data)
    .toList();

void main() {
  for (final width in [320.0, 1200.0]) {
    for (final pt in [false, true]) {
      testWidgets('drawer navigation at $width Portuguese=$pt', (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final router = GoRouter(
          routes: [
            for (final destination in AppDestination.values)
              GoRoute(
                path: destination.path,
                builder: (context, state) => ApplicationShell(
                  destination: destination,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ScreenTitleBar(
                      title: destination.localizedLabel(context),
                      phrase: 'Your day',
                    ),
                  ),
                ),
              ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: profileReadyOverrides(),
            child: MaterialApp.router(
              routerConfig: router,
              theme: ActivityTheme.light(),
              locale: Locale(pt ? 'pt' : 'en'),
              supportedLocales: const [Locale('en'), Locale('pt')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(2)),
                child: child!,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final menu = find.byTooltip(pt ? 'Abrir menu' : 'Open menu');
        final drawer = find.byType(NavigationDrawer);
        for (final (index, (en, br, path)) in _destinations.indexed) {
          await tester.tap(menu);
          await tester.pumpAndSettle();
          expect(drawer, findsOneWidget);
          expect(
            find.descendant(
              of: drawer,
              matching: find.byType(NavigationDrawerDestination),
            ),
            findsNWidgets(_destinations.length),
          );
          final label = pt ? br : en;
          await tester.scrollUntilVisible(
            find.descendant(of: drawer, matching: find.text(label)),
            100,
            scrollable: find
                .descendant(of: drawer, matching: find.byType(Scrollable))
                .first,
          );
          await tester.tap(
            find.descendant(of: drawer, matching: find.text(label)),
          );
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, path);
          expect(find.byType(NavigationDrawer), findsNothing);
          if (width < 840) {
            final bottom = find.byType(BottomAppBar);
            expect(bottom, findsOneWidget);
            expect(_textsIn(tester, bottom), _labels(pt, _bottomPaths));
            final selected = tester
                .widgetList<Semantics>(
                  find.descendant(of: bottom, matching: find.byType(Semantics)),
                )
                .where((s) => s.properties.selected == true);
            expect(selected.length, _bottomPaths.contains(path) ? 1 : 0);
          }
          await tester.tap(menu);
          await tester.pumpAndSettle();
          expect(tester.widget<NavigationDrawer>(drawer).selectedIndex, index);
          await tester.tapAt(Offset(width - 8, 500));
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, path);
          expect(find.byType(NavigationDrawer), findsNothing);
          expect(tester.takeException(), isNull);
        }
        if (width < 840) {
          for (final (label, path) in [
            (pt ? 'Calendário' : 'Calendar', '/calendar'),
            (pt ? 'Progresso' : 'Progress', '/progress'),
            (pt ? 'Hoje' : 'Today', '/'),
          ]) {
            await tester.tap(
              find.descendant(
                of: find.byType(BottomAppBar),
                matching: find.text(label),
              ),
            );
            await tester.pumpAndSettle();
            expect(router.routeInformationProvider.value.uri.path, path);
          }
        }
        if (width >= 840) {
          final rail = find.byType(NavigationRail);
          expect(rail, findsOneWidget);
          expect(
            _textsIn(tester, rail),
            _labels(pt, _destinations.map((d) => d.$3)),
          );
          await tester.tap(
            find.descendant(
              of: rail,
              matching: find.text(pt ? 'Progresso' : 'Progress'),
            ),
          );
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, '/progress');
        }
      });
    }
  }
  for (final pt in [false, true]) {
    for (final dark in [false, true]) {
      testWidgets(
        'the app opens the Progress destination at 320 Portuguese=$pt '
        'dark=$dark',
        (tester) async {
          tester.view.physicalSize = const Size(320, 640);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final profile = LocalProfile(
            id: 'profile',
            name: ProfileName('Robin Ward'),
            appearance: dark ? ProfileAppearance.dark : ProfileAppearance.light,
            language: pt ? ProfileLanguage.ptBr : ProfileLanguage.enUs,
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                goalCalculatorProvider.overrideWithValue(calculateInline),
                ...profileReadyOverrides(profile),
                goalRepositoryProvider.overrideWith((ref) async => FakeGoals()),
                trackingRepositoryProvider.overrideWith(
                  (ref) async => FakeLogs(),
                ),
                taskRepositoryProvider.overrideWith(
                  (ref) async => FakeCompletions(),
                ),
              ],
              child: const ActivityMonitorApp(),
            ),
          );
          await tester.pump();
          final bar = find.byType(BottomAppBar);
          final labels = [
            for (final label in _labels(pt, _bottomPaths))
              tester.getRect(
                find.descendant(of: bar, matching: find.text(label)),
              ),
          ];
          for (var i = 1; i < labels.length; i++) {
            expect(
              labels[i].left - labels[i - 1].right,
              greaterThanOrEqualTo(8),
              reason: 'neighbouring labels must stay visually separate',
            );
          }
          await tester.tap(
            find.descendant(
              of: find.byType(BottomAppBar),
              matching: find.text(pt ? 'Progresso' : 'Progress'),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          final container = ProviderScope.containerOf(
            tester.element(find.byType(ActivityMonitorApp)),
          );
          expect(
            container
                .read(appRouterProvider)
                .routeInformationProvider
                .value
                .uri
                .path,
            '/progress',
          );
          expect(
            find.text(
              pt ? 'Seu ritmo ao longo do tempo' : 'Your rhythm over time',
            ),
            findsOneWidget,
          );
          final invitation = find.text(
            pt ? 'Crie sua primeira meta' : 'Set your first goal',
          );
          await tester.scrollUntilVisible(
            invitation,
            100,
            scrollable: find.byType(Scrollable).first,
          );
          expect(invitation, findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  for (final scale in [1.0, 2.0]) {
    testWidgets(
      'a short wide window reaches every rail entry at scale $scale',
      (tester) async {
        tester.view.physicalSize = const Size(900, 360);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final router = GoRouter(
          routes: [
            for (final destination in AppDestination.values)
              GoRoute(
                path: destination.path,
                builder: (context, state) => ApplicationShell(
                  destination: destination,
                  child: const SizedBox(),
                ),
              ),
          ],
        );
        addTearDown(router.dispose);
        await tester.pumpWidget(
          ProviderScope(
            overrides: profileReadyOverrides(),
            child: MaterialApp.router(
              routerConfig: router,
              theme: ActivityTheme.light(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final rail = find.byType(NavigationRail);
        for (final (label, _, path) in _destinations.reversed) {
          final entry = find.descendant(of: rail, matching: find.text(label));
          await tester.ensureVisible(entry);
          await tester.pumpAndSettle();
          await tester.tap(entry);
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, path);
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
  test('setup keeps a requested Progress destination', () {
    final policy = ProfileRoutePolicy();
    expect(
      policy.redirect(const ProfileSessionState(), '/progress'),
      '/profile',
    );
    expect(
      policy.redirect(
        ProfileSessionState(
          status: ProfileStatus.ready,
          profile: exampleProfile(),
        ),
        '/profile',
      ),
      '/progress',
    );
  });
}
