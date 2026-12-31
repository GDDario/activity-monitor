import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/ui/tracking/view_models/tracking_view_model.dart';

import 'tracking_pages_fake.dart';

void main() {
  late TrackingPagesFake fake;
  late TrackingViewModel model;

  setUp(() async {
    fake = TrackingPagesFake()..addFinished('a', 'Atlas', days: [9]);
    model = TrackingViewModel(
      fake,
      newId: () => 'new',
      clock: () => DateTime(2026, 11, 17, 10),
    );
    await model.load('a');
  });

  test('a refresh that fails keeps what is shown and recovers', () async {
    fake.unavailable = true;
    await model.refresh();
    expect(model.detail!.title, 'Atlas');
    expect(model.failure, 'storageUnavailable');
    expect(model.busy, isFalse);

    fake
      ..unavailable = false
      ..addFinished('a', 'Atlas, revised');
    await model.refresh();
    expect(model.detail!.title, 'Atlas, revised');
    expect(model.failure, isNull);
  });

  test('a refresh does not hide why a command failed', () async {
    fake.conflict = true;
    await model.lifecycle(finish: false);
    await model.refresh();
    expect(model.failure, 'staleRevision');
  });

  test('a refresh read before a command does not undo what it shows', () async {
    final reading = fake.held = Completer<void>();
    final refreshed = model.refresh();
    fake.held = null;
    await model.lifecycle(finish: false);
    reading.complete();
    await refreshed;
    expect(model.detail!.setup.finished, isFalse);
  });

  test('a task reopened elsewhere is not finished by reopening it', () async {
    await fake.lifecycle('a', 0, false, '2026-11-17');
    fake.reopened.clear();
    await model.refresh();
    await model.lifecycle(finish: false);
    expect(fake.reopened, isEmpty);
    expect(model.detail!.setup.finished, isFalse);
  });

  test('a refresh after disposal does nothing', () async {
    final reading = fake.held = Completer<void>();
    final refreshed = model.refresh();
    model.dispose();
    reading.complete();
    await refreshed;
  });
}
