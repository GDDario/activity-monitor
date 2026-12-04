import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/dependencies/profile_dependencies.dart';
import 'package:app/data/repositories/avatar_repository.dart';
import 'package:app/domain/models/local_profile.dart';
import 'package:app/ui/core/theme/activity_theme.dart';
import 'package:app/ui/profile/view_models/profile_view_model.dart';
import 'package:app/ui/profile/views/profile_view.dart';

import 'helpers/fake_profile_repository.dart';

const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhWMrWQAAAABJRU5ErkJggg==';

class _Avatar implements AvatarRepository {
  AvatarSelection next = const AvatarSelection.canceled();
  @override
  Future<AvatarSelection> choose() async => next;
}

Future<(FakeProfileRepository, _Avatar, ProfileSessionViewModel)> _show(
  WidgetTester tester, {
  Locale locale = const Locale('en', 'US'),
  double width = 400,
  double scale = 1,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeProfileRepository(profile: exampleProfile());
  final avatars = _Avatar();
  final session = ProfileSessionViewModel(
    initial: exampleProfile(),
    load: repo.load,
  );
  addTearDown(repo.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWith((ref) async => repo),
        avatarRepositoryProvider.overrideWithValue(avatars),
        profileSessionProvider.overrideWith((ref) {
          ref.onDispose(session.dispose);
          return session;
        }),
      ],
      child: MaterialApp(
        theme: ActivityTheme.light(),
        locale: locale,
        supportedLocales: const [Locale('en', 'US'), Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const ProfileView(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (repo, avatars, session);
}

final _name = find.byKey(const ValueKey('profile-name'));

void main() {
  testWidgets('choices save immediately without an edit step', (tester) async {
    final (repo, _, session) = await _show(tester);
    expect(find.text('Edit profile'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Dark'));
    await tester.pumpAndSettle();
    expect(repo.profile!.appearance, ProfileAppearance.dark);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Português (Brasil)'));
    await tester.pumpAndSettle();
    expect(repo.profile!.language, ProfileLanguage.ptBr);
    expect(session.state.profile!.revision, repo.profile!.revision);
    expect(repo.saves, 2);
  });

  testWidgets('a name saves only when confirmed', (tester) async {
    final (repo, _, _) = await _show(tester);
    await tester.enterText(_name, 'Renée');
    await tester.pump();
    expect(repo.saves, 0);
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pump();
    expect(find.text('Robin Ward'), findsWidgets);
    expect(find.byTooltip('Save name'), findsNothing);
    await tester.enterText(_name, 'Renée');
    await tester.pump();
    await tester.tap(find.byTooltip('Save name'));
    await tester.pumpAndSettle();
    expect(repo.profile!.name.value, 'Renée');
    expect(find.text('Profile saved'), findsOneWidget);
  });

  testWidgets('invalid and failed names keep the text and saved value', (
    tester,
  ) async {
    final (repo, _, session) = await _show(tester);
    await tester.enterText(_name, '   ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Enter a name with 1–100 characters.'), findsOneWidget);
    expect(repo.saves, 0);
    repo.failure = ProfileFailure.storageUnavailable;
    await tester.enterText(_name, 'Renée');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Renée'), findsOneWidget);
    expect(session.state.profile!.name.value, 'Robin Ward');
    expect(find.byTooltip('Save name'), findsOneWidget);
  });

  testWidgets('photo changes save at once and cancel saves nothing', (
    tester,
  ) async {
    final (repo, avatars, _) = await _show(tester);
    await tester.tap(find.text('Change photo'));
    await tester.pumpAndSettle();
    expect(repo.saves, 0);
    avatars.next = AvatarSelection.selected(base64Decode(_png));
    await tester.tap(find.text('Change photo'));
    await tester.pumpAndSettle();
    expect(repo.profile!.avatar, isNotNull);
    await tester.tap(find.text('Use initials'));
    await tester.pumpAndSettle();
    expect(repo.profile!.avatar, isNull);
    avatars.next = const AvatarSelection.failed(AvatarFailure.tooLarge);
    await tester.tap(find.text('Change photo'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a photo no larger than 5 MiB.'), findsOneWidget);
    expect(repo.saves, 2);
  });

  testWidgets('a conflict loads the latest profile and says so', (
    tester,
  ) async {
    final (repo, _, session) = await _show(tester);
    repo.profile = LocalProfile(
      id: 'profile',
      name: ProfileName('Newer'),
      revision: 5,
    );
    await tester.tap(find.widgetWithText(ChoiceChip, 'Dark'));
    await tester.pumpAndSettle();
    expect(session.state.profile!.name.value, 'Newer');
    expect(find.textContaining('latest version'), findsOneWidget);
  });

  testWidgets('direct editing fits compact doubled Portuguese text', (
    tester,
  ) async {
    await _show(tester, locale: const Locale('pt', 'BR'), width: 320, scale: 2);
    await tester.enterText(_name, 'Um nome bem comprido para o perfil');
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
