import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app/app/dependencies/profile_dependencies.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/ui/profile/profile_localizations.dart';
import 'package:app/ui/profile/widgets/profile_settings.dart';
import 'package:app/ui/profile/widgets/welcome_layout.dart';
import 'package:app/ui/profile/view_models/profile_view_model.dart';
import 'package:app/ui/profile/views/profile_editor_form.dart';

class ProfileView extends ConsumerStatefulWidget {
  const ProfileView({super.key});
  @override
  ConsumerState<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends ConsumerState<ProfileView> {
  Future<ProfileEditorViewModel>? _setupFuture;
  ProfileEditorViewModel? _setupModel;
  // Keeps the form when the window changes layout.
  final _setupKey = GlobalKey();
  // Keeps an unsaved name likewise.
  final _settingsKey = GlobalKey();
  @override
  void dispose() {
    _setupModel?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(profileSessionProvider);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final s = session.state,
            l = ProfileLocalizations.of(context),
            profile = s.profile;
        if (s.status == ProfileStatus.loading && profile == null) {
          return const Scaffold(
            body: SafeArea(child: Center(child: CircularProgressIndicator())),
          );
        }
        if (s.status == ProfileStatus.unavailable) {
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l.text('unavailable')),
                      TextButton(
                        onPressed: () => session.load(force: true),
                        child: Text(l.text('retry')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        if (profile == null) {
          _setupFuture ??= ref.read(profileEditorFactoryProvider)().then((
            model,
          ) {
            if (mounted) {
              _setupModel = model;
            } else {
              model.dispose();
            }
            return model;
          });
          final wide = isWideWindow(context);
          final form = FutureBuilder(
            key: _setupKey,
            future: _setupFuture,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: () {
                    setState(() => _setupFuture = null);
                  },
                  child: Text(l.text('retry')),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              return ProfileEditorForm(
                model: snapshot.data!,
                setup: true,
                titled: !wide,
              );
            },
          );
          return PopScope(
            canPop: false,
            child: Scaffold(
              body: SafeArea(
                child: wide
                    ? WelcomeLayout(title: l.text('setup'), child: form)
                    : Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 600),
                          child: form,
                        ),
                      ),
              ),
            ),
          );
        }
        final wide = isWideWindow(context);
        final content = [
          if (s.failure != null) ...[
            Text(l.text('unavailable')),
            TextButton(
              onPressed: () => session.load(force: true),
              child: Text(l.text('retry')),
            ),
          ],
          if (!wide) ...[
            ScreenTitleBar(title: l.text('profile'), phrase: l.text('phrase')),
            const SizedBox(height: 24),
          ],
          ProfileSettings(
            key: _settingsKey,
            profile: profile,
            model: ref.watch(profileSettingsProvider),
          ),
        ];
        return ApplicationShell(
          destination: AppDestination.profile,
          title: l.text('profile'),
          phrase: l.text('phrase'),
          fillsBody: true,
          child: wide
              // Rows at the left, within a readable width.
              ? SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(32, 4, 32, 40),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 896),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: content,
                      ),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 112),
                  children: content,
                ),
        );
      },
    );
  }
}
