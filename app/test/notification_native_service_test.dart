import 'package:app/app/dependencies/task_status.dart';
import 'package:app/ui/notifications/view_models/notification_view_model.dart';

import 'helpers/fake_focus_store.dart';
import 'helpers/home_fixture.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:app/data/services/local_notification_service.dart';
import 'package:app/data/services/task_status_service.dart';
import 'package:app/domain/models/focus_session.dart';
import 'package:app/domain/models/task_reminder.dart';

import 'helpers/fake_notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  const zoneChannel = MethodChannel('flutter_timezone');
  final calls = <MethodCall>[];
  test('Android GMT zone can schedule local reminders', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(zoneChannel, (call) async => 'GMT');
    final service = NativeLocalNotificationService();
    addTearDown(service.dispose);
    expect((await service.inspect()).allowed, isTrue);
    final date = notificationFixture('sample').date;
    expect(service.resolve(date, 600).toUtc().hour, 10);
  });
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          zoneChannel,
          (call) async => 'America/Sao_Paulo',
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'initialize' => true,
            'getNotificationAppLaunchDetails' => {
              'notificationLaunchedApp': true,
              'notificationResponse': {
                'id': 1,
                'payload': notificationFixture('a').payload,
                'notificationResponseType': 0,
              },
            },
            'areNotificationsEnabled' => true,
            'canScheduleExactNotifications' => false,
            'getNotificationChannels' => [],
            'pendingNotificationRequests' => [],
            'requestNotificationsPermission' => true,
            'requestExactAlarmsPermission' => true,
            _ => null,
          };
        });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(zoneChannel, null);
  });
  test(
    'status uses private expiring preview and one actionable timer',
    () async {
      final service = TaskStatusService();
      final now = DateTime.utc(2027, 1, 2, 9);
      final reminder = notificationFixture(
        'a',
        fireAt: now.add(const Duration(minutes: 10)),
      );
      final status = ReminderSnapshot(
        enabled: true,
        availability: ReminderAvailability.ready,
        queued: [reminder],
      );
      final session = FocusSession(taskId: 'x', logId: 'log').start(now);
      for (final tick in [0, 1]) {
        await service.update(
          status: status,
          session: session,
          title: 'Walk',
          pt: true,
          now: now.add(Duration(seconds: tick)),
        );
      }
      final shown = calls
          .where((c) => c.method == 'show')
          .map((c) => c.arguments as Map)
          .toList();
      expect(shown, hasLength(2));
      final preview = shown.singleWhere(
        (m) => m['payload'] == reminder.payload,
      );
      final timer = shown.singleWhere((m) => m['title'] == 'Walk');
      expect(timer['id'], isNot(preview['id']));
      expect(preview['body'], contains('Próxima'));
      expect(preview['platformSpecifics']['timeoutAfter'], 600000);
      expect(timer['platformSpecifics']['ongoing'], isTrue);
      expect(timer['platformSpecifics']['chronometerCountDown'], isTrue);
      expect(
        timer['platformSpecifics']['visibility'],
        NotificationVisibility.private.index,
      );
      expect(timer['platformSpecifics']['actions'].single['title'], 'Pausar');
      await service.update(
        status: ReminderSnapshot(
          enabled: false,
          availability: ReminderAvailability.off,
        ),
        session: session,
        title: 'Walk',
        pt: true,
        now: now,
      );
      expect(
        calls.where((c) => c.method == 'cancel').map((c) => c.arguments['id']),
        containsAll([preview['id'], timer['id']]),
      );
    },
  );
  test(
    'a focus action arriving during startup waits for opt-in verification',
    () async {
      final native = NativeLocalNotificationService();
      addTearDown(native.dispose);
      await native.inspect();
      final now = DateTime.utc(2026, 12, 3, 12);
      final harness = FocusHarness(FakeFocusStore(), () => now)
        ..add(homeTask('walk', title: 'Walk'));
      final focus = harness.model();
      addTearDown(focus.dispose);
      await focus.begin(harness.task('walk'));
      final notifications = NotificationViewModel(
        refresh: ({bool request = false, bool timing = false}) async =>
            ReminderSnapshot(
              enabled: true,
              availability: ReminderAvailability.ready,
            ),
        setEnabled: (_) async {},
      );
      addTearDown(notifications.dispose);
      addTearDown(bindTaskStatus(notifications, focus, () => false, () => now));
      handleFocusAction(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          id: TaskStatusService.focusId,
          actionId: TaskStatusService.toggle,
          payload: focus.session!.actionToken,
        ),
      );
      await pumpEventQueue();
      expect(focus.session!.isRunning, isFalse);
      await notifications.refresh();
      await pumpEventQueue();
      expect(focus.session!.isRunning, isTrue);
    },
  );

  test('status times read like the ones in the app', () async {
    final now = DateTime.utc(2027, 1, 2, 9);
    final reminder = notificationFixture(
      'a',
      fireAt: now.add(const Duration(minutes: 10)),
    );
    final paused = FocusSession(
      taskId: 'x',
      logId: 'log',
    ).start(now).pause(now.add(const Duration(milliseconds: 90400))).session;
    final start = reminder.startAt.toLocal();
    final minute = start.minute.toString().padLeft(2, '0');
    final hour12 = start.hour % 12 == 0 ? 12 : start.hour % 12;
    for (final (pt, time) in [
      (false, '$hour12:$minute ${start.hour < 12 ? 'AM' : 'PM'}'),
      (true, '${start.hour.toString().padLeft(2, '0')}:$minute'),
    ]) {
      calls.clear();
      await TaskStatusService().update(
        status: ReminderSnapshot(
          enabled: true,
          availability: ReminderAvailability.ready,
          queued: [reminder],
        ),
        session: paused,
        title: 'Walk',
        pt: pt,
        now: now,
      );
      final bodies = [
        for (final c in calls.where((c) => c.method == 'show'))
          (c.arguments as Map)['body'] as String,
      ];
      // 23:29.6 is left, which the app shows as 23:30.
      expect(bodies, contains(endsWith('· 23:30')));
      expect(bodies, contains(endsWith(' $time')));
    }
  });

  test('native initialization has no permission prompt and supports cold-launch payload', () async {
    final service = NativeLocalNotificationService();
    addTearDown(service.dispose);
    final tap = service.taps.first;
    final c = await service.inspect();
    expect(c.allowed, true);
    expect(c.precise, false);
    expect(c.zone, 'America/Sao_Paulo');
    expect(calls.any((c) => c.method.startsWith('request')), false);
    expect(await tap, notificationFixture('a').payload);
    await service.inspect(request: true, timing: true);
    expect(calls.where((c) => c.method == 'initialize').length, 1);
    expect(
      calls.any((c) => c.method == 'requestNotificationsPermission'),
      true,
    );
  });
  test('native scheduling uses OS time-zone alarm, private visibility and selected locale', () async {
    final service = NativeLocalNotificationService();
    addTearDown(service.dispose);
    await service.inspect();
    final reminder = notificationFixture(
      'a',
      fireAt: DateTime.now().toUtc().add(const Duration(days: 1)),
    );
    await service.schedule(17, reminder, pt: true, precise: false);
    final args =
        calls.singleWhere((c) => c.method == 'zonedSchedule').arguments as Map;
    expect(args['id'], 17);
    expect(args['timeZoneName'], 'America/Sao_Paulo');
    // The text shows the day in the device's zone, not in UTC.
    final start = tz.TZDateTime.from(reminder.startAt, tz.local);
    final day = start.day.toString().padLeft(2, '0');
    final month = start.month.toString().padLeft(2, '0');
    expect(args['body'], contains('Sua tarefa'));
    expect(args['body'], contains(' em $day/$month/${start.year} às '));
    expect(args['title'], 'Authored title');
    expect(args['payload'], reminder.payload);
    expect(args['platformSpecifics']['scheduleMode'], isNotNull);
    expect(
      args['platformSpecifics']['visibility'],
      NotificationVisibility.private.index,
    );
  });
}
