import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

/// Makes [db] wait up to [timeout] for each lock of another connection.
///
/// Used instead of `PRAGMA busy_timeout`, which counts the sleeps it asked for
/// rather than the time that passed. The Dart profiler, which `flutter run` and
/// `flutter test` turn on, interrupts those sleeps with signals on Linux, so 5
/// seconds ran out in about 60 ms.
void waitForLocks(Database db, Duration timeout) {
  final waited = Stopwatch()..start();
  db.busyHandler = (attempts) {
    if (attempts == 0) waited.reset();
    if (waited.elapsed >= timeout) return false;
    sleep(const Duration(milliseconds: 5));
    return true;
  };
}
