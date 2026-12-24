import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

final class RuntimeProfile {
  const RuntimeProfile.development() : this._(false, null);
  const RuntimeProfile._(this._release, this._name);

  final bool _release;
  final String? _name;

  static RuntimeProfile current() {
    const release = kReleaseMode && !kProfileMode;
    try {
      return RuntimeProfile.detect(
        isRelease: release,
        environment: release ? null : Platform.environment,
        start: release ? null : Directory.current,
      );
    } on Exception {
      return const RuntimeProfile.development();
    }
  }

  factory RuntimeProfile.detect({
    required bool? isRelease,
    required Map<String, String>? environment,
    required Directory? start,
  }) {
    if (isRelease == true) return const RuntimeProfile._(true, null);
    final override = environment?['ACTIVITY_MONITOR_PROFILE'];
    final name = override != null && override.trim().isNotEmpty
        ? override
        : _worktreeName(start);
    return RuntimeProfile._(false, name == null ? null : _component(name));
  }

  String get title =>
      _release ? 'Activity Monitor' : 'Activity Monitor - ${_name ?? 'dev'}';

  Directory dataDirectory(Directory support) {
    if (_release) return support;
    var directory = support;
    final parts = _name == null ? ['dev'] : ['dev', 'worktrees', _name];
    for (final part in parts) {
      directory = Directory('${directory.path}/$part');
      if (Link(directory.path).existsSync()) {
        throw const FileSystemException('Linked development directory');
      }
    }
    if (Link('${directory.path}/activity_monitor.db').existsSync()) {
      throw const FileSystemException('Linked development database');
    }
    return directory;
  }

  // Reserve ~ for encoded names so a literal slug cannot alias an escape, and
  // dev for the title of the unnamed profile.
  static String _component(String name) {
    if (RegExp(r'^[a-zA-Z0-9_-][a-zA-Z0-9._-]*$').hasMatch(name) &&
        (!(Platform.isWindows || Platform.isMacOS) ||
            name == name.toLowerCase()) &&
        !name.endsWith('.') &&
        !RegExp(
          r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)',
          caseSensitive: false,
        ).hasMatch(name) &&
        name.toLowerCase() != 'dev') {
      return name;
    }
    final hex = utf8
        .encode(name)
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'));
    return '~${hex.join()}';
  }

  static String? _worktreeName(Directory? start) {
    try {
      var directory = start?.absolute;
      while (directory != null) {
        final marker = File('${directory.path}/.git');
        final type = FileSystemEntity.typeSync(marker.path, followLinks: false);
        if (type == FileSystemEntityType.file) {
          if (marker.lengthSync() > 8192) return null;
          final match = RegExp(
            r'^gitdir: (?:[^\r\n\x00]*[\\/])?worktrees[\\/]([^\\/\r\n\x00]+)\r?\n?$',
          ).firstMatch(marker.readAsStringSync());
          final name = match?.group(1);
          if (name == null ||
              name.trim().isEmpty ||
              name == '.' ||
              name == '..') {
            return null;
          }
          return name;
        }
        if (type != FileSystemEntityType.notFound) return null;
        final parent = directory.parent;
        if (parent.path == directory.path) break;
        directory = parent;
      }
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
    return null;
  }
}
