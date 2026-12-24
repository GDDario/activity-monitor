import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'package:app/app/runtime_profile.dart';
import 'package:app/data/services/database/app_database.dart';

final uuidProvider = Provider<Uuid>((ref) => const Uuid());
final runtimeProfileProvider = Provider<RuntimeProfile>(
  (ref) => const RuntimeProfile.development(),
);
final databaseDirectoryProvider = Provider<Future<Directory> Function()>(
  (ref) => getApplicationSupportDirectory,
);

/// Keeps Riverpod from retrying a provider that reports a startup failure.
///
/// By default it retries exceptions for about 38 seconds, and the failure stays
/// hidden meanwhile, or forever when nothing listens to the provider.
Duration? neverRetry(int retryCount, Object error) => null;

final databaseInitializationProvider = FutureProvider<String>(retry: neverRetry, (
  ref,
) async {
  try {
    final profile = ref.watch(runtimeProfileProvider);
    final support = await ref.watch(databaseDirectoryProvider)();
    final directory = profile.dataDirectory(support);
    await directory.create(recursive: true);
    final path = '${directory.path}/activity_monitor.db';
    await compute(initializeDatabaseAtPath, path);
    return path;
  } catch (error) {
    debugPrint(
      'Database initialization failed (${error.runtimeType}); task data is unavailable.',
    );
    rethrow;
  }
});
