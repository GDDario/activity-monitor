import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';

import 'helpers/profile_ready.dart';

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
        for (final destination in AppDestination.values) {
          await tester.tap(menu);
          await tester.pumpAndSettle();
          final drawer = find.byType(NavigationDrawer);
          expect(drawer, findsOneWidget);
          expect(
            find.descendant(
              of: drawer,
              matching: find.byType(NavigationDrawerDestination),
            ),
            findsNWidgets(4),
          );
          final label = pt
              ? switch (destination) {
                  AppDestination.today => 'Hoje',
                  AppDestination.people => 'Pessoas',
                  AppDestination.calendar => 'Calendário',
                  AppDestination.profile => 'Perfil',
                }
              : destination.label;
          await tester.tap(
            find.descendant(of: drawer, matching: find.text(label)),
          );
          await tester.pumpAndSettle();
          expect(
            router.routeInformationProvider.value.uri.path,
            destination.path,
          );
          expect(find.byType(NavigationDrawer), findsNothing);
          if (width < 840) {
            final bottom = find.byType(BottomAppBar);
            expect(bottom, findsOneWidget);
            expect(
              find.descendant(
                of: bottom,
                matching: find.text(pt ? 'Pessoas' : 'People'),
              ),
              findsNothing,
            );
            expect(
              find.descendant(
                of: bottom,
                matching: find.text(pt ? 'Perfil' : 'Profile'),
              ),
              findsNothing,
            );
            final selected = tester
                .widgetList<Semantics>(
                  find.descendant(of: bottom, matching: find.byType(Semantics)),
                )
                .where((s) => s.properties.selected == true);
            expect(
              selected.length,
              destination == AppDestination.today ||
                      destination == AppDestination.calendar
                  ? 1
                  : 0,
            );
          }
          await tester.tap(menu);
          await tester.pumpAndSettle();
          expect(
            tester.widget<NavigationDrawer>(drawer).selectedIndex,
            destination.index,
          );
          await tester.tapAt(Offset(width - 8, 500));
          await tester.pumpAndSettle();
          expect(
            router.routeInformationProvider.value.uri.path,
            destination.path,
          );
          expect(find.byType(NavigationDrawer), findsNothing);
          expect(tester.takeException(), isNull);
        }
        if (width < 840) {
          for (final (label, path) in [
            (pt ? 'Calendário' : 'Calendar', '/calendar'),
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
        if (width >= 840) expect(find.byType(NavigationRail), findsOneWidget);
      });
    }
  }
}
