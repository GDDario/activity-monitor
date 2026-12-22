import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/value_objects/time_segment.dart';
import 'package:app/ui/tracking/view_models/tracking_form_model.dart';
import 'package:app/ui/tracking/view_models/tracking_view_model.dart';

class LogEditorModel extends TrackingFormModel {
  /// Edits [original], or records a new log; a new log takes [id] when given,
  /// as the log of a focus session does (REQ-GOL-013).
  LogEditorModel(this.owner, {this.original, String? id})
    : id = original?.id ?? id ?? owner.newId(),
      recordedAt =
          original?.recordedAt.toLocal() ?? _toMinute(owner.clock().toLocal()),
      super(
        type: original?.type ?? owner.detail!.setup.type,
        scope: FieldScope.log,
        values: original?.values ?? initialLogValues(owner.detail!.setup),
      ) {
    final stored = original?.segments ?? const [];
    if (offersFinish && stored.isNotEmpty) {
      finish = stored.single.end.toLocal();
    }
    _durationFollowsSpan =
        _duration == null ||
        stored.length == 1 && _duration == secondsOf(stored.single.duration);
  }
  final TrackingViewModel owner;
  final ActivityLog? original;
  final String id;

  /// The session start.
  DateTime recordedAt;
  DateTime? finish;

  /// Whether the user picked the start; until then a new entry starts at now
  /// minus its duration (REQ-GOL-006).
  bool _startPicked = false;

  /// Whether the duration is still the default, finish minus start.
  late bool _durationFollowsSpan;

  String? get durationId => type.sessionDurationField?.id;

  /// A finish describes one continuous period, so it cannot replace the several
  /// periods of a stored session.
  bool get offersFinish =>
      durationId != null && (original?.segments.length ?? 0) < 2;

  /// The time periods that saving would store (REQ-GOL-005).
  List<TimeSegment> get segments {
    if (!offersFinish) {
      final stored = original?.segments ?? const [];
      if (stored.isEmpty) return const [];
      final offset = recordedAt.difference(original!.recordedAt);
      return [for (final s in stored) s.shiftedBy(offset)];
    }
    if (finish case final end?) {
      return end.isAfter(recordedAt)
          ? [TimeSegment(recordedAt, end)]
          : const [];
    }
    final duration = _duration;
    if (duration == null || duration <= 0 || _endsInFuture) return const [];
    final length = Duration(
      microseconds: (duration * Duration.microsecondsPerSecond).ceil(),
    );
    return [TimeSegment(recordedAt, recordedAt.add(length))];
  }

  num? get _duration {
    final value = values[durationId];
    return value is num && value.isFinite ? value : null;
  }

  bool get _endsInFuture {
    final now = owner.clock();
    if (!offersFinish) {
      final stored = segments;
      return stored.isNotEmpty && stored.last.end.isAfter(now);
    }
    if (finish case final end?) return end.isAfter(now);
    // Compared in seconds: a huge duration has no representable end instant.
    final duration = _duration;
    return duration != null && duration > secondsOf(now.difference(recordedAt));
  }

  void changeDate(DateTime date) {
    if (busy) return;
    // Moving the start of a stored session moves its time with it
    // (REQ-GOL-010).
    if (original?.segments.length == 1) {
      finish = finish?.add(date.difference(recordedAt));
    }
    recordedAt = date;
    _startPicked = true;
    _followSpan();
    changed();
  }

  void changeFinish(DateTime? date) {
    if (busy || !offersFinish) return;
    finish = date;
    _followSpan();
    changed();
  }

  void _followSpan() {
    final end = finish;
    if (end == null || !_durationFollowsSpan) return;
    fill(
      durationId!,
      end.isAfter(recordedAt) ? secondsOf(end.difference(recordedAt)) : null,
    );
  }

  @override
  void set(String id, Object? value) {
    if (!busy && id == durationId) _durationFollowsSpan = value == null;
    super.set(id, value);
    if (!busy && id == durationId) _followDuration();
  }

  void _followDuration() {
    if (original != null || _startPicked || finish != null) return;
    final now = owner.clock().toLocal();
    final seconds = _duration;
    final earlier = seconds == null || seconds <= 0
        ? Duration.zero
        : Duration(
            microseconds: (seconds * Duration.microsecondsPerSecond)
                .clamp(0, Duration.microsecondsPerDay * 365 * 100)
                .ceil(),
          );
    recordedAt = _toMinute(now.subtract(earlier));
  }

  @override
  Map<String, String> get errors {
    final errors = {...super.errors};
    if (finish case final end? when !end.isAfter(recordedAt)) {
      errors['finish'] = 'finishBeforeStart';
    } else if (recordedAt.isAfter(owner.clock())) {
      errors['recordedAt'] = 'futureTime';
    } else if (_endsInFuture) {
      errors['segments'] = 'futureTime';
    } else if ((_duration, segments)
        case (final duration?, final periods && [_, ...])
        when duration > _span(periods)) {
      errors[durationId!] = 'durationExceedsSpan';
    }
    return errors;
  }

  Future<bool> save() => submit((values) async {
    final periods = segments;
    await owner.saveLog(
      ActivityLog(
        id: id,
        taskId: owner.detail!.id,
        recordedAt: recordedAt,
        type: type,
        values: {
          ...values,
          if (durationId case final field?
              when periods.isNotEmpty && values[field] == null)
            field: _span(periods),
        },
        segments: periods,
        revision: original?.revision ?? 0,
        occurrenceId: original?.occurrenceId,
      ),
      expected: original?.revision,
    );
  });
}

/// Pickers work in whole minutes, so a new session starts on one.
DateTime _toMinute(DateTime t) =>
    DateTime(t.year, t.month, t.day, t.hour, t.minute);

/// The total length of [segments] in seconds, gaps excluded.
num _span(List<TimeSegment> segments) =>
    secondsOf(segments.fold(Duration.zero, (total, s) => total + s.duration));
