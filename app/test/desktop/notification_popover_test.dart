import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/domain/models/task_reminder.dart';
import 'package:app/ui/notifications/view_models/notification_view_model.dart';
import 'package:app/ui/notifications/views/notification_panel.dart';

import 'wide_app.dart';

final _bell = find.byTooltip('Open notifications');

Future<void> _open(WidgetTester tester, {Size? size, double scale = 1}) async {
  final model = NotificationViewModel(
    refresh: ({request = false, timing = false}) async => ReminderSnapshot(
      enabled: false,
      availability: ReminderAvailability.off,
    ),
    setEnabled: (_) async {},
  );
  addTearDown(model.dispose);
  await model.refresh();
  final app = WideApp()..notifications = model;
  await app.pump(tester, size: size ?? const Size(1280, 720), scale: scale);
  await tester.tap(_bell);
  await tester.pumpAndSettle();
}

bool _bellFocused(WidgetTester tester) => Focus.of(
  tester.element(find.descendant(of: _bell, matching: find.byType(Icon))),
).hasPrimaryFocus;

void main() {
  testWidgets('notifications open as a 400 popover under the bell', (
    tester,
  ) async {
    await _open(tester);

    final panel = tester.getRect(find.byType(NotificationPanel));
    final bell = tester.getRect(_bell);
    expect(find.byType(BottomSheet), findsNothing);
    expect(panel.width, 400);
    expect(panel.top, greaterThanOrEqualTo(bell.bottom));
    expect(panel.top, lessThan(bell.bottom + 24));
    // Right-aligned with the bell, unless that would leave the window.
    expect(panel.right, closeTo(max(bell.right, 416), 2));
    expect(panel.bottom, lessThanOrEqualTo(720));
  });

  for (final (way, close) in <(String, Future<void> Function(WidgetTester))>[
    ('Escape', (t) => t.sendKeyEvent(LogicalKeyboardKey.escape)),
    ('a click outside', (t) => t.tapAt(const Offset(1000, 600))),
    ('its close button', (t) => t.tap(find.byTooltip('Close notifications'))),
  ]) {
    testWidgets('the popover closes with $way and returns to the bell', (
      tester,
    ) async {
      await _open(tester);

      await close(tester);
      await tester.pumpAndSettle();

      expect(find.byType(NotificationPanel), findsNothing);
      expect(_bellFocused(tester), isTrue);
    });
  }

  testWidgets('the popover fits a small window with doubled text', (
    tester,
  ) async {
    await _open(tester, size: const Size(840, 600), scale: 2);

    final panel = tester.getRect(find.byType(NotificationPanel));
    expect(panel.left, greaterThanOrEqualTo(0));
    expect(panel.right, lessThanOrEqualTo(840));
    expect(panel.bottom, lessThanOrEqualTo(600));
    await tester.ensureVisible(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(find.text('Refresh').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
