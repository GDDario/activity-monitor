import 'package:app/domain/value_objects/bounded_text.dart';
import 'package:app/domain/value_objects/goal_id.dart';
import 'package:app/domain/value_objects/goal_period.dart';
import 'package:app/domain/value_objects/goal_title.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/task_id.dart';

export 'package:app/domain/value_objects/goal_period.dart' show GoalCadence;

/// What a goal counts (REQ-GOL-017).
enum GoalMeasureKind {
  time,
  sessions,
  activeDays,
  occurrences,
  metric,
  completionRate,
  level,
  finishedTasks,
}

enum GoalDirection { atLeast, atMost }

enum GoalReading { latest, best }

/// Stored lifecycle states; period results are always calculated
/// (REQ-GOL-025).
enum GoalState { active, paused, archived }

/// A [manual] break always has an end; a [pause] stays open until resumed.
enum GoalBreakKind { manual, pause }

class GoalMeasure {
  const GoalMeasure(
    this.kind, {
    this.unit,
    this.direction = GoalDirection.atLeast,
    this.reading,
  });
  final GoalMeasureKind kind;
  final GoalDirection direction;
  final GoalReading? reading;

  /// Unit text shared by the chosen metrics or used by a level. Empty for
  /// metrics without a unit.
  final String? unit;
}

class GoalTaskLink {
  const GoalTaskLink(this.taskId, {this.metricId});
  final TaskId taskId;

  /// The task's chosen metric, for metric and level goals.
  final String? metricId;
}

/// A target and the date it applies from. Time targets are in seconds.
class GoalTarget {
  const GoalTarget(this.effectiveFrom, this.target);
  final LocalDate effectiveFrom;
  final double target;
}

/// Dates that do not count against a goal.
class GoalBreak {
  const GoalBreak({
    required this.id,
    required this.kind,
    required this.from,
    this.until,
  });
  final String id;
  final GoalBreakKind kind;
  final LocalDate from;

  /// Last day of the break, included; `null` for an open pause.
  final LocalDate? until;
}

/// Why a goal is invalid, as a code per field. List entries are addressed by
/// their position in the supplied list, such as `targets.1`.
class GoalValidationException implements Exception {
  GoalValidationException(Map<String, String> fields)
    : fields = Map.unmodifiable(fields);
  final Map<String, String> fields;
}

/// A measurable goal over linked tasks (REQ-GOL-016 to REQ-GOL-025).
class Goal {
  /// Throws a [GoalValidationException] naming every invalid field.
  ///
  /// Each target is moved to the start of the period containing its date and
  /// targets are ordered by that date.
  factory Goal({
    required GoalId id,
    required String title,
    String? description,
    required GoalMeasure measure,
    required GoalCadence cadence,
    required LocalDate startDate,
    LocalDate? endDate,
    GoalState state = GoalState.active,
    LocalDate? archivedOn,
    int revision = 0,
    required List<GoalTaskLink> tasks,
    String? sourceTypeId,
    String? sourceFieldId,
    required List<GoalTarget> targets,
    List<GoalBreak> breaks = const [],
  }) {
    final errors = <String, String>{};
    GoalTitle? validTitle;
    try {
      validTitle = GoalTitle(title);
    } on ArgumentError {
      errors['title'] = 'invalid';
    }
    if (description != null && !_fits(description, 10000)) {
      errors['description'] = 'invalid';
    }
    if (revision < 0) errors['revision'] = 'invalid';
    _validateMeasure(measure, tasks, sourceTypeId, sourceFieldId, errors);
    if (endDate != null) {
      if (cadence != GoalCadence.fixed) {
        errors['endDate'] = 'notAllowed';
      } else if (endDate.compareTo(startDate) <= 0) {
        errors['endDate'] = 'notAfterStart';
      }
    }
    final dated = [
      for (final t in targets)
        GoalTarget(_periodStart(cadence, startDate, t.effectiveFrom), t.target),
    ];
    _validateTargets(measure.kind, dated, errors);
    _validateBreaks(breaks, errors);
    if (errors.isNotEmpty) throw GoalValidationException(errors);
    dated.sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
    return Goal._(
      id: id,
      title: validTitle!,
      description: description,
      measure: measure,
      cadence: cadence,
      startDate: startDate,
      endDate: endDate,
      state: state,
      archivedOn: archivedOn,
      revision: revision,
      tasks: List.unmodifiable(tasks),
      sourceTypeId: sourceTypeId,
      sourceFieldId: sourceFieldId,
      targets: List.unmodifiable(dated),
      breaks: List.unmodifiable(breaks),
    );
  }

  const Goal._({
    required this.id,
    required this.title,
    required this.description,
    required this.measure,
    required this.cadence,
    required this.startDate,
    required this.endDate,
    required this.state,
    required this.archivedOn,
    required this.revision,
    required this.tasks,
    required this.sourceTypeId,
    required this.sourceFieldId,
    required this.targets,
    required this.breaks,
  });

  final GoalId id;
  final GoalTitle title;
  final String? description;
  final GoalMeasure measure;
  final GoalCadence cadence;
  final LocalDate startDate;

  /// Last day of a fixed goal, if it has one.
  final LocalDate? endDate;
  final GoalState state;

  /// The day the goal was archived; its history ends there (REQ-GOL-025).
  /// `null` unless archived.
  final LocalDate? archivedOn;
  final int revision;
  final List<GoalTaskLink> tasks;
  final String? sourceTypeId;
  final String? sourceFieldId;

  /// Target revisions, oldest first.
  final List<GoalTarget> targets;
  final List<GoalBreak> breaks;

  /// This goal with some parts replaced, validated like a new one.
  Goal copyWith({
    GoalState? state,
    LocalDate? archivedOn,
    bool clearArchivedOn = false,
    List<GoalTaskLink>? tasks,
    List<GoalTarget>? targets,
    List<GoalBreak>? breaks,
  }) => Goal(
    id: id,
    title: title.value,
    description: description,
    measure: measure,
    cadence: cadence,
    startDate: startDate,
    endDate: endDate,
    state: state ?? this.state,
    archivedOn: clearArchivedOn ? null : archivedOn ?? this.archivedOn,
    revision: revision,
    tasks: tasks ?? this.tasks,
    sourceTypeId: sourceTypeId,
    sourceFieldId: sourceFieldId,
    targets: targets ?? this.targets,
    breaks: breaks ?? this.breaks,
  );

  /// This goal with [target] applying from the start of the period containing
  /// [changedOn], or from the first period for a change before the goal starts
  /// (REQ-GOL-023). Replaces an earlier revision of that period.
  Goal reviseTarget(double target, LocalDate changedOn) {
    final from = _periodStart(
      cadence,
      startDate,
      changedOn.compareTo(startDate) < 0 ? startDate : changedOn,
    );
    return copyWith(
      targets: [
        ...targets.where((t) => t.effectiveFrom != from),
        GoalTarget(from, target),
      ],
    );
  }
}

/// A fixed goal is a single period beginning on its start date.
LocalDate _periodStart(
  GoalCadence cadence,
  LocalDate startDate,
  LocalDate date,
) => cadence == GoalCadence.fixed
    ? startDate
    : GoalPeriod.containing(cadence, date).range.start;

bool _fits(String text, int limit) {
  try {
    boundedText(text, limit, trim: false, allowBlank: true);
    return true;
  } on ArgumentError {
    return false;
  }
}

void _validateMeasure(
  GoalMeasure measure,
  List<GoalTaskLink> tasks,
  String? sourceTypeId,
  String? sourceFieldId,
  Map<String, String> errors,
) {
  final level = measure.kind == GoalMeasureKind.level;
  final metric = measure.kind == GoalMeasureKind.metric || level;
  if ((measure.kind == GoalMeasureKind.completionRate ||
          measure.kind == GoalMeasureKind.finishedTasks) &&
      measure.direction != GoalDirection.atLeast) {
    errors['direction'] = 'notAllowed';
  }
  if (level && measure.reading == null) errors['reading'] = 'required';
  if (!level && measure.reading != null) errors['reading'] = 'notAllowed';
  if (sourceTypeId != null && (sourceTypeId.trim().isEmpty || level)) {
    errors['source'] = 'invalid';
  }
  if (sourceTypeId != null && tasks.isNotEmpty || level && tasks.length > 1) {
    errors['tasks'] = 'notAllowed';
  }
  if (measure.kind == GoalMeasureKind.metric && sourceTypeId != null) {
    if (sourceFieldId == null || sourceFieldId.trim().isEmpty) {
      errors['sourceField'] = 'required';
    }
  } else if (sourceFieldId != null) {
    errors['sourceField'] = 'notAllowed';
  }
  final unit = measure.unit;
  if (metric && unit == null) {
    errors['unit'] = 'required';
  } else if (!metric && unit != null) {
    errors['unit'] = 'notAllowed';
  } else if (unit != null && !_fits(unit, 32)) {
    errors['unit'] = 'invalid';
  }
  // No task is required here: a stored goal may have lost all of them.
  if (tasks.map((t) => t.taskId).toSet().length != tasks.length) {
    errors['tasks'] = 'duplicate';
  }
  for (final (i, task) in tasks.indexed) {
    if (metric && (task.metricId?.trim().isEmpty ?? true)) {
      errors['tasks.$i.metric'] = 'required';
      if (level) errors['tasks'] = 'metricRequired';
    } else if (!metric && task.metricId != null) {
      errors['tasks.$i.metric'] = 'notAllowed';
      if (measure.kind == GoalMeasureKind.completionRate ||
          measure.kind == GoalMeasureKind.finishedTasks) {
        errors['tasks'] = 'metricNotAllowed';
      }
    }
  }
}

void _validateTargets(
  GoalMeasureKind kind,
  List<GoalTarget> targets,
  Map<String, String> errors,
) {
  final whole =
      kind == GoalMeasureKind.sessions ||
      kind == GoalMeasureKind.activeDays ||
      kind == GoalMeasureKind.occurrences ||
      kind == GoalMeasureKind.finishedTasks;
  if (targets.isEmpty) {
    errors['targets'] = 'required';
  } else if (targets.map((t) => t.effectiveFrom).toSet().length !=
      targets.length) {
    errors['targets'] = 'duplicate';
  }
  for (final (i, t) in targets.indexed) {
    if (!t.target.isFinite || t.target <= 0) {
      errors['targets.$i'] = 'invalid';
    } else if (kind == GoalMeasureKind.completionRate &&
        (t.target < 1 || t.target > 100)) {
      errors['targets.$i'] = 'invalid';
    } else if (whole && t.target != t.target.roundToDouble()) {
      errors['targets.$i'] = 'notWhole';
    }
  }
}

void _validateBreaks(List<GoalBreak> breaks, Map<String, String> errors) {
  for (final (i, b) in breaks.indexed) {
    final until = b.until;
    if (b.id.isEmpty || b.id.contains('\u0000')) {
      errors['breaks.$i'] = 'invalid';
    } else if (until == null) {
      if (b.kind != GoalBreakKind.pause) errors['breaks.$i'] = 'endRequired';
    } else if (until.compareTo(b.from) < 0) {
      errors['breaks.$i'] = 'endBeforeStart';
    }
  }
  if (breaks.map((b) => b.id).toSet().length != breaks.length) {
    errors['breaks'] = 'duplicate';
  } else if (breaks
          .where((b) => b.kind == GoalBreakKind.pause && b.until == null)
          .length >
      1) {
    errors['breaks'] = 'multipleOpenPauses';
  }
}
