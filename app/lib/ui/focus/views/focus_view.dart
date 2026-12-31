import 'package:flutter/material.dart';

import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task.dart';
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
      final resting = session.phase != FocusPhase.focus;
      final accent = resting ? palette.secondary : palette.primary;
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
                          onPressed: () async {
                            await model.leave();
                            if (context.mounted) Navigator.maybePop(context);
                          },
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
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        for (final phase in FocusPhase.values)
                          ChoiceChip(
                            label: Text(l.chip(phase)),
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
                    ),
                    const SizedBox(height: 20),
                    Center(
                      child: _Ring(
                        fraction:
                            model.remaining.inMilliseconds /
                            session.phase.length.inMilliseconds,
                        color: accent,
                        track: resting
                            ? palette.secondarySoft
                            : palette.surfaceStrong,
                        fill: palette.surface,
                        label: l.label(session.phase),
                        time: FocusStrings.clock(model.remaining),
                        caption: l.interval(session.interval),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ExcludeSemantics(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (var i = 1; i <= FocusSession.intervals; i++)
                            Container(
                              width: 20,
                              height: 6,
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              decoration: BoxDecoration(
                                color:
                                    i < session.interval ||
                                        i == session.interval && resting
                                    ? palette.primaryContainer
                                    : i == session.interval
                                    ? palette.onPrimaryContainer
                                    : palette.outline,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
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
                            minimumSize: const Size(140, 44),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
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
                    ),
                    if (model.failure case final code?) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          l.failure(code),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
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
                          onPressed: () async {
                            await model.end();
                            if (context.mounted && model.failure == null) {
                              Navigator.maybePop(context);
                            }
                          },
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

  List<Widget> _steps(BuildContext context, TaskAggregate aggregate) {
    final subtasks = aggregate.task.subtasks.where((s) => s.active).toList()
      ..sort((a, b) => a.position.compareTo(b.position));
    if (subtasks.isEmpty) return const [];
    final states = aggregate.occurrence.subtaskStates;
    final palette = ActivityPalette.of(context);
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
              child: Text(
                FocusStrings.of(context).steps,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            for (final subtask in subtasks)
              CheckboxListTile(
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  subtask.title.value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    decoration: states[subtask.id] == true
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                value: states[subtask.id] == true,
                onChanged: (value) =>
                    model.toggleSubtask(subtask.id, value ?? false),
              ),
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
    required this.fraction,
    required this.color,
    required this.track,
    required this.fill,
    required this.label,
    required this.time,
    required this.caption,
  });
  final double fraction;
  final Color color, track, fill;
  final String label, time, caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox.square(
      dimension: 232,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
          ),
          ExcludeSemantics(
            child: CircularProgressIndicator(
              value: fraction,
              strokeWidth: 8,
              strokeCap: StrokeCap.round,
              color: color,
              backgroundColor: track,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(28),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: color,
                      letterSpacing: 1.4,
                    ),
                  ),
                  Text(
                    time,
                    style: theme.textTheme.displayLarge?.copyWith(
                      fontSize: 60,
                      height: 1.2,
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
