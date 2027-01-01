import 'package:app/domain/value_objects/bounded_text.dart';

enum IndicatorMeasure {
  completedTasks,
  completionRate,
  trackedTime,
  sessions,
  activeDays,
  openTasks,
  overdueTasks,
  field,
  goalsReached,
  goal,
}

enum IndicatorView { number, overTime, ranking, progress, list }

enum IndicatorPeriod { day, week, month, quarter, year }

enum IndicatorSourceKind { everything, type, task, goal, tag }

class IndicatorSource {
  const IndicatorSource.everything()
    : kind = IndicatorSourceKind.everything,
      id = null;
  const IndicatorSource.type(this.id) : kind = IndicatorSourceKind.type;
  const IndicatorSource.task(this.id) : kind = IndicatorSourceKind.task;
  const IndicatorSource.goal(this.id) : kind = IndicatorSourceKind.goal;
  const IndicatorSource.tag(this.id) : kind = IndicatorSourceKind.tag;
  final IndicatorSourceKind kind;
  final String? id;

  @override
  bool operator ==(Object other) =>
      other is IndicatorSource && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

bool requiresWideIndicator(IndicatorView view) => switch (view) {
  IndicatorView.overTime || IndicatorView.ranking || IndicatorView.list => true,
  _ => false,
};

Set<IndicatorView> viewsFor(IndicatorMeasure measure, IndicatorSource source) {
  final views = {IndicatorView.number};
  final additive = {
    IndicatorMeasure.completedTasks,
    IndicatorMeasure.trackedTime,
    IndicatorMeasure.sessions,
    IndicatorMeasure.field,
  }.contains(measure);
  // A goal also needs to repeat, which its source alone does not say.
  if (additive ||
      measure == IndicatorMeasure.completionRate ||
      measure == IndicatorMeasure.goal) {
    views.add(IndicatorView.overTime);
  }
  if (additive && source.kind != IndicatorSourceKind.task) {
    views.add(IndicatorView.ranking);
  }
  if ({
    IndicatorMeasure.completionRate,
    IndicatorMeasure.goalsReached,
    IndicatorMeasure.goal,
  }.contains(measure)) {
    views.add(IndicatorView.progress);
  }
  if (measure == IndicatorMeasure.goalsReached) views.add(IndicatorView.list);
  if (measure == IndicatorMeasure.openTasks ||
      measure == IndicatorMeasure.overdueTasks) {
    views.add(IndicatorView.list);
    if (source.kind != IndicatorSourceKind.task) {
      views.add(IndicatorView.ranking);
    }
  }
  return Set.unmodifiable(views);
}

class IndicatorValidationException implements Exception {
  IndicatorValidationException(Map<String, String> fields)
    : fields = Map.unmodifiable(fields);
  final Map<String, String> fields;
}

class Indicator {
  factory Indicator({
    required String id,
    required IndicatorMeasure measure,
    required IndicatorSource source,
    required IndicatorView view,
    IndicatorPeriod? period,
    bool wide = false,
    String? name,
    String? fieldTypeId,
    String? fieldId,
  }) {
    final errors = <String, String>{};
    String? validName;
    if (name != null) {
      try {
        validName = boundedText(name, 60);
      } on ArgumentError {
        errors['name'] = 'invalid';
      }
    }
    if (id.trim().isEmpty || id.contains('\u0000')) errors['id'] = 'invalid';
    final validSource = switch (measure) {
      IndicatorMeasure.field =>
        source.kind == IndicatorSourceKind.type ||
            source.kind == IndicatorSourceKind.task,
      IndicatorMeasure.goalsReached =>
        source.kind == IndicatorSourceKind.everything,
      IndicatorMeasure.goal => source.kind == IndicatorSourceKind.goal,
      _ => source.kind != IndicatorSourceKind.goal,
    };
    if (!validSource ||
        (source.kind != IndicatorSourceKind.everything &&
            (source.id == null ||
                source.id!.trim().isEmpty ||
                source.id!.contains('\u0000')))) {
      errors['source'] = 'invalid';
    }
    for (final entry in {
      'fieldTypeId': fieldTypeId,
      'fieldId': fieldId,
    }.entries) {
      if (measure == IndicatorMeasure.field) {
        if (entry.value == null ||
            entry.value!.trim().isEmpty ||
            entry.value!.contains('\u0000')) {
          errors[entry.key] = 'required';
        }
      } else if (entry.value != null) {
        errors[entry.key] = 'notAllowed';
      }
    }
    if (measure == IndicatorMeasure.field &&
        source.kind == IndicatorSourceKind.type &&
        source.id != fieldTypeId) {
      errors['source'] = 'invalid';
    }
    if (!viewsFor(measure, source).contains(view)) errors['view'] = 'invalid';
    if (requiresWideIndicator(view) && !wide) {
      errors['wide'] = 'required';
    }
    if (view == IndicatorView.overTime && period == IndicatorPeriod.day) {
      errors['period'] = 'invalid';
    }
    if (errors.isNotEmpty) throw IndicatorValidationException(errors);
    return Indicator._(
      id,
      measure,
      source,
      view,
      period,
      wide,
      validName,
      fieldTypeId,
      fieldId,
    );
  }
  const Indicator._(
    this.id,
    this.measure,
    this.source,
    this.view,
    this.period,
    this.wide,
    this.name,
    this.fieldTypeId,
    this.fieldId,
  );
  final String id;
  final IndicatorMeasure measure;
  final IndicatorSource source;
  final IndicatorView view;
  final IndicatorPeriod? period;
  final bool wide;
  final String? name, fieldTypeId, fieldId;
}

class IndicatorPanel {
  static const indicatorLimit = 24;

  factory IndicatorPanel({
    required String id,
    required String name,
    required IndicatorPeriod period,
    List<Indicator> indicators = const [],
    int revision = 0,
  }) {
    final errors = <String, String>{};
    String? validName;
    try {
      validName = boundedText(name, 60);
    } on ArgumentError {
      errors['name'] = 'invalid';
    }
    if (id.trim().isEmpty || id.contains('\u0000')) errors['id'] = 'invalid';
    if (revision < 0) errors['revision'] = 'invalid';
    if (indicators.length > indicatorLimit) {
      errors['indicators'] = 'tooMany';
    } else if (indicators.map((i) => i.id).toSet().length !=
        indicators.length) {
      errors['indicators'] = 'duplicate';
    }
    if (errors.isNotEmpty) throw IndicatorValidationException(errors);
    return IndicatorPanel._(
      id,
      validName!,
      period,
      List.unmodifiable(indicators),
      revision,
    );
  }
  const IndicatorPanel._(
    this.id,
    this.name,
    this.period,
    this.indicators,
    this.revision,
  );
  final String id, name;
  final IndicatorPeriod period;
  final List<Indicator> indicators;
  final int revision;
}
