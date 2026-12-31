import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/local_profile.dart';

import '../helpers/fake_profile_repository.dart';
import 'wide_app.dart';

final _name = find.byKey(const ValueKey('profile-name'));
final _appearance = find.byKey(const ValueKey('appearance-toggle'));
final _language = find.byKey(const ValueKey('language-toggle'));

Future<(WideApp, FakeProfileRepository)> _open(
  WidgetTester tester, {
  Size size = const Size(1280, 720),
  double scale = 1,
  bool pt = false,
}) async {
  final repo = FakeProfileRepository(
    profile: LocalProfile(
      id: 'profile',
      name: ProfileName('Robin Ward'),
      appearance: ProfileAppearance.light,
      language: pt ? ProfileLanguage.ptBr : ProfileLanguage.enUs,
    ),
  );
  addTearDown(repo.dispose);
  final app = WideApp()..profiles = repo;
  addTearDown(() => tester.pumpWidget(const SizedBox()));
  await app.pump(tester, size: size, scale: scale);
  await app.go(tester, '/profile');
  return (app, repo);
}

void main() {
  for (final pt in [false, true]) {
    testWidgets('each setting is explained beside its control, '
        '${pt ? 'pt-BR' : 'en-US'}', (tester) async {
      await _open(tester, size: const Size(1920, 1080), pt: pt);
      for (final (heading, explanation, control) in [
        (
          pt ? 'Sua identidade' : 'Your identity',
          pt
              ? 'Tudo fica neste dispositivo.'
              : 'Everything stays on this device.',
          _name,
        ),
        (
          pt ? 'Aparência' : 'Appearance',
          pt
              ? 'Como o aplicativo aparece neste computador.'
              : 'How the app looks on this computer.',
          _appearance,
        ),
        (
          pt ? 'Idioma' : 'Language',
          pt
              ? 'Usado em textos, datas e números.'
              : 'Used for labels, dates and numbers.',
          _language,
        ),
      ]) {
        final title = tester.getRect(find.text(heading));
        final note = tester.getRect(find.text(explanation));
        final field = tester.getRect(control);
        expect(title.right, lessThan(field.left));
        expect(note.right, lessThan(field.left));
        expect(note.top, greaterThanOrEqualTo(title.bottom));
        // Within 960 px from the sidebar.
        expect(field.right, lessThanOrEqualTo(232 + 960));
      }
      expect(find.byType(ChoiceChip), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('appearance and language are single choices that save at once', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final (_, repo) = await _open(tester);
    SemanticsNode node(String label) =>
        tester.getSemantics(find.text(label).last);
    expect(
      node('Light'),
      isSemantics(isSelected: true, isInMutuallyExclusiveGroup: true),
    );
    expect(
      node('Dark'),
      isSemantics(isSelected: false, isInMutuallyExclusiveGroup: true),
    );

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(repo.profile!.appearance, ProfileAppearance.dark);
    expect(node('Dark'), isSemantics(isSelected: true));
    expect(find.text('Profile saved'), findsOneWidget);

    await tester.tap(find.text('Português (Brasil)'));
    await tester.pumpAndSettle();
    expect(repo.profile!.language, ProfileLanguage.ptBr);
    expect(node('Português (Brasil)'), isSemantics(isSelected: true));
    expect(repo.saves, 2);
    handle.dispose();
  });

  testWidgets('a choice can be made with the keyboard', (tester) async {
    final (_, repo) = await _open(tester);
    Focus.of(tester.element(find.text('Dark'))).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(repo.profile!.appearance, ProfileAppearance.dark);
  });

  testWidgets('Save name and Cancel appear only with unsaved changes', (
    tester,
  ) async {
    final (_, repo) = await _open(tester);
    final save = find.widgetWithText(FilledButton, 'Save name');
    final cancel = find.widgetWithText(TextButton, 'Cancel');
    expect(save, findsNothing);
    expect(cancel, findsNothing);

    await tester.enterText(_name, 'Renée');
    await tester.pump();
    await tester.tap(cancel);
    await tester.pump();
    expect(save, findsNothing);
    expect(find.text('Renée'), findsNothing);

    await tester.enterText(_name, '   ');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter a name with 1–100 characters.'), findsOneWidget);
    expect(repo.saves, 0);

    await tester.enterText(_name, 'Renée');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repo.profile!.name.value, 'Renée');
    expect(save, findsNothing);
  });

  for (final (size, scale) in const [
    (Size(840, 600), 1.0),
    (Size(1280, 720), 2.0),
  ]) {
    testWidgets('rows stack at ${size.width.toInt()} px, text x$scale', (
      tester,
    ) async {
      await _open(tester, size: size, scale: scale);
      final title = tester.getRect(find.text('Appearance'));
      expect(tester.getRect(_appearance).top, greaterThan(title.bottom));
      expect(tester.getRect(_appearance).left, title.left);
      await tester.ensureVisible(_language);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('crossing 840 px keeps the unsaved name', (tester) async {
    final (_, repo) = await _open(tester);
    await tester.enterText(_name, 'Renée');
    await tester.pump();
    for (final size in const [Size(800, 900), Size(1280, 720)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(find.text('Renée'), findsOneWidget);
      expect(find.byType(ChoiceChip).evaluate().isEmpty, size.width >= 840);
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.text('Save name'));
    await tester.pumpAndSettle();
    expect(repo.profile!.name.value, 'Renée');
  });
}
