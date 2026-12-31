import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task.dart';
import 'package:app/ui/core/layout/window_layout.dart';
import 'package:app/ui/core/theme/activity_palette.dart';
import 'package:app/ui/focus/focus_strings.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';

class FocusView extends StatelessWidget {
  const FocusView({super.key, required this.model, required this.onRecord});
  final FocusViewModel model;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final l = FocusStrings.of(context), theme = Theme.of(context);
      final palette = ActivityPalette.of(context);
      final session = model.session, title = model.title;
      if (session == null || title == null) {
        return Scaffold(
          appBar: AppBar(leading: CloseButton(color: palette.primary)),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                model.failure == null ? l.ended : l.failure(model.failure!),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
      }
      if (isWideWindow(context)) return _wide(context, session, title);
      final aggregate = model.aggregate;
      final steps = aggregate == null
          ? const <Widget>[]
          : _steps(context, aggregate);
      return Scaffold(
        body: SafeArea(
          child: Align(
            alignment: steps.isEmpty ? Alignment.center : Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SingleChildScrollView(
                padding: steps.isEmpty
                    ? const EdgeInsets.symmetric(horizontal: 16, vertical: 16)
                    : const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconButton(
                          tooltip: l.back,
                          onPressed: () => _leave(context),
                          icon: const Icon(Icons.keyboard_arrow_down),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                l.status(session),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: palette.mutedInk,
                                  letterSpacing: 1,
                                ),
                              ),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: palette.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 48),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _phases(context, session),
                    const SizedBox(height: 20),
                    Center(child: _ring(context, session, 232)),
                    const SizedBox(height: 12),
                    _dots(context, session, 20),
                    const SizedBox(height: 16),
                    _controls(context, session, 140),
                    if (model.failure case final code?) ...[
                      const SizedBox(height: 12),
                      _failure(context, code),
                    ],
                    if (!model.countsTowardGoals) ...[
                      const SizedBox(height: 12),
                      _Advice(text: l.notCounted),
                    ],
                    const SizedBox(height: 20),
                    ...steps,
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton(onPressed: onRecord, child: Text(l.record)),
                        TextButton(
                          onPressed: () => _end(context),
                          child: Text(l.end),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  // openFocus records the time, however the screen was closed.
  void _leave(BuildContext context) => Navigator.maybePop(context);

  Future<void> _end(BuildContext context) async {
    await model.end();
    if (context.mounted && model.failure == null) Navigator.maybePop(context);
  }

  /// The timer beside the task, or above it when they do not fit
  /// (REQ-DSK-023).
  Widget _wide(BuildContext context, FocusSession session, String title) {
    final l = FocusStrings.of(context);
    final scale = max(1.0, MediaQuery.textScalerOf(context).scale(14) / 14);
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 32, 20),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 16,
                runSpacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: () => _leave(context),
                    icon: const Icon(Icons.chevron_left),
                    label: Text(l.back),
                  ),
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: onRecord,
                        child: Text(l.record),
                      ),
                      TextButton(
                        onPressed: () => _end(context),
                        child: Text(l.end),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const dial = 420.0, gap = 96.0, task = 380.0;
                  final width = constraints.maxWidth - 64;
                  final beside = width >= dial + gap + task * scale;
                  // A short window shrinks the dial, to keep the controls in
                  // view.
                  final size = min(
                    width,
                    (constraints.maxHeight - 206).clamp(300.0, dial),
                  );
                  final timer = SizedBox(
                    width: min(width, dial),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 24,
                      children: [
                        _phases(context, session),
                        _ring(context, session, size, large: true),
                        _dots(context, session, 28),
                        _controls(context, session, 148),
                        if (model.failure case final code?)
                          _failure(context, code),
                      ],
                    ),
                  );
                  final details = _task(context, session, title);
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 32,
                            vertical: 16,
                          ),
                          child: beside
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: gap,
                                  children: [
                                    timer,
                                    SizedBox(
                                      width: min(
                                        task * scale,
                                        width - dial - gap,
                                      ),
                                      child: details,
                                    ),
                                  ],
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 48,
                                  children: [
                                    timer,
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 480,
                                      ),
                                      child: details,
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _task(BuildContext context, FocusSession session, String title) {
    final theme = Theme.of(context).textTheme;
    final palette = ActivityPalette.of(context);
    final notes = model.aggregate?.task.notes ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              FocusStrings.of(context).status(session),
              style: theme.labelLarge?.copyWith(color: palette.subtleText),
            ),
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.displayLarge?.copyWith(color: palette.primary),
              ),
            ),
          ],
        ),
        if (notes.isNotEmpty)
          Text(
            notes,
            style: theme.bodyMedium?.copyWith(color: palette.mutedInk),
          ),
        if (!model.countsTowardGoals)
          _Advice(text: FocusStrings.of(context).notCounted),
        if (model.aggregate case final aggregate?)
          ..._steps(context, aggregate, wide: true),
      ],
    );
  }

  Widget _phases(BuildContext context, FocusSession session) {
    final theme = Theme.of(context), palette = ActivityPalette.of(context);
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      children: [
        for (final phase in FocusPhase.values)
          ChoiceChip(
            label: Text(FocusStrings.of(context).chip(phase)),
            selected: session.phase == phase,
            showCheckmark: false,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            labelStyle: theme.textTheme.labelMedium?.copyWith(
              color: session.phase == phase
                  ? palette.onPrimary
                  : palette.mutedInk,
            ),
            onSelected: (_) => model.select(phase),
          ),
      ],
    );
  }

  Widget _ring(
    BuildContext context,
    FocusSession session,
    double size, {
    bool large = false,
  }) {
    final l = FocusStrings.of(context), palette = ActivityPalette.of(context);
    final resting = session.phase != FocusPhase.focus;
    return _Ring(
      size: size,
      large: large,
      fraction:
          model.remaining.inMilliseconds / session.phase.length.inMilliseconds,
      color: resting ? palette.secondary : palette.primary,
      track: resting ? palette.secondarySoft : palette.surfaceStrong,
      fill: palette.surface,
      label: l.label(session.phase),
      time: FocusStrings.clock(model.remaining),
      caption: l.interval(session.interval),
    );
  }

  Widget _dots(BuildContext context, FocusSession session, double width) {
    final palette = ActivityPalette.of(context);
    final resting = session.phase != FocusPhase.focus;
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 1; i <= FocusSession.intervals; i++)
            Container(
              width: width,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: i < session.interval || i == session.interval && resting
                    ? palette.primaryContainer
                    : i == session.interval
                    ? palette.onPrimaryContainer
                    : palette.outline,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
        ],
      ),
    );
  }

  Widget _controls(
    BuildContext context,
    FocusSession session,
    double actionWidth,
  ) {
    final l = FocusStrings.of(context), theme = Theme.of(context);
    final palette = ActivityPalette.of(context);
    final resting = session.phase != FocusPhase.focus;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        IconButton.outlined(
          tooltip: l.restart,
          onPressed: model.restart,
          icon: const Icon(Icons.replay),
        ),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: resting
                ? palette.secondary
                : palette.primaryContainer,
            foregroundColor: resting
                ? theme.colorScheme.onSecondary
                : palette.onContainerAction,
            minimumSize: Size(actionWidth, 44),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          ),
          onPressed: model.toggle,
          icon: Icon(
            session.isRunning ? Icons.pause : Icons.play_arrow,
            size: 18,
          ),
          label: Text(l.action(session)),
        ),
        IconButton.outlined(
          tooltip: l.skip,
          onPressed: model.skip,
          icon: const Icon(Icons.skip_next),
        ),
      ],
    );
  }

  Widget _failure(BuildContext context, String code) => Semantics(
    liveRegion: true,
    child: Text(
      FocusStrings.of(context).failure(code),
      textAlign: TextAlign.center,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  List<Widget> _steps(
    BuildContext context,
    TaskAggregate aggregate, {
    bool wide = false,
  }) {
    final subtasks = aggregate.task.subtasks.where((s) => s.active).toList()
      ..sort((a, b) => a.position.compareTo(b.position));
    if (subtasks.isEmpty) return const [];
    final states = aggregate.occurrence.subtaskStates;
    final palette = ActivityPalette.of(context);
    final heading = Theme.of(context).textTheme.headlineSmall;
    final rows = [
      for (final subtask in subtasks)
        CheckboxListTile(
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: wide ? EdgeInsets.zero : null,
          minTileHeight: wide ? 48 : null,
          shape: wide
              ? Border(bottom: BorderSide(color: palette.border))
              : null,
          title: Text(
            subtask.title.value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              decoration: states[subtask.id] == true
                  ? TextDecoration.lineThrough
                  : null,
            ),
          ),
          value: states[subtask.id] == true,
          onChanged: (value) => model.toggleSubtask(subtask.id, value ?? false),
        ),
    ];
    if (wide) {
      return [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              FocusStrings.of(context).steps,
              style: heading?.copyWith(color: palette.primary),
            ),
            ...rows,
          ],
        ),
      ];
    }
    return [
      Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: palette.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(FocusStrings.of(context).steps, style: heading),
            ),
            ...rows,
          ],
        ),
      ),
      const SizedBox(height: 12),
    ];
  }
}

/// REQ-GOL-014: this task's focus time is not recorded.
class _Advice extends StatelessWidget {
  const _Advice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = ActivityPalette.of(context);
    return Semantics(
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.border),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Icon(
                  Icons.info_outline,
                  size: 20,
                  color: palette.mutedInk,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: palette.ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({
    required this.size,
    required this.large,
    required this.fraction,
    required this.color,
    required this.track,
    required this.fill,
    required this.label,
    required this.time,
    required this.caption,
  });
  final double size, fraction;

  /// The dial of wide windows, with type in proportion to it.
  final bool large;
  final Color color, track, fill;
  final String label, time, caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (large)
            CustomPaint(
              key: const ValueKey('dial-fill'),
              painter: _DialFill(fill),
            )
          else
            DecoratedBox(
              decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
            ),
          ExcludeSemantics(
            child: CircularProgressIndicator(
              value: fraction,
              strokeWidth: large ? 10 : 8,
              strokeCap: StrokeCap.round,
              color: color,
              backgroundColor: track,
            ),
          ),
          Padding(
            padding: EdgeInsets.all(large ? size / 10 : 28),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Text(
                    label,
                    style:
                        (large
                                ? theme.textTheme.labelLarge
                                : theme.textTheme.labelMedium)
                            ?.copyWith(color: color, letterSpacing: 1.4),
                  ),
                  Text(
                    time,
                    style: theme.textTheme.displayLarge?.copyWith(
                      fontSize: large ? size * 112 / 420 : 60,
                      height: large ? 120 / 112 : 1.2,
                      letterSpacing: large ? -3 : null,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(caption, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The disc under the large dial. At this size the OpenGL renderer leaves
/// triangles in the corners of a circle; a path of two arcs, unlike one made
/// from an oval, is not turned back into a circle.
class _DialFill extends CustomPainter {
  const _DialFill(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final disc = Offset.zero & size;
    canvas.drawPath(
      Path()
        ..arcTo(disc, 0, pi, true)
        ..arcTo(disc, pi, pi, false)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_DialFill old) => old.color != color;
}
