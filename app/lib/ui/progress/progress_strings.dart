import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/goal_suggestions.dart';
import 'package:app/domain/use_cases/goal_task_compatibility.dart';
import 'package:app/domain/use_cases/measure_goal.dart';
import 'package:app/domain/value_objects/goal_title.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/tracking/widgets/task_history_table.dart';

class ProgressStrings {
  const ProgressStrings(this.pt, this.material);
  final bool pt;

  /// Formats numbers and dates for the locale.
  final MaterialLocalizations material;
  static ProgressStrings of(BuildContext context) => ProgressStrings(
    Localizations.localeOf(context).languageCode == 'pt',
    MaterialLocalizations.of(context),
  );
  String tr(String en, String br) => pt ? br : en;

  String get phrase =>
      tr('Your rhythm over time', 'Seu ritmo ao longo do tempo');
  String get newGoal => tr('New goal', 'Nova meta');
  String get firstGoalTitle =>
      tr('Set your first goal', 'Crie sua primeira meta');
  String get firstGoalBody => tr(
    'Choose something you want to give time or attention to, and follow its rhythm here.',
    'Escolha algo a que queira dedicar tempo ou atenção e acompanhe o ritmo aqui.',
  );
  String get noCurrentTitle => tr('No current goals', 'Nenhuma meta atual');
  String get noCurrentBody => tr(
    'Create a goal whenever you are ready for the next one.',
    'Crie uma meta quando quiser começar a próxima.',
  );
  String get unavailable => tr(
    'Goals are unavailable right now.',
    'As metas não estão disponíveis agora.',
  );
  String archivedOf(GoalCadence value) => '$archived, ${cadence(value)}';
  String get retry => tr('Try again', 'Tentar novamente');
  String get loading => tr('Loading goals', 'Carregando metas');
  String showArchived(int count) => tr(
    'Show archived goals (${number(count)})',
    'Mostrar metas arquivadas (${number(count)})',
  );
  String get hideArchived =>
      tr('Hide archived goals', 'Ocultar metas arquivadas');
  String get archived => tr('Archived', 'Arquivada');
  String get paused => tr('Paused', 'Pausada');
  String get noTasks => tr('No linked tasks', 'Nenhuma tarefa vinculada');
  String get noTarget =>
      tr('No target for this period', 'Sem alvo neste período');
  String get noReading => tr('No reading', 'Sem leitura');
  String get overlap => tr(
    'Some goals overlap. Shared activity counts only once.',
    'Algumas metas se sobrepõem. A atividade compartilhada conta uma única vez.',
  );
  String starts(LocalDate date) =>
      tr('Starts ${day(date)}', 'Começa em ${day(date)}');

  String cadence(GoalCadence cadence) => switch (cadence) {
    GoalCadence.week => tr('Weekly', 'Semanal'),
    GoalCadence.month => tr('Monthly', 'Mensal'),
    GoalCadence.quarter => tr('Quarterly', 'Trimestral'),
    GoalCadence.year => tr('Yearly', 'Anual'),
    GoalCadence.fixed => tr('Fixed dates', 'Datas definidas'),
  };

  String result(GoalResult result) => switch (result) {
    GoalResult.inProgress => tr('In progress', 'Em andamento'),
    GoalResult.met => tr('Met', 'Alcançada'),
    GoalResult.exceeded => tr('Exceeded', 'Superada'),
    GoalResult.notMet => tr('Needs attention', 'Pede atenção'),
    GoalResult.onBreak => tr('Break', 'Folga'),
  };

  /// The name of a goal's [unit]. What the user wrote is not translated.
  String unitName(String? unit) => unit == null || unit.isEmpty
      ? noUnit
      : suppliedGoalUnits.contains(unit)
      ? TrackingStrings(pt).text(unit)
      : unit;

  /// Names [units] listed together. A translated one that reads like another
  /// also shows its stored text, and one the user named like the blank unit is
  /// quoted.
  Map<String, String> unitNames(Iterable<String> units) {
    final names = {for (final u in units) u: unitName(u)};
    return {
      for (final MapEntry(key: unit, value: name) in names.entries)
        unit: unit == noUnit && names.containsKey('')
            ? '“$unit”'
            : unit.isNotEmpty &&
                  name != unit &&
                  names.entries.any((e) => e.key != unit && e.value == name)
            ? '$name ($unit)'
            : name,
    };
  }

  /// The headings of the [totals] of one cadence, in their order.
  Map<GoalTotal, String> totalNames(Iterable<GoalTotal> totals) {
    final names = unitNames([
      for (final total in totals)
        if (total.measure == GoalMeasureKind.metric &&
            total.unit != null &&
            total.unit!.isNotEmpty)
          total.unit!,
    ]);
    return {
      for (final item in totals)
        item: total(item.measure, item.unit, namedUnit: names[item.unit]),
    };
  }

  String total(GoalMeasureKind measure, String? unit, {String? namedUnit}) {
    final counted = switch (measure) {
      GoalMeasureKind.time => tr('Time', 'Tempo'),
      GoalMeasureKind.completionRate => tr(
        'Completion rate',
        'Taxa de conclusão',
      ),
      GoalMeasureKind.level => tr('Level', 'Nível'),
      GoalMeasureKind.finishedTasks => tr(
        'Finished tasks',
        'Tarefas finalizadas',
      ),
      GoalMeasureKind.sessions => tr('Sessions', 'Sessões'),
      GoalMeasureKind.activeDays => tr('Active days', 'Dias ativos'),
      GoalMeasureKind.occurrences => tr(
        'Completed occurrences',
        'Ocorrências concluídas',
      ),
      GoalMeasureKind.metric =>
        unit == null || unit.isEmpty
            ? tr('Numeric values', 'Valores numéricos')
            : namedUnit ?? unitName(unit),
    };
    return 'Total · $counted';
  }

  /// What a period reached against its target. The rate of a completion rate
  /// goal is its percentage, which is shown beside it.
  String periodAmount(GoalMeasure measure, GoalPeriodResult period) {
    final planned = period.planned, target = period.target;
    if (period.isLevel) {
      final actual = period.actual;
      if (actual == null) return noReadingInPeriod;
      final reading = levelValue(measure.unit, actual);
      if (target == null) return reading;
      final aim = levelTarget(measure, target);
      return tr('$reading, target $aim', '$reading, alvo $aim');
    }
    if (period.isLimit) {
      final actual = period.actual;
      if (actual == null) return noReading;
      if (target == null) return limitValue(measure, actual);
      // "3 of at most 5 sessions": the noun is said once, with the limit.
      final counted = measure.kind == GoalMeasureKind.time
          ? span(actual)
          : number(actual);
      final limit = limitValue(measure, target);
      return tr('$counted of at most $limit', '$counted de no máximo $limit');
    }
    if (planned == null) {
      return amount(measure.kind, measure.unit, period.actual, target);
    }
    if (planned == 0) return nothingPlanned;
    final counts = plannedCount(period.completed!, planned);
    return target == null
        ? counts
        : tr(
            '$counts, target ${number(target)}%',
            '$counts, alvo ${number(target)}%',
          );
  }

  /// What a bar stands for, in words.
  String barLabel(GoalMeasure measure, GoalPeriodResult period) => [
    periodAmount(measure, period),
    if (period.percent case final value?) percent(value),
    ?limitStanding(measure, period),
  ].join(', ');

  /// How much of a limit is left or was passed while its period is open.
  String? limitStanding(GoalMeasure measure, GoalPeriodResult period) {
    final actual = period.actual, target = period.target;
    if (!period.isLimit ||
        period.isLevel ||
        period.result != GoalResult.inProgress ||
        actual == null ||
        target == null) {
      return null;
    }
    if (actual == target) return tr('At the limit', 'No limite');
    final gap = limitValue(measure, (target - actual).abs());
    if (actual > target) {
      return tr('$gap above the limit', '$gap acima do limite');
    }
    final one = gap == '1' || gap.startsWith('1 ');
    return tr('$gap left', '${one ? 'Resta' : 'Restam'} $gap');
  }

  /// An amount of a limit goal, with time in hours and minutes.
  String limitValue(GoalMeasure measure, double value) =>
      measure.kind == GoalMeasureKind.time
      ? span(value)
      : amount(measure.kind, measure.unit, value, null);

  String span(double seconds) =>
      seconds < 1 ? '0 min' : TrackingStrings(pt).duration(seconds);

  String atMost(String amount) => tr('At most $amount', 'No máximo $amount');

  /// A reading or target of a level, with durations down to the second, since
  /// the levels of two times can differ only there.
  String levelValue(String? unit, double value) {
    if (!isDurationUnit(unit)) {
      return amount(GoalMeasureKind.level, unit, value, null);
    }
    final seconds = value.floor();
    return seconds < 60 || seconds % 60 == 0
        ? span(value)
        : '${span(value)} ${seconds % 60} s';
  }

  /// "78 kg at most", where a level names its target.
  String levelTarget(GoalMeasure measure, double target) {
    final value = levelValue(measure.unit, target);
    return measure.direction == GoalDirection.atMost
        ? tr('$value at most', '$value no máximo')
        : tr('$value at least', '$value no mínimo');
  }

  String get noReadingInPeriod =>
      tr('No reading in this period.', 'Nenhuma leitura neste período.');

  /// A target as its history lists it.
  String revisedTarget(GoalMeasure measure, double target) =>
      measure.kind == GoalMeasureKind.level
      ? '${direction(measure.direction).toLowerCase()} '
            '${levelValue(measure.unit, target)}'
      : measure.direction == GoalDirection.atMost
      ? tr(
          'at most ${limitValue(measure, target)}',
          'no máximo ${limitValue(measure, target)}',
        )
      : amount(measure.kind, measure.unit, target, null);

  /// "At most 78 kg".
  String directedLevel(GoalMeasure measure, double target) =>
      '${direction(measure.direction)} ${levelValue(measure.unit, target)}';

  String direction(GoalDirection direction) => switch (direction) {
    GoalDirection.atLeast => tr('At least', 'No mínimo'),
    GoalDirection.atMost => tr('At most', 'No máximo'),
  };

  String plannedCount(int completed, int planned) =>
      tr('$completed of $planned planned', '$completed de $planned planejadas');

  String get nothingPlanned =>
      tr('Nothing planned in this period.', 'Nada planejado neste período.');

  /// [actual], out of [target] when there is one. Time is given in seconds and
  /// shown in minutes.
  String amount(
    GoalMeasureKind measure,
    String? unit,
    double? actual,
    double? target,
  ) {
    if (actual == null) return noReading;
    String value(double v) =>
        number(measure == GoalMeasureKind.time ? v / 60 : v);
    final counted = target == null
        ? value(actual)
        : '${value(actual)} ${tr('of', 'de')} ${value(target)}';
    final one = (target ?? actual) == 1;
    final noun = switch (measure) {
      GoalMeasureKind.time => 'min',
      GoalMeasureKind.completionRate => '%',
      GoalMeasureKind.level =>
        unit == null || unit.isEmpty ? '' : unitName(unit),
      GoalMeasureKind.finishedTasks =>
        one
            ? tr('finished task', 'tarefa finalizada')
            : tr('finished tasks', 'tarefas finalizadas'),
      GoalMeasureKind.sessions =>
        one ? tr('session', 'sessão') : tr('sessions', 'sessões'),
      GoalMeasureKind.activeDays =>
        one ? tr('active day', 'dia ativo') : tr('active days', 'dias ativos'),
      GoalMeasureKind.occurrences =>
        one ? tr('occurrence', 'ocorrência') : tr('occurrences', 'ocorrências'),
      GoalMeasureKind.metric =>
        unit == null || unit.isEmpty ? '' : unitName(unit),
    };
    return switch (noun) {
      '' => counted,
      '%' => '$counted%',
      _ => '$counted $noun',
    };
  }

  /// Rounds down, so that a target is never shown as reached before it is,
  /// except above 100 %, which stays visibly above.
  String percent(double percent) =>
      '${number(percent > 100 ? percent.ceil() : percent.floor())}%';

  /// Up to two decimals, rounded down; the margin absorbs binary fractions.
  String number(num value) {
    final hundredths = (value * 100 + 1e-6).floor();
    final whole = material.formatDecimal(hundredths ~/ 100);
    final rest = hundredths % 100;
    if (rest == 0) return whole;
    final digits = rest % 10 == 0
        ? '${rest ~/ 10}'
        : rest.toString().padLeft(2, '0');
    return '$whole${pt ? ',' : '.'}$digits';
  }

  // Today card.
  String get thisWeek => tr('This week', 'Esta semana');
  String weekSummary(int met, int total, int inProgress) =>
      '${number(met)} ${tr('of', 'de')} ${number(total)} '
      '${tr('met', total == 1 ? 'alcançada' : 'alcançadas')} · '
      '${number(inProgress)} ${tr('in progress', 'em andamento')}';

  // Goals over a task type.
  String get chosenTasks => tr('Chosen tasks', 'Tarefas escolhidas');
  String get everyTaskOfType =>
      tr('Every task of a type', 'Todas as tarefas de um tipo');
  String get typeLabel => tr('Task type', 'Tipo de tarefa');
  String get laterTasksCount => tr(
    'Tasks created later count too.',
    'As tarefas criadas depois também contam.',
  );
  String get sourceFixed => tr(
    'The source of a saved goal stays the same.',
    'A origem de uma meta salva não muda.',
  );
  String everyTask(String type) =>
      tr('Every $type task', 'Todas as tarefas do tipo $type');
  String countsEveryTask(String type) =>
      tr('Counts every $type task', 'Conta todas as tarefas do tipo $type');
  String get noContributors =>
      tr('No task has counted yet.', 'Nenhuma tarefa contou ainda.');
  String sourceProblem(GoalSourceProblem problem) => switch (problem) {
    GoalSourceProblem.type => tr(
      'This task type no longer exists.',
      'Este tipo de tarefa não existe mais.',
    ),
    GoalSourceProblem.field => tr(
      'This field no longer exists.',
      'Este campo não existe mais.',
    ),
  };

  /// What a card or row says about where the goal's activity comes from, if
  /// anything.
  String? sourceLine(Goal goal, GoalProgress? progress) {
    if (goal.sourceTypeId == null) return goal.tasks.isEmpty ? noTasks : null;
    if (progress?.sourceProblem case final problem?) {
      return sourceProblem(problem);
    }
    final type = progress?.sourceType;
    return type == null ? null : everyTask(TrackingStrings(pt).type(type));
  }

  // Editor.
  String get editGoal => tr('Edit goal', 'Editar meta');
  String get createTask => tr('Create a task', 'Criar uma tarefa');
  String get newWithGoal => tr(
    'New task · saved with this goal only if selected',
    'Nova tarefa · salva com a meta somente se selecionada',
  );
  String get saving => tr('Saving…', 'Salvando…');
  String get save => tr('Save', 'Salvar');
  String get close => tr('Close', 'Fechar');
  String get reload => tr('Reload', 'Recarregar');
  String get titleLabel => tr('Title', 'Título');
  String get descriptionLabel => tr('Description', 'Descrição');
  String get optional => tr('Optional', 'Opcional');
  String get measureLabel => tr('What to measure', 'O que medir');
  String get measureFixed => tr(
    'The measure of a saved goal stays the same.',
    'A medida de uma meta salva não muda.',
  );
  String get unitLabel => tr('Unit', 'Unidade');
  String get noUnit => tr('No unit', 'Sem unidade');
  String get cadenceLabel => tr('Repeats', 'Repetição');
  String startDate(LocalDate date) =>
      tr('Start date: ${day(date)}', 'Data de início: ${day(date)}');
  String endDate(LocalDate date) =>
      tr('End date: ${day(date)}', 'Data final: ${day(date)}');
  String get addEndDate => tr('Add end date', 'Adicionar data final');
  String get removeEndDate => tr('Remove end date', 'Remover data final');
  String get targetHeading => tr('Target', 'Alvo');
  String get hours => tr('Hours', 'Horas');
  String get minutes => tr('Minutes', 'Minutos');
  String get targetAmount => tr('Amount', 'Quantidade');
  String get revisionNote => tr(
    'A changed target applies from the current period. Closed periods keep theirs.',
    'Um novo alvo vale a partir do período atual. Períodos encerrados mantêm o anterior.',
  );
  String get targetHistory => tr('Target history', 'Histórico de alvos');
  String revision(LocalDate from, String amount) =>
      tr('From ${day(from)}: $amount', 'A partir de ${day(from)}: $amount');
  String get tasks => tr('Tasks', 'Tarefas');
  String get noTasksToLink => tr(
    'Create a task first, then link it here.',
    'Crie uma tarefa primeiro e depois vincule-a aqui.',
  );
  String createTaskOfType(Iterable<String> types) => tr(
    'No task records this unit yet. Create a task of one of these types, then link it here: ${types.join(', ')}.',
    'Nenhuma tarefa registra esta unidade ainda. Crie uma tarefa de um destes tipos e depois vincule-a aqui: ${types.join(', ')}.',
  );
  String get needsDuration => tr(
    'Needs a task type with Duration.',
    'Precisa de um tipo de tarefa com Duração.',
  );
  String get noMetric => tr(
    'Has no numeric value to add up.',
    'Não tem valor numérico para somar.',
  );
  String get onlyReadings => tr(
    'Only has readings, such as a weight, which do not add up.',
    'Só tem medições, como um peso, que não se somam.',
  );
  String get addsReadings => tr(
    'These are readings, and this goal adds them up.',
    'São medições, e esta meta soma todas elas.',
  );

  /// The [units] of a task's values, none of which is [goalUnit]. The goal's own
  /// is named when it is the translated one of two that read the same.
  String unitMismatch(List<String> units, String? goalUnit) {
    final names = unitNames({...units, ?goalUnit});
    final goal =
        goalUnit != null &&
            suppliedGoalUnits.contains(goalUnit) &&
            names[goalUnit] != unitName(goalUnit)
        ? tr(' (the goal uses $goalUnit)', ' (a meta usa $goalUnit)')
        : '';
    final listed = '${units.map((u) => names[u]).join(', ')}$goal';
    return tr(
      'Its values use another unit: $listed.',
      'Os valores usam outra unidade: $listed.',
    );
  }

  String get retainedDuration => tr(
    'No longer records Duration. Past time still counts.',
    'Não registra mais Duração. O tempo anterior continua contando.',
  );
  String get retainedMetric => tr(
    'The chosen value is no longer recorded. Past values still count.',
    'O valor escolhido não é mais registrado. Os anteriores continuam contando.',
  );
  String get metricLabel => tr('Value to add up', 'Valor a somar');

  // Levels.
  String get levelNumber => tr('Value', 'Valor');
  String get noReadingValue =>
      tr('Has no number to read.', 'Não tem valor numérico para ler.');
  String get levelOneTask =>
      tr('A level uses one task.', 'Um nível usa uma só tarefa.');
  String reading(GoalReading reading) => switch (reading) {
    GoalReading.latest => tr('Latest', 'Mais recente'),
    GoalReading.best => tr('Best', 'Melhor'),
  };
  String readingHelp(GoalReading reading) => switch (reading) {
    GoalReading.latest => tr(
      'The last value recorded in the period.',
      'O último valor registrado no período.',
    ),
    GoalReading.best => tr(
      'The highest value for at least, the lowest for at most.',
      'O maior valor para no mínimo, o menor para no máximo.',
    ),
  };

  /// A number a level can read, with its unit.
  String levelMetricName(String label, String unit, {required bool builtin}) {
    final name = TrackingStrings(pt).metricName(label, builtin: builtin);
    return unit.isEmpty ? name : '$name (${unitName(unit)})';
  }

  String get retiredMetric => tr('No longer recorded', 'Não é mais registrado');
  String get breaks => tr('Breaks', 'Folgas');
  String get suggestions => tr('Suggestions', 'Sugestões');
  String get moreOptions => tr('More options', 'Mais opções');
  String get measureClearedForType => tr(
    'Choose a measure that this task type can provide.',
    'Escolha uma medida que este tipo de tarefa possa fornecer.',
  );
  String get measureCleared => tr(
    'Choose a measure that all selected tasks can provide.',
    'Escolha uma medida que todas as tarefas selecionadas possam fornecer.',
  );
  String sharedMeasures(String measures) =>
      tr('In common: $measures.', 'Em comum: $measures.');
  String unshared(GoalMeasureKind kind) => tr(
    'Not shared: ${measure(kind)}.',
    'Não é comum a todas: ${measure(kind)}.',
  );

  /// Why a task stands in the way of [measure]; [units] are those it records
  /// when the tasks' numbers use different ones.
  String obstacle(
    String title,
    GoalMeasureKind measure,
    GoalTaskRefusal refusal,
    List<String> units,
  ) {
    final reason = switch (refusal) {
      GoalTaskRefusal.needsDuration => needsDuration,
      GoalTaskRefusal.noMetric when measure == GoalMeasureKind.level =>
        noReadingValue,
      GoalTaskRefusal.noMetric => noMetric,
      GoalTaskRefusal.oneTaskOnly => levelOneTask,
      GoalTaskRefusal.onlyReadings => onlyReadings,
      GoalTaskRefusal.unitMismatch => recordedUnits(units),
    };
    return '$title: $reason';
  }

  String recordedUnits(List<String> units) {
    final names = unitNames(units);
    final listed = units.map((u) => names[u]).join(', ');
    return tr('Its values use: $listed.', 'Os valores usam: $listed.');
  }

  String get repetitions => tr('repetitions', 'repetições');
  String measureHelp(GoalMeasureKind kind) => switch (kind) {
    GoalMeasureKind.time => tr(
      'Time recorded on the tasks.',
      'Tempo registrado nas tarefas.',
    ),
    GoalMeasureKind.sessions => tr(
      'Activity sessions recorded.',
      'Sessões de atividade registradas.',
    ),
    GoalMeasureKind.activeDays => tr(
      'Days with recorded activity.',
      'Dias com atividade registrada.',
    ),
    GoalMeasureKind.occurrences => tr(
      'Task occurrences completed.',
      'Ocorrências de tarefas concluídas.',
    ),
    GoalMeasureKind.metric => tr(
      'Values recorded and added together.',
      'Valores registrados e somados.',
    ),
    GoalMeasureKind.completionRate => tr(
      'The share of planned occurrences completed.',
      'A parte das ocorrências planejadas que foi concluída.',
    ),
    GoalMeasureKind.level => tr(
      'The latest or best value recorded.',
      'O valor registrado mais recente ou o melhor.',
    ),
    GoalMeasureKind.finishedTasks => tr(
      'A task counts once, when it is finished, not on each day it is completed.',
      'Cada tarefa conta uma vez, ao ser finalizada, e não a cada dia em que é feita.',
    ),
  };

  /// How much a goal asks for and how often, such as "200 pages a week"; empty
  /// until there is a target. [counted] names a number without a unit. A level
  /// names its number, [name], and the [reading] it takes.
  String goalQuantity(
    GoalMeasureKind kind,
    String? unit,
    String target,
    GoalCadence cadence, {
    GoalCounted? counted,
    bool limit = false,
    GoalReading? reading,
    String? name,
  }) {
    if (target.isEmpty || kind == GoalMeasureKind.metric && unit == null) {
      return '';
    }
    if (kind == GoalMeasureKind.level) {
      return name == null || reading == null
          ? ''
          : _levelQuantity(name, unit, target, cadence, reading, limit);
    }
    final one = double.tryParse(target.replaceAll(',', '.')) == 1;
    String count(String single, String many, String um, String varios) =>
        one ? tr(single, um) : tr(many, varios);
    final noun = switch (kind) {
      GoalMeasureKind.time => '',
      GoalMeasureKind.metric => switch (unit) {
        'pages' => count('page', 'pages', 'página', 'páginas'),
        'seconds' => count('second', 'seconds', 'segundo', 'segundos'),
        '' => switch (counted) {
          GoalCounted.issues => count('issue', 'issues', 'edição', 'edições'),
          GoalCounted.volumes => count(
            'volume',
            'volumes',
            'volume',
            'volumes',
          ),
          GoalCounted.episodes => count(
            'episode',
            'episodes',
            'episódio',
            'episódios',
          ),
          GoalCounted.repetitions => count(
            'repetition',
            'repetitions',
            'repetição',
            'repetições',
          ),
          null => count('value', 'values', 'valor', 'valores'),
        },
        _ => unitName(unit),
      },
      GoalMeasureKind.sessions => count(
        'session',
        'sessions',
        'sessão',
        'sessões',
      ),
      GoalMeasureKind.activeDays => count(
        'active day',
        'active days',
        'dia ativo',
        'dias ativos',
      ),
      GoalMeasureKind.occurrences => count(
        'completed occurrence',
        'completed occurrences',
        'ocorrência concluída',
        'ocorrências concluídas',
      ),
      GoalMeasureKind.completionRate => tr(
        'of planned occurrences',
        'das ocorrências planejadas',
      ),
      GoalMeasureKind.finishedTasks => count(
        'task',
        'tasks',
        'tarefa',
        'tarefas',
      ),
      GoalMeasureKind.level => '',
    };
    final amount = kind == GoalMeasureKind.completionRate ? '$target%' : target;
    final period = switch (cadence) {
      GoalCadence.week => tr('a week', 'por semana'),
      GoalCadence.month => tr('a month', 'por mês'),
      GoalCadence.quarter => tr('a quarter', 'por trimestre'),
      GoalCadence.year => tr('a year', 'por ano'),
      GoalCadence.fixed => tr('in total', 'no total'),
    };
    final quantity = [
      if (kind == GoalMeasureKind.finishedTasks) tr('Finish', 'Finalizar'),
      amount,
      if (noun.isNotEmpty) noun,
      period,
    ].join(' ');
    return limit ? atMost(quantity) : quantity;
  }

  /// Such as "Weight: at most 78 kg, latest reading, each month". A long name
  /// is left out, so that the suggested title stays a valid one.
  String _levelQuantity(
    String name,
    String? unit,
    String target,
    GoalCadence cadence,
    GoalReading reading,
    bool atMostTarget,
  ) {
    final value = double.tryParse(target.replaceAll(',', '.'));
    if (value == null) return '';
    final aim = direction(
      atMostTarget ? GoalDirection.atMost : GoalDirection.atLeast,
    ).toLowerCase();
    final which = switch (reading) {
      GoalReading.latest => tr('latest reading', 'leitura mais recente'),
      GoalReading.best => tr('best reading', 'melhor leitura'),
    };
    final period = switch (cadence) {
      GoalCadence.week => tr('each week', 'a cada semana'),
      GoalCadence.month => tr('each month', 'a cada mês'),
      GoalCadence.quarter => tr('each quarter', 'a cada trimestre'),
      GoalCadence.year => tr('each year', 'a cada ano'),
      GoalCadence.fixed => tr('over the period', 'no período'),
    };
    final rest = '$aim ${levelValue(unit, value)}, $which, $period';
    final named = '$name: $rest';
    return named.length <= GoalTitle.maxLength
        ? named
        : '${rest[0].toUpperCase()}${rest.substring(1)}';
  }

  String goalSummary(
    GoalMeasureKind kind,
    String? unit,
    String target,
    GoalCadence cadence,
    int tasks, {
    GoalCounted? counted,
    bool limit = false,
    GoalReading? reading,
    String? name,
  }) {
    final quantity = goalQuantity(
      kind,
      unit,
      target,
      cadence,
      counted: counted,
      limit: limit,
      reading: reading,
      name: name,
    );
    if (quantity.isEmpty || tasks == 0) return '';
    return tr(
      '$quantity, from $tasks ${tasks == 1 ? 'task' : 'tasks'}',
      '$quantity, de $tasks ${tasks == 1 ? 'tarefa' : 'tarefas'}',
    );
  }

  String goalSummaryOfType(
    GoalMeasureKind kind,
    String? unit,
    String target,
    GoalCadence cadence,
    String type, {
    GoalCounted? counted,
    bool limit = false,
  }) {
    final quantity = goalQuantity(
      kind,
      unit,
      target,
      cadence,
      counted: counted,
      limit: limit,
    );
    if (quantity.isEmpty) return '';
    return tr(
      '$quantity, from every $type task',
      '$quantity, de todas as tarefas do tipo $type',
    );
  }

  String blankTitle(String title) => tr(
    'Left blank, the title is “$title”.',
    'Se ficar em branco, o título será “$title”.',
  );

  String get breaksHelp => tr(
    'Days that do not count against this goal.',
    'Dias que não contam contra esta meta.',
  );
  String get addBreak => tr('Add break', 'Adicionar folga');
  String get removeBreak => tr('Remove break', 'Remover folga');
  String breakFrom(LocalDate date) =>
      tr('From: ${day(date)}', 'De: ${day(date)}');
  String breakUntil(LocalDate date) =>
      tr('Until: ${day(date)}', 'Até: ${day(date)}');
  String pause(LocalDate from, LocalDate? until) => until == null
      ? tr('Paused since ${day(from)}', 'Pausada desde ${day(from)}')
      : tr(
          'Paused from ${day(from)} to ${day(until)}',
          'Pausada de ${day(from)} a ${day(until)}',
        );
  String get archivedReadOnly => tr(
    'Archived goals are read-only.',
    'Metas arquivadas são somente para leitura.',
  );
  String get goalGone => tr(
    'This goal is no longer available.',
    'Esta meta não está mais disponível.',
  );

  /// Why saving failed.
  String saveFailure(String code) => switch (code) {
    'conflict' => tr(
      'This goal changed elsewhere. Reload to see the latest version; your unsaved changes will be replaced.',
      'Esta meta mudou em outro lugar. Recarregue para ver a versão atual; suas alterações não salvas serão substituídas.',
    ),
    'taskNotFound' => tr(
      'A linked task is no longer available. Reload to continue.',
      'Uma tarefa vinculada não está mais disponível. Recarregue para continuar.',
    ),
    'notFound' => goalGone,
    'archived' => archivedReadOnly,
    'validation' => tr(
      'Could not save these entries. Review them and try again.',
      'Não foi possível salvar. Revise os campos e tente novamente.',
    ),
    _ => tr(
      'Could not save. Your entries are kept; try again.',
      'Não foi possível salvar. Seus dados foram mantidos; tente novamente.',
    ),
  };

  /// Why the entry of [field] cannot be saved.
  String fieldError(String field, String code) => switch ((field, code)) {
    ('title', _) => tr(
      'Enter a title of up to 200 characters.',
      'Informe um título com até 200 caracteres.',
    ),
    ('description', _) => tr(
      'Keep the description within 10,000 characters.',
      'A descrição pode ter até 10.000 caracteres.',
    ),
    ('unit', _) => tr('Choose a unit.', 'Escolha uma unidade.'),
    ('endDate', _) => tr(
      'The end date must be after the start date.',
      'A data final deve ser posterior à data de início.',
    ),
    ('tasks', 'required') => tr(
      'Link at least one task.',
      'Vincule pelo menos uma tarefa.',
    ),
    ('tasks', 'notFound') => saveFailure('taskNotFound'),
    ('source', 'notFound') => sourceProblem(GoalSourceProblem.type),
    ('source', _) => tr('Choose a task type.', 'Escolha um tipo de tarefa.'),
    ('field', _) => tr(
      'Choose a value to add up.',
      'Escolha um valor a somar.',
    ),
    ('tasks', _) => tr(
      'A selected task cannot provide this measure. Unselect it.',
      'Uma tarefa selecionada não fornece esta medida. Desmarque-a.',
    ),
    ('target', 'required') => tr('Enter a target.', 'Informe um alvo.'),
    ('target', 'rateRange') => tr(
      'Enter a percentage from 1 to 100.',
      'Informe uma porcentagem de 1 a 100.',
    ),
    ('target', 'notWhole') => tr(
      'Enter a whole number.',
      'Informe um número inteiro.',
    ),
    ('target', 'closed') => tr(
      'This goal has ended, so its target stays. Extend the end date to change it.',
      'Esta meta terminou, então o alvo permanece. Estenda a data final para mudá-lo.',
    ),
    ('target', _) => tr(
      'Enter a target above zero; hours and minutes in whole numbers.',
      'Informe um alvo maior que zero; horas e minutos em números inteiros.',
    ),
    (_, 'endBeforeStart') => tr(
      'The break must end on or after its first day.',
      'A folga deve terminar no primeiro dia ou depois.',
    ),
    _ => saveFailure('validation'),
  };

  String measure(GoalMeasureKind measure) => switch (measure) {
    GoalMeasureKind.time => tr('Tracked time', 'Tempo registrado'),
    GoalMeasureKind.completionRate => tr(
      'Completion rate',
      'Taxa de conclusão',
    ),
    GoalMeasureKind.level => tr('Reach a level', 'Alcançar um nível'),
    GoalMeasureKind.finishedTasks => tr(
      'Finished tasks',
      'Tarefas finalizadas',
    ),
    GoalMeasureKind.sessions => tr('Sessions', 'Sessões'),
    GoalMeasureKind.activeDays => tr('Active days', 'Dias ativos'),
    GoalMeasureKind.occurrences => tr(
      'Completed occurrences',
      'Ocorrências concluídas',
    ),
    GoalMeasureKind.metric => tr(
      'Total of a number',
      'Total de um valor numérico',
    ),
  };

  // Task details.
  String get contributesTo => tr('Contributes to', 'Contribui para');
  String get feedsNoGoal => tr(
    'This task does not feed a goal yet.',
    'Esta tarefa ainda não alimenta nenhuma meta.',
  );
  String thisPeriod(String amount) =>
      tr('This period: $amount', 'Neste período: $amount');
  String get linkGoal => tr('Link a goal', 'Vincular uma meta');
  String get link => tr('Link', 'Vincular');
  String linkTo(String title) => tr('Link to $title', 'Vincular a $title');
  String unlinkFrom(String title) =>
      tr('Unlink from $title', 'Desvincular de $title');
  String get noGoalsToLink => tr(
    'There is no other current goal. Create goals in Progress.',
    'Não há outra meta atual. Crie metas em Progresso.',
  );

  /// Why a link was not changed.
  String linkFailure(String code) => switch (code) {
    'incompatible' => tr(
      'This task can no longer provide that measure.',
      'Esta tarefa não fornece mais essa medida.',
    ),
    'conflict' => tr(
      'This goal changed elsewhere. The latest version is shown; try again.',
      'Esta meta mudou em outro lugar. A versão atual é exibida; tente novamente.',
    ),
    'notFound' => tr(
      'This goal or task changed and is no longer available here.',
      'Esta meta ou tarefa mudou e não está mais disponível aqui.',
    ),
    'archived' => archivedReadOnly,
    _ => tr(
      'Could not save the link. Try again.',
      'Não foi possível salvar o vínculo. Tente novamente.',
    ),
  };

  // Goal details.
  String get detailsTitle => tr('Goal details', 'Detalhes da meta');
  String get currentPeriod => tr('Current period', 'Período atual');
  String get noCurrentPeriod => tr(
    'The first period has not begun yet.',
    'O primeiro período ainda não começou.',
  );
  String get noTargetSet => tr('No target set', 'Nenhum alvo definido');
  String remaining(String amount) =>
      tr('Remaining: $amount', 'Restante: $amount');
  String pacePerDay(String amount) =>
      tr('To reach it: $amount a day', 'Para alcançar: $amount por dia');
  String pacePerWeek(String amount) =>
      tr('About $amount a week', 'Cerca de $amount por semana');
  String expectedProgress(String amount) =>
      tr('Expected by now: $amount', 'Esperado até agora: $amount');
  String variance(double value, String amount) => value == 0
      ? tr('On the expected pace', 'No ritmo esperado')
      : value > 0
      ? tr(
          '$amount ahead of the expected pace',
          '$amount à frente do ritmo esperado',
        )
      : tr(
          '$amount to reach the expected pace',
          '$amount para alcançar o ritmo esperado',
        );
  String get history => tr('History', 'Histórico');
  String get periodColumn => tr('Period', 'Período');
  String get recordedColumn => tr('Recorded', 'Registrado');
  String get resultColumn => tr('Result', 'Resultado');
  String get noHistory =>
      tr('No closed periods yet.', 'Nenhum período encerrado ainda.');
  String get showEarlier =>
      tr('Show earlier periods', 'Mostrar períodos anteriores');
  String get showRecent =>
      tr('Show recent periods only', 'Mostrar só os recentes');
  String period(LocalDate start, LocalDate? end) => end == null
      ? tr('From ${day(start)}', 'A partir de ${day(start)}')
      : '${day(start)} – ${day(end)}';
  String get consistency => tr('Consistency', 'Constância');
  String consistencyOf(int met, int eligible, GoalCadence cadence) {
    final noun = switch (cadence) {
      GoalCadence.week => tr('weeks', 'semanas'),
      GoalCadence.month => tr('months', 'meses'),
      GoalCadence.quarter => tr('quarters', 'trimestres'),
      GoalCadence.year => tr('years', 'anos'),
      GoalCadence.fixed => tr('periods', 'períodos'),
    };
    return tr(
      '${number(met)} of ${number(eligible)} $noun',
      '${number(met)} de ${number(eligible)} $noun',
    );
  }

  String get noBreaks => tr('No breaks.', 'Nenhuma folga.');
  String breakRange(LocalDate from, LocalDate? until) => until == null
      ? tr('Since ${day(from)}', 'Desde ${day(from)}')
      : '${day(from)} – ${day(until)}';
  String get pausedBreak => tr('Pause', 'Pausa');
  String get manualBreak => tr('Break', 'Folga');
  String get linkedTasks => tr('Linked tasks', 'Tarefas vinculadas');
  String get finishedInPeriod =>
      tr('Finished in this period', 'Finalizadas neste período');
  String finishedOn(LocalDate date) =>
      tr('Finished on ${day(date)}', 'Finalizada em ${day(date)}');
  String get unknownTask => tr('Task unavailable', 'Tarefa indisponível');
  String openTask(String title) => tr('Open $title', 'Abrir $title');
  String notice(GoalNoticeKind kind) => switch (kind) {
    GoalNoticeKind.addsReadings => addsReadings,
    GoalNoticeKind.taskNoLongerRecordsTime => tr(
      'No longer records time. Earlier time still counts.',
      'Não registra mais tempo. O tempo anterior continua contando.',
    ),
    GoalNoticeKind.metricNoLongerRecorded => tr(
      'No longer records this value. Earlier values still count.',
      'Não registra mais este valor. Os valores anteriores continuam contando.',
    ),
  };
  String get actions => tr('Actions', 'Ações');
  String get pauseGoal => tr('Pause', 'Pausar');
  String get resumeGoal => tr('Resume', 'Retomar');
  String get archiveGoal => tr('Archive', 'Arquivar');
  String get restoreGoal => tr('Restore', 'Restaurar');
  String get deleteGoal => tr('Delete', 'Excluir');
  String get deleteGoalAction => tr('Delete goal', 'Excluir meta');
  String get cancel => tr('Cancel', 'Cancelar');
  String deleteTitle(String title) =>
      tr('Delete "$title"?', 'Excluir "$title"?');
  String get deleteBody => tr(
    'The goal, its targets and breaks are removed. Recorded activity and tasks are not changed.',
    'A meta, seus alvos e folgas são removidos. Atividades registradas e tarefas não mudam.',
  );
  String get working => tr('Saving', 'Salvando');

  /// Why an action was not applied.
  String actionFailure(String code) => switch (code) {
    'conflict' => tr(
      'This goal changed elsewhere. The latest version is shown; try again.',
      'Esta meta mudou em outro lugar. A versão atual é exibida; tente novamente.',
    ),
    'notFound' => goalGone,
    'archived' => archivedReadOnly,
    _ => tr(
      'Could not save the change. Try again.',
      'Não foi possível salvar a alteração. Tente novamente.',
    ),
  };

  String day(LocalDate date) =>
      material.formatShortDate(DateTime(date.year, date.month, date.day));
}
