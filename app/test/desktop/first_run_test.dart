import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/local_profile.dart';
import 'package:app/ui/core/widgets/desktop_sidebar.dart';
import 'package:app/ui/core/widgets/living_mark.dart';
import 'package:app/ui/profile/widgets/welcome_plant.dart';

import 'first_run_app.dart';

final _plant = find.byType(WelcomePlant);
final _name = find.byKey(const ValueKey('profile-name'));

void main() {
  for (final pt in [false, true]) {
    testWidgets('a wide first run shows the welcome panel beside the form, '
        '${pt ? 'pt-BR' : 'en-US'}', (tester) async {
      await pumpFirstRun(tester, pt: pt);
      final title = find.text(
        pt ? 'Boas-vindas ao seu ritmo' : 'Welcome to your rhythm',
      );
      expect(title, findsOneWidget);
      expect(find.text('Activity Monitor'), findsOneWidget);
      expect(_plant, findsOneWidget);
      final form = tester.getRect(_name);
      expect(tester.getRect(_plant).right, lessThan(form.left));
      expect(tester.getRect(title).right, lessThan(form.left));
      expect(form.width, lessThanOrEqualTo(480));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('saving from the wide first run continues as before', (
    tester,
  ) async {
    final repo = await pumpFirstRun(tester);
    await tester.enterText(_name, 'Robin Ward');
    await tester.ensureVisible(find.text('Save and continue'));
    await tester.tap(find.text('Save and continue'));
    await tester.pumpAndSettle();
    expect(repo.saves, 1);
    expect(_plant, findsNothing);
    expect(find.byType(DesktopSidebar), findsOneWidget);
    expect(find.textContaining('Good morning'), findsOneWidget);
    expect(find.byType(LivingMark), findsOneWidget);
  });

  testWidgets('the wide first run chooses in segmented controls', (
    tester,
  ) async {
    final repo = await pumpFirstRun(tester);
    expect(find.byType(RadioListTile<ProfileAppearance>), findsNothing);
    expect(find.byType(RadioListTile<ProfileLanguage>), findsNothing);
    await tester.enterText(_name, 'Robin Ward');
    for (final choice in ['Dark', 'Português (Brasil)']) {
      await tester.ensureVisible(find.text(choice));
      await tester.tap(find.text(choice));
      await tester.pumpAndSettle();
    }
    expect(repo.saves, 0);
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(repo.profile!.appearance, ProfileAppearance.dark);
    expect(repo.profile!.language, ProfileLanguage.ptBr);
  });

  testWidgets('a compact first run has no welcome panel', (tester) async {
    await pumpFirstRun(tester, size: const Size(800, 1600));
    expect(_plant, findsNothing);
    expect(find.text('Welcome to your rhythm'), findsOneWidget);
    expect(
      find.byType(RadioListTile<ProfileAppearance>),
      findsNWidgets(ProfileAppearance.values.length),
    );
  });

  testWidgets('resizing the first run keeps the typed name', (tester) async {
    await pumpFirstRun(tester);
    await tester.enterText(_name, 'Robin Ward');
    for (final size in const [Size(800, 900), Size(1280, 720)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.text('Robin Ward'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
