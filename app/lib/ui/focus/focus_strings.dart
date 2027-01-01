import 'package:flutter/widgets.dart';

import 'package:app/domain/models/focus_session.dart';

class FocusStrings {
  const FocusStrings(this.pt);
  final bool pt;
  static FocusStrings of(BuildContext context) =>
      FocusStrings(Localizations.localeOf(context).languageCode == 'pt');
  String tr(String en, String portuguese) => pt ? portuguese : en;

  String get rhythm => tr(
    '25 min focus · 5 min break · 4 intervals',
    '25 min de foco · pausa de 5 min · 4 intervalos',
  );
  String get startFocus => tr('Start focus', 'Iniciar foco');
  String get openSession => tr('Open session', 'Abrir sessão');
  String get loadingSession =>
      tr('Loading focus session', 'Carregando a sessão de foco');
  String get starting =>
      tr('Starting focus session', 'Iniciando a sessão de foco');
  String get inFocus => tr('IN FOCUS', 'EM FOCO');
  String get back => tr('Back, keep session', 'Voltar e manter a sessão');
  String get restart => tr('Restart interval', 'Reiniciar intervalo');
  String get skip => tr('Skip interval', 'Pular intervalo');
  String get steps => tr('Steps', 'Etapas');
  String get record => tr('Record progress', 'Registrar progresso');
  String get end => tr('End session', 'Encerrar sessão');
  String get notCounted => tr(
    'Focus time on this task will not count toward goals: its task type has no Duration field.',
    'O tempo de foco desta tarefa não contará para as metas: o tipo da tarefa não tem campo de duração.',
  );
  String get close => tr('Close', 'Fechar');
  String get ended => tr('This session has ended.', 'Esta sessão terminou.');
  String get replaceTitle =>
      tr('End the current focus session?', 'Encerrar a sessão de foco atual?');
  String get replaceBody => tr(
    'Only one focus session can exist at a time.',
    'Só pode existir uma sessão de foco por vez.',
  );
  String get keep => tr('Keep current', 'Manter atual');
  String get replace => tr('End and start', 'Encerrar e iniciar');

  String interval(int n) => tr(
    'Interval $n of ${FocusSession.intervals}',
    'Intervalo $n de ${FocusSession.intervals}',
  );

  String inFocusAt(int n) => tr(
    'In focus, $n of ${FocusSession.intervals}',
    'Em foco, $n de ${FocusSession.intervals}',
  );

  /// The phase and interval as the sidebar phrases them.
  String phaseAt(FocusPhase phase, int n) => switch (phase) {
    FocusPhase.focus => inFocusAt(n),
    FocusPhase.shortBreak => tr(
      'Short break, $n of ${FocusSession.intervals}',
      'Pausa curta, $n de ${FocusSession.intervals}',
    ),
    FocusPhase.longBreak => tr(
      'Solo recharge, $n of ${FocusSession.intervals}',
      'Recarga, $n de ${FocusSession.intervals}',
    ),
  };

  String chip(FocusPhase phase) {
    final minutes = phase.length.inMinutes;
    return switch (phase) {
      FocusPhase.focus => tr('Focus $minutes', 'Foco $minutes'),
      FocusPhase.shortBreak => tr('Break $minutes', 'Pausa $minutes'),
      FocusPhase.longBreak => tr('Rest $minutes', 'Descanso $minutes'),
    };
  }

  String label(FocusPhase phase) => switch (phase) {
    FocusPhase.focus => tr('DEEP RHYTHM', 'RITMO PROFUNDO'),
    FocusPhase.shortBreak => tr('SHORT BREAK', 'PAUSA CURTA'),
    FocusPhase.longBreak => tr('SOLO RECHARGE', 'RECARGA'),
  };

  String status(FocusSession s) => s.isRunning
      ? tr('SESSION ACTIVE', 'SESSÃO ATIVA')
      : s.pausedRemaining < s.phase.length
      ? tr('SESSION PAUSED', 'SESSÃO PAUSADA')
      : tr('READY WHEN YOU ARE', 'PRONTO QUANDO QUISER');

  String action(FocusSession s) {
    if (s.isRunning) return tr('Pause', 'Pausar');
    if (s.pausedRemaining < s.phase.length) return tr('Resume', 'Retomar');
    return s.phase == FocusPhase.focus
        ? tr('Begin focus', 'Começar foco')
        : tr('Start break', 'Começar pausa');
  }

  String failure(String code) => switch (code) {
    'staleRevision' => tr(
      'This task changed. Try again.',
      'A tarefa mudou. Tente novamente.',
    ),
    _ => tr(
      'Focus is temporarily unavailable. Try again.',
      'Foco temporariamente indisponível. Tente novamente.',
    ),
  };

  static String clock(Duration value) {
    // Round up so a countdown shows 00:00 only once it has elapsed.
    final seconds = (value.inMilliseconds / 1000).ceil();
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}
