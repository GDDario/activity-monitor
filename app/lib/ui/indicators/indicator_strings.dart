import 'package:material_ui/material_ui.dart';

import 'package:app/domain/models/goal.dart';
import 'package:app/domain/models/indicator.dart';
import 'package:app/domain/models/indicator_row.dart';
import 'package:app/domain/models/panel_template.dart';
import 'package:app/domain/models/task_tracking.dart';
import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/use_cases/measure_indicators.dart';
import 'package:app/domain/value_objects/local_date.dart';
import 'package:app/domain/value_objects/local_date_range.dart';
import 'package:app/ui/progress/progress_strings.dart';
import 'package:app/ui/tracking/tracking_strings.dart';
import 'package:app/ui/indicators/view_models/indicator_editor_view_model.dart';

class IndicatorStrings {
  const IndicatorStrings(this.progress);

  static IndicatorStrings of(BuildContext context) =>
      IndicatorStrings(ProgressStrings.of(context));

  final ProgressStrings progress;
  MaterialLocalizations get material => progress.material;
  String tr(String en, String br) => progress.tr(en, br);

  String get phrase => tr('Your work in sight', 'Seu trabalho à vista');
  String get newPanel => tr('New panel', 'Novo painel');
  String get display => tr('Display', 'Exibir');
  String get customize => tr('Customize', 'Personalizar');
  String get panelOptions => tr('Panel options', 'Opções do painel');
  String get duplicate => tr('Duplicate', 'Duplicar');
  String get moveLeft => tr('Move left', 'Mover para a esquerda');
  String get moveRight => tr('Move right', 'Mover para a direita');
  String get deletePanel => tr('Delete panel', 'Excluir painel');
  String deleteTitle(String name) => tr('Delete “$name”?', 'Excluir “$name”?');
  String get deleteBody => tr(
    'The panel and its indicators are removed. Recorded activity, tasks and goals are not changed.',
    'O painel e seus indicadores serão excluídos. As atividades registradas, tarefas e metas serão mantidas.',
  );
  String get cancel => progress.cancel;
  String duplicateName(String name) {
    final suffix = tr(' copy', ' (cópia)');
    return String.fromCharCodes(name.runes.take(60 - suffix.length)) + suffix;
  }

  String get addIndicator => tr('Add indicator', 'Adicionar indicador');
  String get indicatorLimit => tr(
    'A panel can have up to 24 indicators.',
    'Um painel pode ter até 24 indicadores.',
  );
  String moveEarlier(String name) =>
      tr('Move $name earlier', 'Mover $name para antes');
  String dragNamed(String name) => tr('Drag $name', 'Arrastar $name');
  String moveLater(String name) =>
      tr('Move $name later', 'Mover $name para depois');
  String changeSize(String name, bool wide) => wide
      ? tr('Make $name small', 'Tornar $name pequeno')
      : tr('Make $name wide', 'Tornar $name largo');
  String editNamed(String name) => tr('Edit $name', 'Editar $name');
  String optionsNamed(String name) =>
      tr('Options for $name', 'Opções de $name');
  String firstNamed(String name) =>
      tr('Move $name to first', 'Mover $name para o início');
  String lastNamed(String name) =>
      tr('Move $name to last', 'Mover $name para o fim');
  String removeNamed(String name) => tr('Remove $name', 'Remover $name');
  String get moveToFirst => tr('Move to first', 'Mover para o início');
  String get moveToLast => tr('Move to last', 'Mover para o fim');
  String position(int index, int total) =>
      tr('Position $index of $total', 'Posição $index de $total');
  String get indicatorOptions => tr('Indicator options', 'Opções do indicador');
  String get editIndicator => tr('Edit indicator', 'Editar indicador');
  String get indicatorRemoved => tr('Indicator removed', 'Indicador removido');
  String get actionUndone => tr('Action undone', 'Ação desfeita');
  String get undo => tr('Undo', 'Desfazer');
  String get removalConflict => tr(
    'The panel changed and the removal could not be undone.',
    'O painel mudou e não foi possível desfazer a remoção.',
  );
  String get removeIndicator => tr('Remove from panel', 'Remover do painel');
  String get edit => tr('Edit', 'Editar');
  String get remove => tr('Remove', 'Remover');
  String get openProgress => tr('Open Progress', 'Abrir Progresso');
  String get emptyTitle => tr('This panel is empty', 'Este painel está vazio');
  String get emptyBody => tr(
    'Add the first number you want to keep in sight.',
    'Adicione o primeiro número que você quer ter à vista.',
  );
  String get noGoals =>
      tr('No active goals yet.', 'Ainda não há metas ativas.');
  String get noGoalsPast => tr(
    'No active goals in this period.',
    'Nenhuma meta ativa neste período.',
  );
  String get noCountedGoals =>
      tr('No goals to count yet.', 'Ainda não há metas para contar.');
  String get nothingPlanned =>
      tr('Nothing planned in this period.', 'Nada planejado neste período.');
  String get nothingRecorded =>
      tr('Nothing recorded in this period.', 'Nada registrado neste período.');
  String get nothingLate => tr('Nothing is late.', 'Nada está atrasado.');
  String get nothingOpen =>
      tr('Nothing left in this period.', 'Nada mais neste período.');
  String get now => tr('Now', 'Agora');
  String andMore(int count) => tr('and $count more', 'e mais $count');
  String? measureExplanation(IndicatorMeasure measure) => switch (measure) {
    IndicatorMeasure.openTasks => tr(
      'Planned tasks left in this period.',
      'Tarefas planejadas que faltam neste período.',
    ),
    IndicatorMeasure.overdueTasks => tr(
      'Past tasks still waiting to be done.',
      'Tarefas anteriores que ainda faltam fazer.',
    ),
    _ => null,
  };
  String missing(IndicatorReading reading) {
    final reason =
        reading.missingSource ??
        switch (reading.indicator.source.kind) {
          IndicatorSourceKind.task => IndicatorMissingSource.task,
          IndicatorSourceKind.goal => IndicatorMissingSource.goal,
          IndicatorSourceKind.tag => IndicatorMissingSource.tag,
          _ => IndicatorMissingSource.type,
        };
    return switch (reason) {
      IndicatorMissingSource.task => tr(
        'This task no longer exists.',
        'Esta tarefa não existe mais.',
      ),
      IndicatorMissingSource.tag => tr(
        'This tag no longer exists.',
        'Este marcador não existe mais.',
      ),
      IndicatorMissingSource.goal => tr(
        'This goal no longer exists.',
        'Esta meta não existe mais.',
      ),
      IndicatorMissingSource.field => tr(
        'This field no longer exists.',
        'Este campo não existe mais.',
      ),
      IndicatorMissingSource.type => tr(
        'This task type no longer exists.',
        'Este tipo de tarefa não existe mais.',
      ),
    };
  }

  String get fieldRemoved => tr(
    'This field is no longer recorded.',
    'Este campo não é mais registrado.',
  );

  String get retry => progress.retry;
  String get loading => tr('Loading indicators', 'Carregando indicadores');
  String unavailable({required bool hasValues}) => hasValues
      ? tr(
          'These numbers may be out of date. The latest update did not work.',
          'Estes números podem estar desatualizados. A última atualização falhou.',
        )
      : tr(
          'Indicators are unavailable right now.',
          'Os indicadores não estão disponíveis agora.',
        );

  String actionFailure(String code) => switch (code) {
    'conflict' || 'notFound' => tr(
      'The panel changed elsewhere. The latest version is shown. Try again.',
      'O painel mudou em outro lugar. A versão mais recente está à vista. Tente novamente.',
    ),
    'panelLimit' => tr(
      'You can keep up to 30 panels.',
      'Você pode manter até 30 painéis.',
    ),
    _ => tr(
      'Could not save the change. Try again.',
      'Não foi possível salvar a alteração. Tente novamente.',
    ),
  };

  String get firstTitle =>
      tr('Choose your first panel', 'Escolha seu primeiro painel');
  String get firstBody => tr(
    'Start from a ready-made panel and change whatever you like later. The numbers come from what you already record.',
    'Comece com um painel pronto e personalize-o depois. Os números vêm das atividades que você já registra.',
  );
  String get usePanel => tr('Use this panel', 'Usar este painel');
  String get emptyPanel => tr('Empty panel', 'Painel vazio');
  String get emptyPurpose =>
      tr('Choose every indicator yourself.', 'Escolha cada indicador.');
  String get startEmpty => tr('Start empty', 'Começar do zero');

  String get newPanelNote => tr(
    'You can change everything after creating it.',
    'Você pode mudar tudo depois de criar o painel.',
  );
  String get createPanel => tr('Create panel', 'Criar painel');
  String get customizePanel => tr('Customize panel', 'Personalizar painel');
  String get savePanel => tr('Save panel', 'Salvar painel');
  String get panelName => tr('Panel name', 'Nome do painel');
  String get templateIndicators =>
      tr('Indicators in this panel', 'Indicadores neste painel');
  String get defaultPeriod => tr('Default period', 'Período padrão');
  String get defaultPeriodHelp => tr(
    'The panel opens with this period. Indicators with their own period keep it.',
    'O painel abre neste período. Indicadores com período próprio mantêm o seu.',
  );
  String get nameError => tr(
    'Enter a name with up to 60 characters.',
    'Digite um nome com até 60 caracteres.',
  );
  String get whatToShow => tr('What to show', 'O que mostrar');
  String get from => tr('From', 'De');
  String get showAs => tr('Show as', 'Mostrar como');
  String get sameAsPanel => tr('Same as the panel', 'Igual ao painel');
  String get size => tr('Size', 'Tamanho');
  String get small => tr('Small', 'Pequeno');
  String get wide => tr('Wide', 'Largo');
  String get optionalName => tr('Name (optional)', 'Nome (opcional)');
  String get preview => tr('Preview', 'Prévia');
  String get previewLoading => tr('Loading preview', 'Carregando prévia');
  String get previewUnavailable =>
      tr('Preview is unavailable.', 'A prévia está indisponível.');
  String get chooseSource => tr(
    'Choose a source to see the preview.',
    'Escolha uma origem para ver a prévia.',
  );
  String get noGoalChoices =>
      tr('There are no goals to choose from.', 'Não há metas para escolher.');
  String get dailyChart => tr(
    'The saved chart shows a number for a day.',
    'O gráfico salvo mostra um número para um dia.',
  );
  String get addToPanel => tr('Add to panel', 'Adicionar ao painel');
  String get saveIndicator => tr('Save indicator', 'Salvar indicador');
  String get reload => progress.reload;
  String get panelGone =>
      tr('This panel no longer exists.', 'Este painel não existe mais.');
  String get indicatorGone =>
      tr('This indicator no longer exists.', 'Este indicador não existe mais.');

  String saveFailure(String code) => switch (code) {
    'conflict' => tr(
      'The panel changed elsewhere. Reload the panel to edit the latest version.',
      'O painel mudou em outro lugar. Recarregue o painel para editar a versão mais recente.',
    ),
    'notFound' => panelGone,
    _ => actionFailure(code),
  };

  String presentation(IndicatorView view, {bool short = false}) =>
      switch (view) {
        IndicatorView.number => tr('Number', 'Número'),
        IndicatorView.overTime =>
          short
              ? tr('Bars', 'Barras')
              : tr('Over the period', 'Ao longo do período'),
        IndicatorView.ranking => tr('Ranking', 'Ranking'),
        IndicatorView.progress => tr('Progress', 'Progresso'),
        IndicatorView.list => tr('List', 'Lista'),
      };

  String measureChoice(
    IndicatorMeasureChoice choice,
    IndicatorChoices choices,
  ) {
    if (choice.measure != IndicatorMeasure.field) {
      return measure(choice.measure);
    }
    final field = choices.fieldFor(choice);
    if (field == null) return tr('Missing field', 'Campo indisponível');
    return '${_trackingLabel(field.label, field.type.builtin)} '
        '(${_trackingLabel(field.type.name, field.type.builtin)})';
  }

  String get tags => tr('Tags', 'Marcadores');
  String get tagExplanation => tr(
    'Counts the tasks that have this tag today, also in past periods.',
    'Conta as tarefas que têm este marcador hoje, também em períodos passados.',
  );

  String sourceChoice(
    IndicatorSource source,
    IndicatorMeasure measure,
    IndicatorChoices? choices,
  ) {
    if (source.kind == IndicatorSourceKind.everything) {
      return measure == IndicatorMeasure.goalsReached
          ? tr('Active goals', 'Metas ativas')
          : tr('Everything', 'Tudo');
    }
    final resolved = choices?.sourceName(source);
    if (resolved?.name case final name?) {
      if (source.kind == IndicatorSourceKind.tag) {
        return tr('Tag: $name', 'Marcador: $name');
      }
      if (measure == IndicatorMeasure.field &&
          source.kind == IndicatorSourceKind.type) {
        return source.id == builtinBookTypeId
            ? tr('All books', 'Todos os livros')
            : tr('All tasks of this type', 'Todas as tarefas deste tipo');
      }
      return _trackingLabel(name, resolved!.builtin);
    }
    return switch (source.kind) {
      IndicatorSourceKind.type => tr('Missing task type', 'Tipo indisponível'),
      IndicatorSourceKind.task => tr('Missing task', 'Tarefa indisponível'),
      IndicatorSourceKind.goal => tr('Missing goal', 'Meta indisponível'),
      IndicatorSourceKind.tag => tr('Missing tag', 'Marcador indisponível'),
      IndicatorSourceKind.everything => tr('Everything', 'Tudo'),
    };
  }

  String draftTitle(
    Indicator indicator,
    IndicatorPeriod panelPeriod,
    IndicatorChoices? choices,
  ) {
    final source = choices?.sourceName(indicator.source);
    final field = choices?.fields[(indicator.fieldTypeId, indicator.fieldId)];
    return name(
      indicator,
      panelPeriod,
      sourceName: source?.name,
      builtinSource: source?.builtin ?? false,
      fieldName: field?.label,
      builtinField: field?.type.builtin ?? false,
    );
  }

  String _trackingLabel(String name, bool builtin) =>
      builtin ? TrackingStrings(progress.pt).text(name) : name;

  String templateGroup(TemplateGroup group) => switch (group) {
    TemplateGroup.direction => tr('Direction', 'Direção'),
    TemplateGroup.management => tr('Management', 'Gestão'),
    TemplateGroup.dayToDay => tr('Day to day', 'Dia a dia'),
    TemplateGroup.subject => tr('By subject', 'Por assunto'),
  };

  String templateName(PanelTemplate template) => switch (template.key) {
    'strategy' => tr('Strategy', 'Estratégia'),
    'weeklyReview' => tr('Weekly review', 'Revisão semanal'),
    'overview' => tr('Overview', 'Visão geral'),
    'reading' => tr('Reading', 'Leitura'),
    'focusAndStudy' => tr('Focus and study', 'Foco e estudo'),
    'goals' => tr('Goals', 'Metas'),
    'operations' => tr('Operations', 'Operações'),
    _ => template.key,
  };

  String templatePurpose(PanelTemplate template) => switch (template.key) {
    'strategy' => tr(
      'Whether your goals and the quarter’s work are heading where you meant them to.',
      'Se suas metas e o trabalho do trimestre vão para onde você quer.',
    ),
    'weeklyReview' => tr(
      'How the week went and what is still waiting.',
      'Como foi a semana e o que ainda está esperando.',
    ),
    'overview' => tr('Your week at a glance.', 'Sua semana de relance.'),
    'reading' => tr(
      'Pages, time and constancy in your books.',
      'Páginas, tempo e constância na leitura.',
    ),
    'focusAndStudy' => tr(
      'Where your focused time goes.',
      'Aonde vai seu tempo de foco.',
    ),
    'goals' => tr(
      'How your goals are going, one by one.',
      'Como vão suas metas, uma por uma.',
    ),
    'operations' => tr(
      'What there is to do today and how far it has come.',
      'O que há para fazer hoje e o quanto já avançou.',
    ),
    _ => '',
  };

  String templateIndicator(Indicator indicator, IndicatorPeriod period) {
    if (indicator.view == IndicatorView.list &&
        indicator.measure == IndicatorMeasure.goalsReached) {
      return tr('Each goal and its progress', 'Cada meta e seu progresso');
    }
    if (indicator.fieldId == builtinBookCurrentPageFieldId &&
        indicator.fieldTypeId == builtinBookTypeId) {
      if (indicator.view == IndicatorView.ranking) {
        return tr('Pages by book', 'Páginas por livro');
      }
      if (indicator.view == IndicatorView.overTime) {
        return overPeriod(tr('Pages', 'Páginas'), period);
      }
    }
    final title = name(indicator, period);
    final ownPeriod = indicator.period;
    if (ownPeriod == null || indicator.view == IndicatorView.overTime) {
      return title;
    }
    return '$title · ${currentPeriod(ownPeriod)}';
  }

  String measure(IndicatorMeasure measure) => switch (measure) {
    IndicatorMeasure.completedTasks => tr(
      'Completed tasks',
      'Tarefas concluídas',
    ),
    IndicatorMeasure.completionRate => tr(
      'Completion rate',
      'Taxa de conclusão',
    ),
    IndicatorMeasure.trackedTime => tr('Tracked time', 'Tempo registrado'),
    IndicatorMeasure.sessions => tr('Sessions', 'Sessões'),
    IndicatorMeasure.activeDays => tr('Active days', 'Dias ativos'),
    IndicatorMeasure.openTasks => tr('Open tasks', 'Tarefas em aberto'),
    IndicatorMeasure.overdueTasks => tr('Overdue tasks', 'Tarefas atrasadas'),
    IndicatorMeasure.field => tr('Progress field', 'Campo de progresso'),
    IndicatorMeasure.goalsReached => tr('Goals reached', 'Metas alcançadas'),
    IndicatorMeasure.goal => tr('One goal', 'Uma meta'),
  };

  String name(
    Indicator indicator,
    IndicatorPeriod panelPeriod, {
    String? sourceName,
    String? fieldName,
    bool builtinSource = false,
    bool builtinField = false,
  }) {
    if (indicator.name case final name?) return name;
    final kind = indicator.source.kind;
    final book =
        kind == IndicatorSourceKind.type &&
        indicator.source.id == builtinBookTypeId;
    final pages =
        indicator.fieldTypeId == builtinBookTypeId &&
        indicator.fieldId == builtinBookCurrentPageFieldId;
    final tracking = TrackingStrings(progress.pt);
    final source = sourceName == null
        ? (indicator.source.id == builtinStudyTypeId
              ? tr('Study', 'Estudo')
              : null)
        : builtinSource
        ? tracking.text(sourceName)
        : kind == IndicatorSourceKind.tag
        ? tr('tag $sourceName', 'marcador $sourceName')
        : sourceName;
    if (kind == IndicatorSourceKind.goal && source != null) return source;
    final base = switch (indicator.measure) {
      IndicatorMeasure.trackedTime when book => tr(
        'Reading time',
        'Tempo de leitura',
      ),
      IndicatorMeasure.sessions when book => tr(
        'Reading sessions',
        'Sessões de leitura',
      ),
      IndicatorMeasure.activeDays when book => tr(
        'Reading days',
        'Dias de leitura',
      ),
      IndicatorMeasure.field when pages => tr('Pages read', 'Páginas lidas'),
      IndicatorMeasure.field when fieldName != null =>
        builtinField ? tracking.text(fieldName) : fieldName,
      _ => measure(indicator.measure),
    };
    String qualify(String name) =>
        source == null || book ? name : '$name, $source';
    final period = indicator.period ?? panelPeriod;
    return switch (indicator.view) {
      IndicatorView.ranking when book => tr('$base by book', '$base por livro'),
      IndicatorView.ranking when kind == IndicatorSourceKind.everything => tr(
        '$base by type',
        '$base por tipo',
      ),
      IndicatorView.ranking => qualify(tr('$base by task', '$base por tarefa')),
      IndicatorView.overTime
          when period != IndicatorPeriod.day &&
              kind != IndicatorSourceKind.goal =>
        qualify(overPeriod(base, period)),
      _ => qualify(base),
    };
  }

  String period(IndicatorPeriod value) => switch (value) {
    IndicatorPeriod.day => tr('Day', 'Dia'),
    IndicatorPeriod.week => tr('Week', 'Semana'),
    IndicatorPeriod.month => tr('Month', 'Mês'),
    IndicatorPeriod.quarter => tr('Quarter', 'Trimestre'),
    IndicatorPeriod.year => tr('Year', 'Ano'),
  };

  String get periodLabel => tr('Period', 'Período');

  String previousPeriod(IndicatorPeriod period) => switch (period) {
    IndicatorPeriod.day => tr('Previous day', 'Dia anterior'),
    IndicatorPeriod.week => tr('Previous week', 'Semana anterior'),
    IndicatorPeriod.month => tr('Previous month', 'Mês anterior'),
    IndicatorPeriod.quarter => tr('Previous quarter', 'Trimestre anterior'),
    IndicatorPeriod.year => tr('Previous year', 'Ano anterior'),
  };
  String nextPeriod(IndicatorPeriod period) => switch (period) {
    IndicatorPeriod.day => tr('Next day', 'Próximo dia'),
    IndicatorPeriod.week => tr('Next week', 'Próxima semana'),
    IndicatorPeriod.month => tr('Next month', 'Próximo mês'),
    IndicatorPeriod.quarter => tr('Next quarter', 'Próximo trimestre'),
    IndicatorPeriod.year => tr('Next year', 'Próximo ano'),
  };
  String get backToNow => tr('Back to now', 'Voltar para agora');

  String wholeComparison(String value, IndicatorPeriod period) =>
      switch (period) {
        IndicatorPeriod.day => tr(
          '$value the day before',
          '$value no dia anterior',
        ),
        IndicatorPeriod.week => tr(
          '$value in the week before',
          '$value na semana anterior',
        ),
        IndicatorPeriod.month => tr(
          '$value in the month before',
          '$value no mês anterior',
        ),
        IndicatorPeriod.quarter => tr(
          '$value in the quarter before',
          '$value no trimestre anterior',
        ),
        IndicatorPeriod.year => tr(
          '$value in the year before',
          '$value no ano anterior',
        ),
      };

  String byPeriod(IndicatorPeriod value) => switch (value) {
    IndicatorPeriod.day => tr('By day', 'Por dia'),
    IndicatorPeriod.week => tr('By week', 'Por semana'),
    IndicatorPeriod.month => tr('By month', 'Por mês'),
    IndicatorPeriod.quarter => tr('By quarter', 'Por trimestre'),
    IndicatorPeriod.year => tr('By year', 'Por ano'),
  };

  String currentPeriod(IndicatorPeriod value) => switch (value) {
    IndicatorPeriod.day => tr('Today', 'Hoje'),
    IndicatorPeriod.week => progress.thisWeek,
    IndicatorPeriod.month => tr('This month', 'Este mês'),
    IndicatorPeriod.quarter => tr('This quarter', 'Este trimestre'),
    IndicatorPeriod.year => tr('This year', 'Este ano'),
  };

  String overPeriod(String name, IndicatorPeriod value) => switch (value) {
    IndicatorPeriod.day => name,
    IndicatorPeriod.week => tr(
      '$name over the week',
      '$name ao longo da semana',
    ),
    IndicatorPeriod.month => tr(
      '$name over the month',
      '$name ao longo do mês',
    ),
    IndicatorPeriod.quarter => tr(
      '$name over the quarter',
      '$name ao longo do trimestre',
    ),
    IndicatorPeriod.year => tr('$name over the year', '$name ao longo do ano'),
  };

  String comparison(String value, IndicatorPeriod period) => switch (period) {
    IndicatorPeriod.day => tr('$value yesterday', '$value ontem'),
    IndicatorPeriod.week => tr(
      '$value at this point last week',
      '$value neste ponto da semana passada',
    ),
    IndicatorPeriod.month => tr(
      '$value at this point last month',
      '$value neste ponto do mês passado',
    ),
    IndicatorPeriod.quarter => tr(
      '$value at this point last quarter',
      '$value neste ponto do trimestre passado',
    ),
    IndicatorPeriod.year => tr(
      '$value at this point last year',
      '$value neste ponto do ano passado',
    ),
  };

  String noComparison(IndicatorPeriod period) =>
      comparison(nonePlanned, period);
  String get nonePlanned => tr('Nothing planned', 'Nada planejado');

  String number(num value) =>
      value < 0 ? '−${progress.number(-value)}' : progress.number(value);
  String duration(num seconds) => seconds.floor() == 0
      ? '0 min'
      : TrackingStrings(progress.pt).duration(seconds);
  String title(IndicatorReading reading) => name(
    reading.indicator,
    reading.span.period,
    sourceName: reading.goal?.goal.title.value ?? reading.sourceName,
    fieldName: reading.fieldName,
    builtinSource: reading.builtinSource,
    builtinField: reading.builtinField,
  );

  String amount(
    IndicatorReading reading,
    double value, {
    bool withUnit = false,
  }) {
    final measure = reading.indicator.measure;
    if (measure == IndicatorMeasure.trackedTime) return duration(value);
    if (measure == IndicatorMeasure.completionRate) {
      // Rounded down, also at 100, unlike a goal that passed its target. The
      // margin absorbs binary fractions.
      return '${number((value * 100 + 1e-9).floor())}%';
    }
    final unit = reading.unit;
    if (!withUnit || unit == null || unit.isEmpty) return number(value);
    final localizedUnit = reading.builtinField
        ? TrackingStrings(progress.pt).text(unit)
        : unit;
    return '${number(value)} $localizedUnit';
  }

  String rankingName(IndicatorEntry entry) {
    final title = entry.title;
    if (title == null) return others;
    return entry.builtinTitle
        ? TrackingStrings(progress.pt).text(title)
        : title;
  }

  String goalStatus(GoalStanding standing) => switch (standing.goal.state) {
    GoalState.paused => progress.paused,
    GoalState.archived => progress.archived,
    GoalState.active => switch (standing.progress.current?.result) {
      final result? => progress.result(result),
      null => '',
    },
  };

  /// What a goal's current period reached, without its target.
  String? goalActual(GoalStanding standing) {
    final current = standing.progress.current;
    final actual = current?.actual;
    if (actual == null) return null;
    return goalValue(standing.goal.measure, actual, isLimit: current!.isLimit);
  }

  /// [actual] of a goal on its own, as a figure.
  String goalValue(
    GoalMeasure measure,
    double actual, {
    required bool isLimit,
  }) => switch (measure.kind) {
    GoalMeasureKind.completionRate => progress.percent(actual),
    GoalMeasureKind.time when isLimit => progress.span(actual),
    GoalMeasureKind.time => duration(actual),
    GoalMeasureKind.level => progress.levelValue(measure.unit, actual),
    _ => number(actual),
  };

  /// One period of a goal over time, in the words of the goal's details.
  String goalPeriod(
    GoalMeasure measure,
    GoalPeriodResult period, {
    required bool open,
  }) {
    final dates = progress.period(period.start, period.end);
    if (period.result == GoalResult.onBreak) {
      return '$dates: ${progress.result(GoalResult.onBreak)}';
    }
    final target = period.target;
    final words = [
      // A whole sentence would end inside the list.
      progress.barLabel(measure, period).replaceFirst(RegExp(r'\.$'), ''),
      // Without an amount, the words above leave the target out.
      if (period.actual == null && target != null)
        '${progress.targetHeading}: '
            '${progress.revisedTarget(measure, target)}',
      if (period.actual != null && target == null) progress.noTargetSet,
      if (period.result case final result? when result != GoalResult.inProgress)
        progress.result(result),
      if (open || period.result == GoalResult.inProgress)
        progress.result(GoalResult.inProgress),
    ];
    return '$dates: ${words.join(', ')}';
  }

  String targetLegend(GoalMeasure measure) =>
      measure.direction == GoalDirection.atMost &&
          measure.kind != GoalMeasureKind.level
      ? tr('Limit', 'Limite')
      : tr('Target', 'Alvo');

  /// A goal's period under its bar.
  String periodAxis(GoalCadence cadence, DateTime start) {
    final quarter = (start.month - 1) ~/ 3 + 1;
    final year = '${start.year % 100}'.padLeft(2, '0');
    return switch (cadence) {
      GoalCadence.week ||
      GoalCadence.fixed => material.formatShortMonthDay(start),
      GoalCadence.month => monthAxis(start),
      GoalCadence.quarter => tr('Q$quarter/$year', 'T$quarter/$year'),
      GoalCadence.year => '${start.year}',
    };
  }

  String goalAmount(GoalStanding standing) {
    final current = standing.progress.current;
    if (current == null) return progress.noCurrentPeriod;
    if (current.planned != null || current.isLimit || current.isLevel) {
      return [
        progress.periodAmount(standing.goal.measure, current),
        ?progress.limitStanding(standing.goal.measure, current),
      ].join(' · ');
    }
    if (current.actual == null) return tr('No reading', 'Sem leitura');
    final measure = standing.goal.measure;
    if (measure.kind == GoalMeasureKind.time) {
      final actual = duration(current.actual!);
      final target = current.target;
      return target == null
          ? actual
          : tr(
              '$actual of ${duration(target)}',
              '$actual de ${duration(target)}',
            );
    }
    return progress.amount(
      measure.kind,
      measure.unit,
      current.actual,
      current.target,
    );
  }

  String opens(IndicatorMeasure measure) => switch (measure) {
    IndicatorMeasure.goal => tr('Opens the goal', 'Abre a meta'),
    IndicatorMeasure.goalsReached => tr('Opens the goals', 'Abre as metas'),
    _ => tr(
      'Opens the tasks behind this number',
      'Abre as tarefas por trás deste número',
    ),
  };
  String occurrenceState(IndicatorOccurrenceState state) => switch (state) {
    IndicatorOccurrenceState.done => tr('Done', 'Feita'),
    IndicatorOccurrenceState.planned => tr('Planned', 'Planejada'),
    IndicatorOccurrenceState.overdue => tr('Overdue', 'Atrasada'),
    IndicatorOccurrenceState.stillToCome => upcoming,
  };
  String dayCount(int count) => count == 1
      ? tr('1 day', '1 dia')
      : tr('${number(count)} days', '${number(count)} dias');
  String get sharedDays => tr(
    'A day shared by several tasks counts once.',
    'Um dia compartilhado por várias tarefas conta uma vez.',
  );
  String get notCountedYet => tr('Not counted yet', 'Ainda não conta');

  String goalSummary(GoalStanding standing) {
    final status = goalStatus(standing);
    final percent = standing.progress.current?.percent;
    return [
      standing.goal.title.value,
      if (status.isNotEmpty) status,
      goalAmount(standing),
      if (percent != null) progress.percent(percent),
    ].join(', ');
  }

  String outOf(num value, num whole) => tr(
    '${number(value)} of ${number(whole)}',
    '${number(value)} de ${number(whole)}',
  );
  String planned(num value, num whole) =>
      tr('${outOf(value, whole)} planned', '${outOf(value, whole)} planejadas');
  String get eachOwnPeriod =>
      tr('Each in its own period', 'Cada uma no seu período');
  String get others => tr('Others', 'Outros');
  String get upcoming => tr('Upcoming', 'Ainda por vir');

  /// The counts behind a rate of [whole] planned occurrences.
  String rateCounts(double rate, double whole) =>
      planned((rate * whole).round(), whole);

  /// What the bar of one part says. A null [value] is a part without a bar.
  String partDetail(
    IndicatorReading reading,
    int index,
    double? value, {
    required bool later,
  }) {
    final rate = reading.indicator.measure == IndicatorMeasure.completionRate;
    if (value == null) return rate && !later ? nonePlanned : upcoming;
    final figure = amount(reading, value, withUnit: true);
    if (!rate) return figure;
    return '$figure, ${rateCounts(value, reading.partWholes[index])}';
  }

  String updatedAt(DateTime instant, {required bool use24HourClock}) {
    final time = material.formatTimeOfDay(
      TimeOfDay.fromDateTime(instant.toLocal()),
      alwaysUse24HourFormat: use24HourClock,
    );
    return tr('Updated at $time', 'Atualizado às $time');
  }

  String displayDate(DateTime today) {
    final full = material.formatFullDate(today);
    final suffix = tr(
      ', ${material.formatYear(today)}',
      ' de ${material.formatYear(today)}',
    );
    return full.endsWith(suffix)
        ? full.substring(0, full.length - suffix.length)
        : full;
  }

  DateTime date(LocalDate date) => DateTime(date.year, date.month, date.day);

  String dateRange(LocalDateRange range) {
    final start = date(range.start);
    final end = date(range.end);
    if (start == end) return material.formatShortDate(start);
    final from = start.year == end.year
        ? material.formatShortMonthDay(start)
        : material.formatShortDate(start);
    return '$from – ${material.formatShortDate(end)}';
  }

  String weekdayAxis(DateTime day, {required bool narrow}) {
    final index = day.weekday % 7;
    if (narrow) return material.narrowWeekdays[index];
    return progress.pt
        ? const ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'][index]
        : const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][index];
  }

  String monthAxis(DateTime day) => progress.pt
      ? const [
          'Jan',
          'Fev',
          'Mar',
          'Abr',
          'Mai',
          'Jun',
          'Jul',
          'Ago',
          'Set',
          'Out',
          'Nov',
          'Dez',
        ][day.month - 1]
      : const [
          'Jan',
          'Feb',
          'Mar',
          'Apr',
          'May',
          'Jun',
          'Jul',
          'Aug',
          'Sep',
          'Oct',
          'Nov',
          'Dec',
        ][day.month - 1];

  String partLabel(LocalDateRange range, IndicatorPeriod period) =>
      switch (period) {
        IndicatorPeriod.week ||
        IndicatorPeriod.month => material.formatFullDate(date(range.start)),
        IndicatorPeriod.quarter => dateRange(range),
        IndicatorPeriod.year => material.formatMonthYear(date(range.start)),
        IndicatorPeriod.day => material.formatFullDate(date(range.start)),
      };
}
