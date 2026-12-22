import 'package:flutter_test/flutter_test.dart';

/// REQ-GOL-007: no start/stop duration timer control or state is rendered.
void expectNoTimerControl() {
  expect(
    find.textContaining(RegExp('timer|cron[oô]metro', caseSensitive: false)),
    findsNothing,
  );
}
