import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/dependencies/database_dependencies.dart';
import 'package:app/app/dependencies/focus_dependencies.dart';
import 'package:app/app/dependencies/profile_dependencies.dart';
import 'package:app/data/services/notification_database.dart';
import 'package:app/data/services/task_status_service.dart';
import 'package:app/domain/models/local_profile.dart';
import 'package:app/domain/models/task_reminder.dart';
import 'package:app/ui/focus/view_models/focus_view_model.dart';
import 'package:app/ui/notifications/view_models/notification_view_model.dart';

const _portName = 'activity-monitor.focus-controls';

/// Forward to the existing session owner while the application is alive.
VoidCallback bindTaskStatus(
  NotificationViewModel notifications,
  FocusViewModel focus,
  bool Function() portuguese,
  DateTime Function() clock,
) {
  final service = TaskStatusService();
  final port = ReceivePort();
  IsolateNameServer.removePortNameMapping(_portName);
  IsolateNameServer.registerPortWithName(port.sendPort, _portName);
  String? pendingToken;
  var disposed = false;
  Future<void> apply(String token) async {
    await focus.load();
    if (!disposed &&
        focus.failure == null &&
        notifications.snapshot?.availability == ReminderAvailability.ready) {
      await focus.applyNotificationAction(token);
    }
  }

  void sync() {
    final state = notifications.snapshot;
    if (state == null) return;
    final token = pendingToken;
    pendingToken = null;
    if (token != null &&
        state.enabled &&
        state.availability == ReminderAvailability.ready) {
      unawaited(apply(token));
      return;
    }
    unawaited(
      service
          .update(
            status: state,
            session: focus.session,
            title: focus.title,
            pt: portuguese(),
            now: clock(),
          )
          .catchError(_report),
    );
  }

  port.listen((message) {
    if (message == null) {
      // A background handler finished while this engine was starting.
      unawaited(focus.load());
    } else if (message is String) {
      pendingToken = message;
      sync();
    }
  });
  focus.addListener(sync);
  notifications.addListener(sync);
  sync();
  return () {
    disposed = true;
    focus.removeListener(sync);
    notifications.removeListener(sync);
    if (IsolateNameServer.lookupPortByName(_portName) == port.sendPort) {
      IsolateNameServer.removePortNameMapping(_portName);
    }
    port.close();
  };
}

void _report(Object error) {
  debugPrint('Android task status unavailable (${error.runtimeType}).');
}

Future<void> _pending = Future.value();

/// Android invokes this entry point on a plugin isolate without opening a route.
@pragma('vm:entry-point')
void handleFocusAction(NotificationResponse response) {
  final token = response.payload;
  if (response.id != TaskStatusService.focusId ||
      response.actionId != TaskStatusService.toggle ||
      token == null ||
      token.isEmpty) {
    return;
  }
  final owner = IsolateNameServer.lookupPortByName(_portName);
  if (owner != null) {
    owner.send(token);
    return;
  }
  _pending = _pending.then((_) => _restoreAndApply(token)).catchError(_report);
}

Future<void> _restoreAndApply(String token) async {
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  try {
    final path = await container.read(databaseInitializationProvider.future);
    final enabled = await NotificationDatabase(path: path).readEnabled();
    final android = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (!enabled || await android?.areNotificationsEnabled() != true) return;
    final profile = await (await container.read(
      profileRepositoryProvider.future,
    )).load();
    final language = profile.value?.language;
    if (language == null) return;
    final pt =
        language == ProfileLanguage.ptBr ||
        language != ProfileLanguage.enUs &&
            PlatformDispatcher.instance.locale.languageCode == 'pt';
    final focus = container.read(focusViewModelProvider);
    await focus.load();
    if (focus.failure != null) return;
    await focus.applyNotificationAction(token);
    final owner = IsolateNameServer.lookupPortByName(_portName);
    if (owner != null) {
      owner.send(null);
      return;
    }
    await TaskStatusService().update(
      status: ReminderSnapshot(
        enabled: true,
        availability: ReminderAvailability.ready,
      ),
      session: focus.session,
      title: focus.title,
      pt: pt,
      now: DateTime.now(),
      focusOnly: true,
    );
  } finally {
    container.dispose();
  }
}
