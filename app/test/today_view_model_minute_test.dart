import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:app/domain/models/task_result.dart';
import 'package:app/ui/dashboard/view_models/today_view_model.dart';

/// Runs [body] on a loaded model whose clock starts at the UTC instant [start]
/// and advances with the test's fake time. [refreshes] counts the publications
/// made after loading; past [limit] the model is paused, so that a timer that
/// fires without waiting fails the test instead of hanging it.
Future<void> _withModel(
  WidgetTester tester,
  DateTime start,
  Future<void> Function(int Function() refreshes) body, {
  int limit = 5,
}) async {
  final origin = tester.binding.clock.now();
  final model = TodayViewModel(
    clock: () => start.add(tester.binding.clock.now().difference(origin)),
    load: (_) async => const TaskSuccess([]),
  );
  try {
    unawaited(model.load());
    await tester.pump();
    expect(model.state.isLoading, isFalse);
    var count = 0;
    model.addListener(() {
      if (++count > limit) model.setResumed(false);
    });
    await body(() => count);
  } finally {
    model.dispose();
  }
}

/// Whether the process zone shows 01:30 twice on 2026-11-01, at 05:30 and at
/// 06:30 UTC, as US Eastern time does.
bool _repeatsTheHour() => [5, 6].every((hour) {
  final local = DateTime.utc(2026, 11, 1, hour, 30).toLocal();
  return local.hour == 1 && local.minute == 30;
});

void main() {
  testWidgets('Today refreshes at the next minute boundary', (tester) async {
    final start = DateTime.utc(2026, 6, 10, 12, 0, 20, 500, 300);
    const wait = Duration(seconds: 39, milliseconds: 499, microseconds: 700);
    await _withModel(tester, start, (refreshes) async {
      await tester.pump(wait - const Duration(microseconds: 1));
      expect(refreshes(), 0);
      await tester.pump(const Duration(microseconds: 1));
      expect(refreshes(), 1);
      await tester.pump(const Duration(minutes: 1));
      expect(refreshes(), 2);
    });
  });

  group(
    'when daylight saving repeats an hour',
    () {
      testWidgets('the last minute before the clock goes back lasts a minute', (
        tester,
      ) async {
        await _withModel(tester, DateTime.utc(2026, 11, 1, 5, 59), (
          refreshes,
        ) async {
          await tester.pump(const Duration(minutes: 1));
          expect(refreshes(), 1);
        });
      });

      testWidgets('Today refreshes once per minute through the second hour', (
        tester,
      ) async {
        await _withModel(
          tester,
          DateTime.utc(2026, 11, 1, 6, 0, 10),
          limit: 65,
          (refreshes) async {
            // From 06:00:10 to 07:00:00 UTC.
            await tester.pump(const Duration(minutes: 59, seconds: 50));
            expect(refreshes(), 60);
          },
        );
      });
    },
    skip: _repeatsTheHour()
        ? false
        : 'the process zone does not repeat 01:00-02:00 on 2026-11-01; '
              'run with TZ=America/New_York',
  );
}
