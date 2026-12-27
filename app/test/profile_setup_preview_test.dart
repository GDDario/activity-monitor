import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/local_profile.dart';
import 'package:app/ui/profile/view_models/profile_view_model.dart';

import 'desktop/first_run_app.dart';
import 'helpers/fake_profile_repository.dart';

final _name = find.byKey(const ValueKey('profile-name'));

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(_name)).brightness;

Future<void> _choose(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  for (final (layout, size) in const [
    ('wide', Size(1280, 720)),
    ('compact', Size(400, 800)),
  ]) {
    testWidgets('a $layout first run shows the chosen appearance at once', (
      tester,
    ) async {
      final repo = await pumpFirstRun(tester, size: size);
      expect(_brightness(tester), Brightness.light);
      await _choose(tester, 'Dark');
      expect(_brightness(tester), Brightness.dark);
      await _choose(tester, 'Follow system');
      expect(_brightness(tester), Brightness.light);
      expect(repo.saves, 0);
    });

    testWidgets('a $layout first run shows the chosen language at once', (
      tester,
    ) async {
      final repo = await pumpFirstRun(tester, size: size);
      await tester.enterText(_name, 'Robin Ward');
      await _choose(tester, 'Português (Brasil)');
      expect(find.text('Boas-vindas ao seu ritmo'), findsOneWidget);
      expect(find.text('Welcome to your rhythm'), findsNothing);
      expect(find.text('Robin Ward'), findsOneWidget);
      await _choose(tester, 'English (United States)');
      expect(find.text('Welcome to your rhythm'), findsOneWidget);
      expect(repo.saves, 0);
    });
  }

  testWidgets('a failed first save keeps the previewed choices', (
    tester,
  ) async {
    final repo = await pumpFirstRun(tester);
    await tester.enterText(_name, 'Robin Ward');
    await _choose(tester, 'Dark');
    await _choose(tester, 'Português (Brasil)');
    repo.failure = ProfileFailure.storageUnavailable;
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(repo.saves, 1);
    expect(find.text('Boas-vindas ao seu ritmo'), findsOneWidget);
    expect(find.text('Robin Ward'), findsOneWidget);
    expect(_brightness(tester), Brightness.dark);
  });

  test('a preview never overrides a saved profile', () async {
    final session = ProfileSessionViewModel(
      load: () async => ProfileResult.success(exampleProfile()),
    );
    addTearDown(session.dispose);
    await session.load();
    session.preview(ProfileAppearance.dark, ProfileLanguage.ptBr);
    expect(session.state.appearance, ProfileAppearance.light);
    expect(session.state.language, ProfileLanguage.enUs);
  });
}
