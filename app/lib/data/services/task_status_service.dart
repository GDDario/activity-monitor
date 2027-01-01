import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:app/data/services/notification_text.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task_reminder.dart';

/// Negative IDs are outside the positive SQLite reminder ID sequence.
class TaskStatusService {
  final _plugin = FlutterLocalNotificationsPlugin();
  static const focusId = -101;
  static const previewId = -102;
  static const toggle = 'focus.toggle';
  final _shown = <int, Object?>{};
  Future<void> _queue = Future.value();

  Future<void> update({
    required ReminderSnapshot status,
    required FocusSession? session,
    required String? title,
    required bool pt,
    required DateTime now,
    bool focusOnly = false,
  }) {
    final allowed =
        status.enabled && status.availability == ReminderAvailability.ready;
    final next = status.queued
        .where(
          (r) =>
              r.fireAt.isAfter(now) &&
              r.fireAt.difference(now) <= const Duration(hours: 1),
        )
        .firstOrNull;
    final run = _queue.then((_) async {
      await _focus(allowed ? session : null, title, pt, now);
      if (!focusOnly) await _preview(allowed ? next : null, pt, now);
    });
    _queue = run.catchError((Object _) {});
    return run;
  }

  Future<void> _clear(int id) async {
    if (_shown.containsKey(id) && _shown[id] == null) return;
    await _plugin.cancel(id: id);
    _shown[id] = null;
  }

  Future<void> _focus(
    FocusSession? session,
    String? title,
    bool pt,
    DateTime now,
  ) async {
    if (session == null ||
        title == null ||
        session.remainingAt(now) == Duration.zero) {
      return _clear(focusId);
    }
    final key = (session.actionToken, title, pt);
    if (_shown[focusId] == key) return;
    final active = session.isRunning;
    final phase = session.phase == FocusPhase.focus
        ? (pt ? 'Foco' : 'Focus')
        : (pt ? 'Pausa' : 'Break');
    final action = active
        ? (pt ? 'Pausar' : 'Pause')
        : session.pausedRemaining == session.phase.length
        ? (pt ? 'Iniciar' : 'Start')
        : (pt ? 'Retomar' : 'Resume');
    // Rounded up, like the clock in the app.
    final seconds = (session.pausedRemaining.inMilliseconds / 1000).ceil();
    final time =
        '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
    await _plugin.show(
      id: focusId,
      title: title,
      body: active ? phase : '$phase · $time',
      payload: session.actionToken,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'focus_timer',
          'Focus timer',
          icon: 'ic_notification',
          importance: Importance.low,
          priority: Priority.low,
          silent: true,
          onlyAlertOnce: true,
          visibility: NotificationVisibility.private,
          ongoing: true,
          autoCancel: false,
          when: session.endsAt?.millisecondsSinceEpoch,
          showWhen: active,
          usesChronometer: active,
          chronometerCountDown: active,
          timeoutAfter: active ? session.remainingAt(now).inMilliseconds : null,
          actions: [
            AndroidNotificationAction(
              toggle,
              action,
              cancelNotification: false,
            ),
          ],
        ),
      ),
    );
    _shown[focusId] = key;
  }

  Future<void> _preview(TaskReminder? r, bool pt, DateTime now) async {
    if (r == null) return _clear(previewId);
    final key = (r.payload, r.title, r.startAt, r.fireAt, pt);
    if (_shown[previewId] == key) return;
    final start = r.startAt.toLocal();
    final time = notificationTime(start, pt: pt);
    await _plugin.show(
      id: previewId,
      title: r.title,
      body: pt ? 'Próxima tarefa às $time' : 'Up next at $time',
      payload: r.payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'upcoming_tasks',
          'Upcoming tasks',
          icon: 'ic_notification',
          importance: Importance.low,
          priority: Priority.low,
          silent: true,
          onlyAlertOnce: true,
          visibility: NotificationVisibility.private,
          showWhen: false,
          timeoutAfter: r.fireAt.difference(now).inMilliseconds,
        ),
      ),
    );
    _shown[previewId] = key;
  }
}
