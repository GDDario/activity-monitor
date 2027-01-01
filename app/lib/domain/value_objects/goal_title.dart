import 'bounded_text.dart';

/// A trimmed, nonblank goal title of at most 200 characters (REQ-GOL-016).
final class GoalTitle {
  static const maxLength = 200;
  GoalTitle(String value) : value = boundedText(value, maxLength);
  final String value;
  @override
  bool operator ==(Object other) => other is GoalTitle && other.value == value;
  @override
  int get hashCode => value.hashCode;
}
