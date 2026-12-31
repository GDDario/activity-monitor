import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/domain/models/local_profile.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/profile/profile_localizations.dart';
import 'package:app/ui/profile/view_models/profile_view_model.dart';
import 'package:app/ui/profile/widgets/profile_avatar.dart';
import 'package:app/ui/profile/widgets/profile_choices.dart';

/// The saved identity and preferences, each editable where it is shown: cards
/// on compact windows, explained rows on wide ones (REQ-DSK-018).
class ProfileSettings extends StatefulWidget {
  const ProfileSettings({
    super.key,
    required this.profile,
    required this.model,
  });
  final LocalProfile profile;
  final ProfileSettingsViewModel model;
  @override
  State<ProfileSettings> createState() => _ProfileSettingsState();
}

class _ProfileSettingsState extends State<ProfileSettings> {
  late final _name = TextEditingController(text: widget.profile.name.value);
  final _focus = FocusNode();
  bool _editingName = false;
  ProfileSettingsViewModel get model => widget.model;

  @override
  void didUpdateWidget(ProfileSettings old) {
    super.didUpdateWidget(old);
    if (!_editingName) _name.text = widget.profile.name.value;
  }

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _apply(Future<bool> Function() change) async {
    if (!await change()) return;
    // The saved language may have just changed; read it after the rebuild.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(ProfileLocalizations.of(context).text('saved'))),
      );
  }

  Future<void> _saveName() => _apply(() async {
    final saved = await model.rename(_name.text);
    if (saved && mounted) {
      _focus.unfocus();
      setState(() => _editingName = false);
      _name.text = _name.text.trim();
    }
    return saved;
  });

  void _cancelName() {
    _focus.unfocus();
    setState(() {
      _editingName = false;
      _name.text = widget.profile.name.value;
    });
  }

  void _nameChanged(String value) =>
      setState(() => _editingName = value != widget.profile.name.value);

  // Keeps focus on failure so the text can be corrected.
  void _nameDone() {
    if (_editingName) {
      _saveName();
    } else {
      _focus.unfocus();
    }
  }

  Widget _failureMessage(BuildContext context, ProfileFailure failure) =>
      Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            ProfileLocalizations.of(context).text(
              failure == ProfileFailure.staleRevision
                  ? 'conflict'
                  : 'savingError',
            ),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      );

  Widget _wide(BuildContext context) {
    final l = ProfileLocalizations.of(context), theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    final profile = widget.profile;
    final enabled = !model.busy;
    final failure = model.failure;
    final error = TextStyle(color: theme.colorScheme.error);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LoadingRegion(
          loading: model.busy,
          label: Localizations.localeOf(context).languageCode == 'pt'
              ? 'Carregando…'
              : 'Loading…',
          placeholder: const QuietThread(),
          child: const SizedBox.shrink(),
        ),
        if (failure != null && failure != ProfileFailure.validation)
          _failureMessage(context, failure),
        _SettingRow(
          title: l.text('identity'),
          explanation: l.text('identityBody'),
          children: [
            Row(
              spacing: 16,
              children: [
                Semantics(
                  label: l.text('avatar'),
                  image: true,
                  child: ExcludeSemantics(
                    child: ProfileImage(
                      name: profile.name.value,
                      image: profile.avatar,
                      radius: 36,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: enabled
                                ? () => _apply(model.chooseAvatar)
                                : null,
                            child: Text(l.text('choosePhoto')),
                          ),
                          if (profile.avatar != null)
                            TextButton(
                              onPressed: enabled
                                  ? () => _apply(model.removeAvatar)
                                  : null,
                              child: Text(l.text('removePhoto')),
                            ),
                        ],
                      ),
                      Text(
                        l.text('photoHint'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.subtleText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (model.avatarFailure case final photo?)
              Text(l.avatarFailure(photo), style: error),
            TextField(
              key: const ValueKey('profile-name'),
              controller: _name,
              focusNode: _focus,
              enabled: enabled,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                labelText: l.text('name'),
                floatingLabelBehavior: FloatingLabelBehavior.always,
                errorMaxLines: 3,
                errorText: _editingName && failure == ProfileFailure.validation
                    ? l.text('nameError')
                    : null,
              ),
              onChanged: _nameChanged,
              onEditingComplete: _nameDone,
            ),
            if (_editingName)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: enabled ? _saveName : null,
                    child: Text(l.text('saveName')),
                  ),
                  TextButton(
                    onPressed: enabled ? _cancelName : null,
                    child: Text(l.text('cancel')),
                  ),
                ],
              ),
          ],
        ),
        _SettingRow(
          title: l.text('appearance'),
          explanation: l.text('appearanceBody'),
          children: [
            ProfileChoice<ProfileAppearance>(
              name: 'appearance',
              title: l.text('appearance'),
              values: ProfileAppearance.values,
              selected: profile.appearance,
              label: l.appearance,
              onSelected: enabled
                  ? (v) => _apply(() => model.setAppearance(v))
                  : null,
            ),
          ],
        ),
        _SettingRow(
          title: l.text('language'),
          explanation: l.text('languageBody'),
          children: [
            ProfileChoice<ProfileLanguage>(
              name: 'language',
              title: l.text('language'),
              values: ProfileLanguage.values,
              selected: profile.language,
              label: l.language,
              onSelected: enabled
                  ? (v) => _apply(() => model.setLanguage(v))
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final l = ProfileLocalizations.of(context), theme = Theme.of(context);
      final palette = ActivityPalette.of(context);
      final profile = widget.profile;
      final enabled = !model.busy;
      final failure = model.failure;
      final error = TextStyle(color: theme.colorScheme.error);
      if (isWideWindow(context)) return _wide(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LoadingRegion(
            loading: model.busy,
            label: Localizations.localeOf(context).languageCode == 'pt'
                ? 'Carregando…'
                : 'Loading…',
            placeholder: const QuietThread(),
            child: const SizedBox.shrink(),
          ),
          _Section(
            children: [
              Center(
                child: Semantics(
                  button: true,
                  label: l.text('choosePhoto'),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: enabled ? () => _apply(model.chooseAvatar) : null,
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        ProfileImage(
                          name: profile.name.value,
                          image: profile.avatar,
                          radius: 44,
                        ),
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: palette.selectedBadge,
                          child: Icon(
                            Icons.photo_camera_outlined,
                            size: 16,
                            color: palette.badgeInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: enabled
                        ? () => _apply(model.chooseAvatar)
                        : null,
                    child: Text(l.text('choosePhoto')),
                  ),
                  if (profile.avatar != null)
                    TextButton(
                      onPressed: enabled
                          ? () => _apply(model.removeAvatar)
                          : null,
                      child: Text(l.text('removePhoto')),
                    ),
                ],
              ),
              Text(
                l.text('photoHint'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
              if (model.avatarFailure case final photo?)
                Text(l.avatarFailure(photo), style: error),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('profile-name'),
                controller: _name,
                focusNode: _focus,
                enabled: enabled,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                style: theme.textTheme.headlineSmall,
                decoration: InputDecoration(
                  labelText: l.text('name'),
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  errorMaxLines: 3,
                  errorText:
                      _editingName && failure == ProfileFailure.validation
                      ? l.text('nameError')
                      : null,
                  suffixIcon: _editingName
                      ? null
                      : const Icon(Icons.edit_outlined),
                ),
                onChanged: _nameChanged,
                onEditingComplete: _nameDone,
              ),
              if (_editingName)
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: l.text('cancel'),
                      onPressed: enabled ? _cancelName : null,
                      icon: const Icon(Icons.close),
                    ),
                    IconButton.filledTonal(
                      tooltip: l.text('saveName'),
                      onPressed: enabled ? _saveName : null,
                      icon: const Icon(Icons.check),
                    ),
                  ],
                ),
            ],
          ),
          if (failure != null && failure != ProfileFailure.validation)
            _failureMessage(context, failure),
          const SizedBox(height: 16),
          _Section(
            children: [
              Text(l.text('appearance'), style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              _Choices<ProfileAppearance>(
                values: ProfileAppearance.values,
                selected: profile.appearance,
                label: l.appearance,
                onSelected: enabled
                    ? (v) => _apply(() => model.setAppearance(v))
                    : null,
              ),
              const Divider(height: 32),
              Text(l.text('language'), style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              _Choices<ProfileLanguage>(
                values: ProfileLanguage.values,
                selected: profile.language,
                label: l.language,
                onSelected: enabled
                    ? (v) => _apply(() => model.setLanguage(v))
                    : null,
              ),
            ],
          ),
        ],
      );
    },
  );
}

/// A setting's name and explanation beside its control, or above it when text
/// is enlarged or room is short.
class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.title,
    required this.explanation,
    required this.children,
  });
  final String title, explanation;
  final List<Widget> children;

  static const _gap = 48.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final palette = ActivityPalette.of(context);
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.headlineSmall?.copyWith(color: palette.primary),
          ),
        ),
        Text(
          explanation,
          style: theme.bodyMedium?.copyWith(color: palette.subtleText),
        ),
      ],
    );
    final control = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: children,
    );
    final scale = max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) =>
            // The narrowest heading and control that still read well.
            constraints.maxWidth < (200 + _gap + 400) * scale
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [heading, control],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: _gap,
                children: [
                  Expanded(child: heading),
                  Expanded(flex: 2, child: control),
                ],
              ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: ActivityPalette.of(context).border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _Choices<T> extends StatelessWidget {
  const _Choices({
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T>? onSelected;
  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return Wrap(
      spacing: 8,
      children: [
        for (final value in values)
          ChoiceChip(
            label: Text(label(value)),
            selected: value == selected,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            labelStyle: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: palette.badgeInk),
            checkmarkColor: palette.badgeInk,
            selectedColor: palette.selectedBadge,
            backgroundColor: palette.inputSurface,
            onSelected: onSelected == null
                ? null
                : (_) {
                    if (value != selected) onSelected!(value);
                  },
          ),
      ],
    );
  }
}
