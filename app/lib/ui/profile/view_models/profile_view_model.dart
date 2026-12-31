import 'package:flutter/foundation.dart';
import 'package:app/data/repositories/profile_repository.dart';
import 'package:app/data/repositories/avatar_repository.dart';
import 'package:app/domain/models/local_profile.dart';

enum ProfileStatus { loading, setupRequired, ready, unavailable }

class ProfileSessionState {
  const ProfileSessionState({
    this.status = ProfileStatus.loading,
    this.profile,
    this.failure,
    this._previewAppearance = ProfileAppearance.system,
    this._previewLanguage = ProfileLanguage.device,
  });
  final ProfileStatus status;
  final ProfileFailure? failure;
  final LocalProfile? profile;
  final ProfileAppearance _previewAppearance;
  final ProfileLanguage _previewLanguage;

  /// The preferences in effect: the saved ones, or before the first save those
  /// being chosen in setup.
  ProfileAppearance get appearance => profile?.appearance ?? _previewAppearance;
  ProfileLanguage get language => profile?.language ?? _previewLanguage;
}

class ProfileSessionViewModel extends ChangeNotifier {
  ProfileSessionViewModel({required this._load, LocalProfile? initial})
    : _state = ProfileSessionState(
        status: initial == null ? ProfileStatus.loading : ProfileStatus.ready,
        profile: initial,
      ),
      _started = initial != null;
  final Future<ProfileResult<LocalProfile?>> Function() _load;
  ProfileSessionState _state;
  ProfileSessionState get state => _state;
  bool _disposed = false, _started;
  int _sequence = 0;
  Future<void> load({bool force = false}) async {
    if (_disposed || (_started && !force)) return;
    _started = true;
    final seq = ++_sequence;
    _state = ProfileSessionState(
      status: state.profile == null
          ? ProfileStatus.loading
          : ProfileStatus.ready,
      profile: state.profile,
    );
    notifyListeners();
    ProfileResult<LocalProfile?> result;
    try {
      result = await _load();
    } catch (_) {
      result = const ProfileResult.error(ProfileFailure.storageUnavailable);
    }
    if (_disposed || seq != _sequence) return;
    if (result.isSuccess) {
      _state = ProfileSessionState(
        status: result.value == null
            ? ProfileStatus.setupRequired
            : ProfileStatus.ready,
        profile: result.value,
      );
    } else {
      _state = ProfileSessionState(
        status: state.profile == null
            ? ProfileStatus.unavailable
            : ProfileStatus.ready,
        profile: state.profile,
        failure: result.failure,
      );
    }
    notifyListeners();
  }

  /// Shows the choices of an unsaved first-time setup without saving them
  /// (PRO09). A saved profile always takes precedence.
  void preview(ProfileAppearance appearance, ProfileLanguage language) {
    if (_disposed ||
        state.status != ProfileStatus.setupRequired ||
        (state.appearance == appearance && state.language == language)) {
      return;
    }
    _state = ProfileSessionState(
      status: ProfileStatus.setupRequired,
      previewAppearance: appearance,
      previewLanguage: language,
    );
    notifyListeners();
  }

  void accept(LocalProfile profile) {
    if (_disposed) return;
    if (state.status == ProfileStatus.ready &&
        state.profile?.id == profile.id &&
        state.profile?.revision == profile.revision) {
      return;
    }
    _sequence++;
    _started = true;
    _state = ProfileSessionState(status: ProfileStatus.ready, profile: profile);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sequence++;
    super.dispose();
  }
}

class ProfileEditorState {
  const ProfileEditorState({
    required this.draft,
    this.saving = false,
    this.picking = false,
    this.dirty = false,
    this.saved = false,
    this.showErrors = false,
    this.failure,
    this.avatarFailure,
  });
  final ProfileDraft draft;
  final bool saving, picking, dirty, saved, showErrors;
  final ProfileFailure? failure;
  final AvatarFailure? avatarFailure;
}

class ProfileEditorViewModel extends ChangeNotifier {
  ProfileEditorViewModel({
    required this.repository,
    required this.avatars,
    required ProfileDraft draft,
    this.onSaved,
    this.onPreferencesChanged,
  }) : _state = ProfileEditorState(draft: draft);
  final ProfileRepository repository;
  final AvatarRepository avatars;
  final void Function(LocalProfile)? onSaved;
  final void Function(ProfileAppearance, ProfileLanguage)? onPreferencesChanged;
  ProfileEditorState _state;
  ProfileEditorState get state => _state;
  bool _disposed = false;
  int _photoSequence = 0;
  bool get canEdit => !_disposed && !state.saving && !state.saved;
  void change({
    String? name,
    ProfileAppearance? appearance,
    ProfileLanguage? language,
  }) {
    if (!canEdit) return;
    _state = ProfileEditorState(
      draft: state.draft.copyWith(
        name: name,
        appearance: appearance,
        language: language,
      ),
      dirty: true,
      picking: state.picking,
      showErrors: state.showErrors,
    );
    notifyListeners();
    if (appearance != null || language != null) {
      onPreferencesChanged?.call(state.draft.appearance, state.draft.language);
    }
  }

  void removeAvatar() {
    if (!canEdit) return;
    _photoSequence++;
    _state = ProfileEditorState(
      draft: state.draft.copyWith(avatar: null),
      dirty: true,
      showErrors: state.showErrors,
    );
    notifyListeners();
  }

  Future<void> chooseAvatar() async {
    if (!canEdit || state.picking) return;
    final seq = ++_photoSequence;
    _state = ProfileEditorState(
      draft: state.draft,
      dirty: state.dirty,
      picking: true,
      showErrors: state.showErrors,
    );
    notifyListeners();
    AvatarSelection result;
    try {
      result = await avatars.choose();
    } catch (_) {
      result = const AvatarSelection.failed(AvatarFailure.selectionUnavailable);
    }
    if (_disposed || seq != _photoSequence) return;
    _state = ProfileEditorState(
      draft: result.image == null
          ? state.draft
          : state.draft.copyWith(avatar: result.image),
      dirty: state.dirty || result.image != null,
      showErrors: state.showErrors,
      avatarFailure: result.failure,
    );
    notifyListeners();
  }

  Future<bool> save() async {
    if (!canEdit || state.picking) return false;
    if (state.draft.errors.isNotEmpty) {
      _state = ProfileEditorState(
        draft: state.draft,
        dirty: state.dirty,
        showErrors: true,
      );
      notifyListeners();
      return false;
    }
    _state = ProfileEditorState(
      draft: state.draft,
      dirty: state.dirty,
      saving: true,
    );
    notifyListeners();
    ProfileResult<LocalProfile> result;
    try {
      result = await repository.save(state.draft);
    } catch (_) {
      result = const ProfileResult.error(ProfileFailure.storageUnavailable);
    }
    if (_disposed) return false;
    _state = ProfileEditorState(
      draft: state.draft,
      dirty: !result.isSuccess,
      saved: result.isSuccess,
      failure: result.failure,
    );
    notifyListeners();
    if (result.isSuccess) onSaved?.call(result.value!);
    return result.isSuccess;
  }

  @override
  void dispose() {
    _disposed = true;
    _photoSequence++;
    super.dispose();
  }
}

/// Applies in-place changes to the saved profile (revised PRO07).
class ProfileSettingsViewModel extends ChangeNotifier {
  ProfileSettingsViewModel({
    required this.repository,
    required this.avatars,
    required this.session,
  });
  final Future<ProfileRepository> Function() repository;
  final AvatarRepository avatars;
  final ProfileSessionViewModel session;

  bool _busy = false, _disposed = false;
  ProfileFailure? _failure;
  AvatarFailure? _avatarFailure;
  bool get busy => _busy;
  ProfileFailure? get failure => _failure;
  AvatarFailure? get avatarFailure => _avatarFailure;

  Future<bool> rename(String name) => _run(() => _save(name: name));
  Future<bool> setAppearance(ProfileAppearance value) =>
      _run(() => _save(appearance: value));
  Future<bool> setLanguage(ProfileLanguage value) =>
      _run(() => _save(language: value));
  Future<bool> removeAvatar() => _run(() => _save(avatar: null));

  Future<bool> chooseAvatar() => _run(() async {
    final selection = await avatars.choose();
    _avatarFailure = selection.failure;
    final image = selection.image;
    return image != null && await _save(avatar: image);
  });

  // One change at a time, so repeated activation cannot compete (REQ-PRO-008).
  Future<bool> _run(Future<bool> Function() work) async {
    if (_busy || _disposed) return false;
    _busy = true;
    _failure = null;
    _avatarFailure = null;
    notifyListeners();
    var saved = false;
    try {
      saved = await work();
    } catch (_) {
      _failure = ProfileFailure.storageUnavailable;
    }
    _busy = false;
    if (!_disposed) notifyListeners();
    return saved;
  }

  Future<bool> _save({
    String? name,
    ProfileAppearance? appearance,
    ProfileLanguage? language,
    Object? avatar = _unchangedAvatar,
  }) async {
    final profile = session.state.profile;
    if (profile == null || _disposed) return false;
    var draft = ProfileDraft.fromProfile(profile)
        .copyWith(name: name, appearance: appearance, language: language);
    if (!identical(avatar, _unchangedAvatar)) {
      draft = draft.copyWith(avatar: avatar);
    }
    if (draft.errors.isNotEmpty) {
      _failure = ProfileFailure.validation;
      return false;
    }
    final result = await (await repository()).save(draft);
    if (_disposed) return false;
    final value = result.value;
    if (value != null) {
      session.accept(value);
      return true;
    }
    _failure = result.failure;
    if (result.failure == ProfileFailure.staleRevision) {
      await session.load(force: true);
    }
    return false;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

const _unchangedAvatar = Object();
