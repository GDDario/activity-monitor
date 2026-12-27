import 'package:material_ui/material_ui.dart';

import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/view_models/log_editor_model.dart';
import 'package:app/ui/tracking/widgets/tracking_fields_form.dart';
import 'package:app/ui/tracking/widgets/tracking_surface.dart';

class ActivityLogView extends StatefulWidget {
  const ActivityLogView({super.key, required this.model});
  final LogEditorModel model;
  @override
  State<ActivityLogView> createState() => _ActivityLogViewState();
}

class _ActivityLogViewState extends State<ActivityLogView> {
  final _timeError = GlobalKey();
  LogEditorModel get model => widget.model;

  Future<void> close() async {
    if (await confirmTrackingDiscard(context, model.dirty) && mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> save() async {
    if (await model.save()) {
      if (mounted) Navigator.pop(context);
      return;
    }
    // Field errors are focused by the form; time errors sit above it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_timeError.currentContext case final target?) {
        Scrollable.ensureVisible(target, alignment: .5);
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final l = TrackingStrings.of(context);
      return TrackingSurface(
        title: l.text(model.original == null ? 'record' : 'edit'),
        busy: model.busy,
        dirty: model.dirty,
        onClose: close,
        maxWidth: 560,
        footer: FilledButton(
          onPressed: model.busy ? null : save,
          child: model.busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(l.text('save')),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SessionTimeInput(model: model, errorKey: _timeError),
            const SizedBox(height: 16),
            TrackingFieldsForm(model: model),
          ],
        ),
      );
    },
  );
}

/// When the session happened: its start and, for timed types, its finish.
class _SessionTimeInput extends StatelessWidget {
  const _SessionTimeInput({required this.model, required this.errorKey});
  final LogEditorModel model;
  final Key errorKey;

  @override
  Widget build(BuildContext context) {
    final l = TrackingStrings.of(context), theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final heading = theme.textTheme.titleSmall;
    final now = model.owner.clock().toLocal();
    final finish = model.finish, periods = model.segments;
    final errors = model.errors;
    final error =
        errors['finish'] ?? errors['segments'] ?? errors['recordedAt'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.text(model.durationId == null ? 'date' : 'start'),
          style: heading,
        ),
        _MomentInput(
          value: model.recordedAt,
          now: now,
          icon: Icons.calendar_month_outlined,
          onChanged: model.changeDate,
        ),
        if (model.offersFinish) ...[
          const SizedBox(height: 8),
          if (finish == null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(l.text('addFinish')),
                onPressed: () async {
                  final start = model.recordedAt;
                  final time = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay.fromDateTime(start),
                  );
                  if (time != null) {
                    model.changeFinish(_atTime(start, time));
                  }
                },
              ),
            )
          else ...[
            Text(l.text('sessionFinish'), style: heading),
            _MomentInput(
              value: finish,
              now: now,
              icon: Icons.event_available_outlined,
              onChanged: model.changeFinish,
              trailing: IconButton(
                tooltip: l.text('removeFinish'),
                icon: const Icon(Icons.close),
                onPressed: () => model.changeFinish(null),
              ),
            ),
          ],
        ] else if (periods.length > 1) ...[
          const SizedBox(height: 8),
          Text(
            l.periods(
              periods.length,
              '${localizations.formatMediumDate(periods.last.end.toLocal())} '
              '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(periods.last.end.toLocal()))}',
            ),
            style: theme.textTheme.bodySmall,
          ),
        ],
        if ((model.showErrors || model.dirty) && error != null)
          Semantics(
            key: errorKey,
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l.error(error),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ),
      ],
    );
  }
}

/// Date and time buttons for one instant of the session.
class _MomentInput extends StatelessWidget {
  const _MomentInput({
    required this.value,
    required this.now,
    required this.icon,
    required this.onChanged,
    this.trailing,
  });
  final DateTime value, now;
  final IconData icon;
  final ValueChanged<DateTime> onChanged;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return Wrap(
      spacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TextButton.icon(
          icon: Icon(icon),
          label: Text(localizations.formatMediumDate(value)),
          onPressed: () async {
            final date = await showDatePicker(
              context: context,
              // A moved session may already lie past the last selectable day.
              initialDate: value.isAfter(now) ? now : value,
              firstDate: DateTime(1900),
              lastDate: now,
            );
            if (date != null) {
              onChanged(
                value.copyWith(
                  year: date.year,
                  month: date.month,
                  day: date.day,
                ),
              );
            }
          },
        ),
        TextButton.icon(
          icon: const Icon(Icons.schedule),
          label: Text(
            localizations.formatTimeOfDay(TimeOfDay.fromDateTime(value)),
          ),
          onPressed: () async {
            final time = await showTimePicker(
              context: context,
              initialTime: TimeOfDay.fromDateTime(value),
            );
            if (time != null) onChanged(_atTime(value, time));
          },
        ),
        ?trailing,
      ],
    );
  }
}

DateTime _atTime(DateTime day, TimeOfDay time) =>
    DateTime(day.year, day.month, day.day, time.hour, time.minute);
