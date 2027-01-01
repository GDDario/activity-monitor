import 'package:app/domain/use_cases/goal_progress.dart';
import 'package:app/domain/value_objects/local_date.dart';

/// One line of what is behind an indicator's number.
sealed class IndicatorRow {
  const IndicatorRow();
}

enum IndicatorOccurrenceState { done, planned, overdue, stillToCome }

class IndicatorOccurrenceRow extends IndicatorRow {
  const IndicatorOccurrenceRow({
    required this.taskId,
    required this.title,
    required this.date,
    required this.scheduledDate,
    required this.state,
  });

  final String taskId, title;

  /// The day it is on; [scheduledDate] tells postponed occurrences apart.
  final LocalDate date, scheduledDate;
  final IndicatorOccurrenceState state;
}

class IndicatorTaskRow extends IndicatorRow {
  const IndicatorTaskRow({
    required this.taskId,
    required this.title,
    required this.amount,
    this.days = const [],
  });

  final String taskId, title;
  final double amount;

  /// The days of an active days row, in order.
  final List<LocalDate> days;
}

class IndicatorGoalRow extends IndicatorRow {
  const IndicatorGoalRow(
    this.standing, {
    required this.counted,
    required this.reached,
  });

  final GoalStanding standing;

  /// Whether it is part of the indicator's whole, and of its value.
  final bool counted, reached;
}
