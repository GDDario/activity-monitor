import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:app/ui/core/theme/activity_theme.dart';

/// Pumps a button that opens one dialog over a window of [size].
Future<void> pumpOpener(
  WidgetTester tester,
  void Function(BuildContext context, WidgetRef ref) open, {
  Size size = const Size(1280, 720),
  double scale = 1,
  bool pt = false,
  bool dark = false,
  // Under a Router, like the application, which the system Back goes through.
  bool routed = false,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final home = Scaffold(
    body: Consumer(
      builder: (context, ref, _) => TextButton(
        onPressed: () => open(context, ref),
        child: const Text('open'),
      ),
    ),
  );
  final theme = dark ? ActivityTheme.dark() : ActivityTheme.light();
  final locale = Locale(pt ? 'pt' : 'en');
  const locales = [Locale('en'), Locale('pt')];
  const delegates = GlobalMaterialLocalizations.delegates;
  final router = routed
      ? GoRouter(
          routes: [GoRoute(path: '/', builder: (_, _) => home)],
        )
      : null;
  if (router != null) addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: overrides,
      child: router == null
          ? MaterialApp(
              theme: theme,
              locale: locale,
              supportedLocales: locales,
              localizationsDelegates: delegates,
              home: home,
            )
          : MaterialApp.router(
              theme: theme,
              locale: locale,
              supportedLocales: locales,
              localizationsDelegates: delegates,
              routerConfig: router,
            ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}
