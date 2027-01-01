import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/task_dependencies.dart';
import 'package:app/app/dependencies/tracking_dependencies.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/core/widgets/loaders.dart';
import 'package:app/ui/core/widgets/application_shell.dart';
import 'package:app/ui/core/widgets/editor_dialog.dart';
import 'package:app/ui/core/widgets/screen_title_bar.dart';
import 'package:app/ui/core/widgets/split_view.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';
import 'package:app/ui/tracking/views/tracking_page_state.dart';
import 'package:app/ui/tracking/views/type_manager_view.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

/// Every task type with its details beside the list, or after it when there
/// is no room (REQ-DSK-016). Custom types are edited in place.
class TaskTypesView extends ConsumerStatefulWidget {
  const TaskTypesView({super.key});

  @override
  ConsumerState<TaskTypesView> createState() => _TaskTypesViewState();
}

class _TaskTypesViewState extends ConsumerState<TaskTypesView>
    with TrackingPageState {
  /// The selected type; kept while a new one is being made.
  String? _selected;
  bool _creating = false;

  /// Of the selected custom type, or of the new one.
  TypeEditorModel? _draft;
  bool _saved = false, _asking = false, _hasRoom = true;
  final _editor = GlobalKey();
  late final LeaveGuard _guard = ref.read(taskTypesLeaveProvider);

  @override
  void initState() {
    super.initState();
    _guard.mayLeave = _mayLeave;
  }

  @override
  void dispose() {
    if (_guard.mayLeave == _mayLeave) _guard.mayLeave = null;
    _draft?.dispose();
    super.dispose();
  }

  @override
  Future<void> read(TrackingViewModel model) => model.loadTypes();

  TaskType? _type(String? id) =>
      model?.types.where((t) => t.id == id).firstOrNull;

  void _replaceDraft(TypeEditorModel? draft) {
    _draft?.dispose();
    _draft = draft;
  }

  /// A clean draft follows the saved type; an unsaved one is left alone.
  @override
  void sync() {
    final draft = _draft;
    if (_creating || (draft != null && draft.dirty)) return;
    // The top row of the grouped list.
    final type =
        _type(_selected) ??
        typeSections(
          TrackingStrings.of(context),
          model?.types ?? const [],
        ).expand((section) => section.$2).firstOrNull;
    _selected = type?.id;
    if (type == null || type.builtin) {
      _replaceDraft(null);
    } else if (draft?.id != type.id ||
        draft?.original?.revision != type.revision) {
      _replaceDraft(TypeEditorModel(newId: model!.newId, original: type));
    }
  }

  /// Puts the selected type back as saved.
  void _reset() {
    _creating = false;
    _saved = false;
    _replaceDraft(null);
    sync();
  }

  /// Every way out of an unsaved draft asks here first (AC-DSK-016).
  Future<bool> _mayLeave() async {
    final draft = _draft;
    if (draft == null || !draft.dirty) return true;
    if (draft.busy || _asking) return false;
    _asking = true;
    final discard = await confirmTrackingDiscard(context, true);
    _asking = false;
    if (discard && mounted) setState(_reset);
    return discard;
  }

  Future<void> _select(String id) async {
    if (_creating || id != _selected) {
      if (!await _mayLeave() || !mounted) return;
      setState(() {
        _selected = id;
        _reset();
      });
    }
    _reveal();
  }

  Future<void> _create() async {
    if (!await _mayLeave() || !mounted) return;
    setState(() {
      _creating = true;
      _saved = false;
      _replaceDraft(TypeEditorModel(newId: model!.newId));
    });
    _reveal();
  }

  Future<void> _cancel() async {
    if (await _mayLeave() && mounted) setState(_reset);
  }

  /// Scrolls to an editor that follows the list.
  void _reveal() {
    if (_hasRoom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final editor = _editor.currentContext;
      if (mounted && editor != null) Scrollable.ensureVisible(editor);
    });
  }

  Future<void> _save() async {
    final draft = _draft!;
    if (!await draft.save(model!.saveType) || !mounted) return;
    setState(() {
      _selected = draft.id;
      _creating = false;
      _saved = true;
    });
    await reload();
  }

  Future<void> _visibility(TaskType type) async {
    final model = this.model!, draft = _draft;
    // Hiding changes the revision, not what the draft was made from.
    final current =
        draft?.original?.id == type.id &&
        draft?.original?.revision == type.revision;
    await model.visibility(type);
    if (!mounted || model.failure != null) return;
    setState(() {
      if (current && draft == _draft) {
        if (_type(type.id) case final latest?) draft!.rebase(latest);
      }
      sync();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(taskChangesProvider, (_, change) {
      change.whenData((_) => unawaited(reload()));
    });
    final l = TrackingStrings.of(context);
    final wide = isWideWindow(context);
    final create = loaded ? _create : null;
    return ApplicationShell(
      destination: AppDestination.taskTypes,
      phrase: l.text('typesPhrase'),
      primaryAction: PrimaryAction(label: l.text('newType'), onPressed: create),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: create,
        icon: const Icon(Icons.add),
        label: Text(l.text('newType')),
      ),
      fillsBody: true,
      child: ListenableBuilder(
        listenable: Listenable.merge([model, _draft]),
        builder: (context, _) =>
            pending(context, l.text('typesUnavailable')) ??
            SplitView(
              widths: SplitWidths.taskTypes,
              list: (context, hasRoom) {
                _hasRoom = hasRoom;
                return SingleChildScrollView(
                  key: const PageStorageKey('task-types'),
                  primary: false,
                  padding: wide
                      ? const EdgeInsets.fromLTRB(32, 24, 32, 40)
                      : const EdgeInsets.fromLTRB(20, 20, 20, 96),
                  child: _list(context, l, hasRoom),
                );
              },
              details: _details(context, l) == null
                  ? null
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(28, 28, 28, 32),
                      child: _details(context, l),
                    ),
            ),
      ),
    );
  }

  Widget _list(BuildContext context, TrackingStrings l, bool hasRoom) {
    final model = this.model!, theme = Theme.of(context).textTheme;
    final palette = ActivityPalette.of(context);
    final details = hasRoom ? null : _details(context, l);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isWideWindow(context)) ...[
          ScreenTitleBar(title: l.text('types'), phrase: l.text('typesPhrase')),
          const SizedBox(height: 16),
        ],
        Text(
          l.text('typesIntro'),
          style: theme.bodyMedium?.copyWith(color: palette.mutedInk),
        ),
        const SizedBox(height: 20),
        LoadingRegion(
          loading: model.busy,
          label: l.tr('Loading…', 'Carregando…'),
          placeholder: const QuietThread(),
          child: const SizedBox.shrink(),
        ),
        if (model.failure != null) ...[
          Text(l.error(model.failure)),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: retry(context),
          ),
        ],
        for (final section in typeSections(l, model.types))
          if (section.$2.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 12),
              child: Semantics(
                header: true,
                child: Text(
                  '${section.$1} (${section.$2.length})',
                  style: theme.titleMedium,
                ),
              ),
            ),
            for (final type in section.$2)
              _TypeRow(
                key: ValueKey('type-row-${type.id}'),
                type: type,
                selected: !_creating && type.id == _selected,
                onTap: () => _select(type.id),
                onVisibility: type.id == generalTaskType().id
                    ? null
                    : () => _visibility(type),
              ),
          ],
        if (details != null) ...[
          const SizedBox(height: 32),
          KeyedSubtree(key: _editor, child: details),
        ],
      ],
    );
  }

  Widget? _details(BuildContext context, TrackingStrings l) {
    final draft = _draft, type = _type(_selected);
    final Widget child;
    if (draft != null) {
      child = _edit(context, l, draft);
    } else if (type != null) {
      child = _builtin(context, l, type);
    } else {
      return null;
    }
    return Semantics(
      key: const ValueKey('type-pane'),
      container: true,
      explicitChildNodes: true,
      label: l.text('typeDetails'),
      child: child,
    );
  }

  Widget _heading(BuildContext context, String text) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.headlineMedium
          ?.copyWith(color: ActivityPalette.of(context).primary),
    ),
  );

  Widget _edit(
    BuildContext context,
    TrackingStrings l,
    TypeEditorModel draft,
  ) => AbsorbPointer(
    absorbing: draft.busy,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, l.text(_creating ? 'newType' : 'editType')),
        const SizedBox(height: 16),
        Theme(
          data: wideDialogTheme(Theme.of(context)),
          child: TypeEditorForm(
            key: ObjectKey(draft),
            model: draft,
            pane: true,
          ),
        ),
        const SizedBox(height: 24),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton(
              onPressed: draft.busy ? null : _save,
              child: Text(l.text('save')),
            ),
            if (_creating)
              TextButton(onPressed: _cancel, child: Text(l.text('cancel')))
            else
              TextButton(
                onPressed: draft.dirty && !draft.busy
                    ? () {
                        setState(_reset);
                        unawaited(reload());
                      }
                    : null,
                child: Text(l.text('discard')),
              ),
            Semantics(
              liveRegion: true,
              child: Text(_saved && !draft.dirty ? l.text('typeSaved') : ''),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _builtin(BuildContext context, TrackingStrings l, TaskType type) {
    final palette = ActivityPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, l.type(type)),
        const SizedBox(height: 6),
        Text(
          l.text('builtinNote'),
          style: TextStyle(color: palette.subtleText),
        ),
        if (type.id != generalTaskType().id) ...[
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: () => _visibility(type),
              icon: Icon(
                type.hidden
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              label: Text(l.text(type.hidden ? 'restore' : 'hide')),
            ),
          ),
        ],
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(
            l.text('fields'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (type.fields.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l.text('noFields')),
          ),
        for (final field in type.fields)
          TypeFieldRow(
            label: l.field(field, builtin: true),
            meta: typeFieldMeta(l, field),
          ),
      ],
    );
  }
}

class _TypeRow extends StatelessWidget {
  const _TypeRow({
    super.key,
    required this.type,
    required this.selected,
    required this.onTap,
    required this.onVisibility,
  });
  final TaskType type;
  final bool selected;
  final VoidCallback onTap;

  /// Absent for General, which cannot be hidden.
  final VoidCallback? onVisibility;

  @override
  Widget build(BuildContext context) {
    final l = TrackingStrings.of(context);
    final palette = ActivityPalette.of(context);
    final theme = Theme.of(context).textTheme;
    final muted = theme.bodyMedium?.copyWith(color: palette.subtleText);
    final scale = max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
    final group = l.group(type.group);
    final count = l.fieldCount(type.fields.length);
    final name = Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          l.type(type),
          style: theme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: type.hidden ? palette.subtleText : palette.ink,
          ),
        ),
        if (type.hidden)
          DecoratedBox(
            decoration: BoxDecoration(
              color: palette.neutralBadge,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(l.text('hidden'), style: theme.labelMedium),
            ),
          ),
      ],
    );
    final action = TextButton(
      onPressed: onVisibility,
      child: Text(l.text(type.hidden ? 'restore' : 'hide')),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Material(
        color: selected
            ? palette.selectedBadge.withValues(alpha: .6)
            : Colors.transparent,
        child: Row(
          children: [
            // Marks the selection by more than the row's color.
            Container(
              width: 3,
              height: 40,
              color: selected ? palette.primary : Colors.transparent,
            ),
            Expanded(
              child: MergeSemantics(
                child: Semantics(
                  button: true,
                  selected: selected,
                  child: InkWell(
                    onTap: onTap,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 8,
                        ),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final columns = constraints.maxWidth >= 380 * scale;
                            return Row(
                              spacing: 16,
                              children: [
                                ExcludeSemantics(
                                  child: Icon(
                                    trackingIcon(type.icon),
                                    size: 20,
                                    color: palette.primary,
                                  ),
                                ),
                                Expanded(
                                  child: columns
                                      ? name
                                      : Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            name,
                                            Text(
                                              [
                                                if (group.isNotEmpty) group,
                                                count,
                                              ].join(', '),
                                              style: muted,
                                            ),
                                          ],
                                        ),
                                ),
                                if (columns) ...[
                                  SizedBox(
                                    width: 96 * scale,
                                    child: Text(group, style: muted),
                                  ),
                                  SizedBox(
                                    width: 72 * scale,
                                    child: Text(count, style: muted),
                                  ),
                                ],
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 92),
              child: onVisibility == null ? const SizedBox() : action,
            ),
          ],
        ),
      ),
    );
  }
}
