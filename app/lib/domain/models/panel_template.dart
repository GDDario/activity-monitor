import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/task_tracking.dart';

/// The question a template answers. Only the offer of templates shows it.
enum TemplateGroup { direction, management, dayToDay, subject }

class PanelTemplate {
  const PanelTemplate(this.key, this.group, this.period, this._definitions);
  final String key;
  final TemplateGroup group;
  final IndicatorPeriod period;
  final List<_Definition> _definitions;

  List<Indicator> buildIndicators(String Function() newId) => [
    for (final d in _definitions)
      Indicator(
        id: newId(),
        measure: d.measure,
        source: d.source,
        view: d.view,
        period: d.period,
        wide: d.wide,
        fieldTypeId: d.fieldTypeId,
        fieldId: d.fieldId,
      ),
  ];
}

class _Definition {
  const _Definition(
    this.measure, {
    this.source = const IndicatorSource.everything(),
    this.view = IndicatorView.number,
    this.period,
    this.wide = false,
    this.fieldTypeId,
    this.fieldId,
  });
  final IndicatorMeasure measure;
  final IndicatorSource source;
  final IndicatorView view;
  final IndicatorPeriod? period;
  final bool wide;
  final String? fieldTypeId, fieldId;
}

const _book = IndicatorSource.type(builtinBookTypeId);
const panelTemplates = <PanelTemplate>[
  PanelTemplate('strategy', TemplateGroup.direction, IndicatorPeriod.quarter, [
    _Definition(
      IndicatorMeasure.goalsReached,
      view: IndicatorView.list,
      wide: true,
    ),
    _Definition(IndicatorMeasure.goalsReached),
    _Definition(
      IndicatorMeasure.completionRate,
      view: IndicatorView.overTime,
      wide: true,
    ),
    _Definition(
      IndicatorMeasure.trackedTime,
      view: IndicatorView.ranking,
      wide: true,
    ),
    _Definition(
      IndicatorMeasure.completedTasks,
      view: IndicatorView.overTime,
      wide: true,
      period: IndicatorPeriod.year,
    ),
  ]),
  PanelTemplate(
    'weeklyReview',
    TemplateGroup.management,
    IndicatorPeriod.week,
    [
      _Definition(
        IndicatorMeasure.completionRate,
        view: IndicatorView.overTime,
        wide: true,
      ),
      _Definition(IndicatorMeasure.completedTasks),
      _Definition(
        IndicatorMeasure.trackedTime,
        view: IndicatorView.overTime,
        wide: true,
      ),
      _Definition(
        IndicatorMeasure.completedTasks,
        view: IndicatorView.ranking,
        wide: true,
      ),
      _Definition(
        IndicatorMeasure.overdueTasks,
        view: IndicatorView.ranking,
        wide: true,
      ),
      _Definition(
        IndicatorMeasure.goalsReached,
        view: IndicatorView.list,
        wide: true,
      ),
    ],
  ),
  PanelTemplate('operations', TemplateGroup.dayToDay, IndicatorPeriod.day, [
    _Definition(IndicatorMeasure.openTasks),
    _Definition(
      IndicatorMeasure.overdueTasks,
      view: IndicatorView.list,
      wide: true,
    ),
    _Definition(IndicatorMeasure.completionRate, view: IndicatorView.progress),
    _Definition(IndicatorMeasure.completedTasks),
    _Definition(IndicatorMeasure.trackedTime),
    _Definition(
      IndicatorMeasure.completionRate,
      view: IndicatorView.progress,
      period: IndicatorPeriod.week,
    ),
  ]),
  PanelTemplate('overview', TemplateGroup.subject, IndicatorPeriod.week, [
    _Definition(IndicatorMeasure.completedTasks),
    _Definition(IndicatorMeasure.completionRate, view: IndicatorView.progress),
    _Definition(IndicatorMeasure.trackedTime),
    _Definition(IndicatorMeasure.activeDays),
    _Definition(
      IndicatorMeasure.trackedTime,
      view: IndicatorView.overTime,
      wide: true,
    ),
    _Definition(
      IndicatorMeasure.completedTasks,
      view: IndicatorView.ranking,
      wide: true,
    ),
    _Definition(
      IndicatorMeasure.goalsReached,
      view: IndicatorView.list,
      wide: true,
    ),
  ]),
  PanelTemplate('reading', TemplateGroup.subject, IndicatorPeriod.month, [
    _Definition(
      IndicatorMeasure.field,
      source: _book,
      fieldTypeId: builtinBookTypeId,
      fieldId: builtinBookCurrentPageFieldId,
    ),
    _Definition(IndicatorMeasure.trackedTime, source: _book),
    _Definition(IndicatorMeasure.sessions, source: _book),
    _Definition(IndicatorMeasure.activeDays, source: _book),
    _Definition(
      IndicatorMeasure.field,
      source: _book,
      fieldTypeId: builtinBookTypeId,
      fieldId: builtinBookCurrentPageFieldId,
      view: IndicatorView.overTime,
      wide: true,
    ),
    _Definition(
      IndicatorMeasure.field,
      source: _book,
      fieldTypeId: builtinBookTypeId,
      fieldId: builtinBookCurrentPageFieldId,
      view: IndicatorView.ranking,
      wide: true,
    ),
  ]),
  PanelTemplate('focusAndStudy', TemplateGroup.subject, IndicatorPeriod.week, [
    _Definition(IndicatorMeasure.trackedTime),
    _Definition(IndicatorMeasure.sessions),
    _Definition(IndicatorMeasure.activeDays),
    _Definition(
      IndicatorMeasure.trackedTime,
      view: IndicatorView.overTime,
      wide: true,
    ),
    _Definition(
      IndicatorMeasure.trackedTime,
      view: IndicatorView.ranking,
      wide: true,
    ),
    _Definition(
      IndicatorMeasure.trackedTime,
      source: IndicatorSource.type(builtinStudyTypeId),
    ),
  ]),
  PanelTemplate('goals', TemplateGroup.subject, IndicatorPeriod.month, [
    _Definition(IndicatorMeasure.goalsReached),
    _Definition(
      IndicatorMeasure.goalsReached,
      view: IndicatorView.list,
      wide: true,
    ),
    _Definition(IndicatorMeasure.completedTasks),
    _Definition(IndicatorMeasure.trackedTime),
  ]),
];

PanelTemplate panelTemplate(String key) =>
    panelTemplates.singleWhere((template) => template.key == key);

List<PanelTemplate> templatesIn(TemplateGroup group) => [
  for (final template in panelTemplates)
    if (template.group == group) template,
];
