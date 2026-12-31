import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:app/app/activity_monitor_app.dart';
import 'package:app/app/dependencies/database_dependencies.dart';
import 'package:app/app/runtime_profile.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final profile = RuntimeProfile.current();
  if (Platform.isLinux) {
    const channel = OptionalMethodChannel('activity_monitor/window');
    channel.invokeMethod<void>('setTitle', profile.title);
  }
  runApp(
    ProviderScope(
      overrides: [runtimeProfileProvider.overrideWithValue(profile)],
      child: const ActivityMonitorApp(),
    ),
  );
}
