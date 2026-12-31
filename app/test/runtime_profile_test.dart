import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:app/app/runtime_profile.dart';

void main() {
  late Directory root;
  late Directory start;
  late File marker;

  setUp(() {
    root = Directory('../.scratches')..createSync(recursive: true);
    root = root.createTempSync('profiles-').absolute;
    addTearDown(() => root.deleteSync(recursive: true));
    Directory('${root.path}/.git').createSync();
    start = Directory('${root.path}/checkout/app')..createSync(recursive: true);
    marker = File('${start.parent.path}/.git');
  });

  RuntimeProfile resolve({bool? release = false, String? name}) =>
      RuntimeProfile.detect(
        isRelease: release,
        environment: {'ACTIVITY_MONITOR_PROFILE': ?name},
        start: start,
      );

  test('release ignores environment and checkout', () {
    marker.writeAsStringSync('gitdir: /repo/.git/worktrees/linked');
    final profile = resolve(release: true, name: 'override');
    expect(profile.dataDirectory(root).path, root.path);
    expect(profile.title, 'Activity Monitor');
  });

  test('main checkout and uncertain build mode use dev', () {
    for (final mode in [false, null]) {
      final profile = resolve(release: mode);
      expect(profile.dataDirectory(root).path, '${root.path}/dev');
      expect(profile.title, 'Activity Monitor - dev');
    }
  });

  test('nearest gitfile supplies the Git identifier from a nested cwd', () {
    for (final path in [
      '/repo/.git/worktrees/topic-2',
      r'..\repo\.git\worktrees\topic-2',
    ]) {
      marker.writeAsStringSync('gitdir: $path\r\n');
      expect(
        resolve(name: '  ').dataDirectory(root).path,
        '${root.path}/dev/worktrees/topic-2',
      );
      expect(resolve().title, 'Activity Monitor - topic-2');
      expect(
        resolve(name: 'demo').dataDirectory(root).path,
        '${root.path}/dev/worktrees/demo',
      );
    }
  });

  test('missing process information uses dev', () {
    final profile = RuntimeProfile.detect(
      isRelease: false,
      environment: null,
      start: null,
    );
    expect(profile.dataDirectory(root).path, '${root.path}/dev');
  });

  test('existing links cannot route development into release storage', () {
    Link('${root.path}/dev').createSync(root.path);
    expect(
      () => resolve().dataDirectory(root),
      throwsA(isA<FileSystemException>()),
    );
  }, skip: Platform.isWindows);

  test('malformed metadata stops discovery before an outer worktree', () {
    Directory('${root.path}/.git').deleteSync();
    File('${root.path}/.git')
        .writeAsStringSync('gitdir: /repo/.git/worktrees/outer');
    for (final content in [
      '',
      'wrong',
      'gitdir: /repo/modules/x',
      'gitdir: /worktrees/..',
      'gitdir: /worktrees/',
      'gitdir: /worktrees/a/b',
      'gitdir: /worktrees/a\njunk',
    ]) {
      marker.writeAsStringSync(content);
      expect(resolve().title, 'Activity Monitor - dev', reason: content);
    }
    marker.writeAsBytesSync([255]);
    expect(resolve().title, 'Activity Monitor - dev');
  });

  test('names equal to the reserved dev are encoded', () {
    final main = resolve();
    for (final (name, encoded) in [
      ('dev', '~646576'),
      ('Dev', '~446576'),
      ('DEV', '~444556'),
    ]) {
      marker.writeAsStringSync('gitdir: /repo/.git/worktrees/$name');
      for (final profile in [resolve(), resolve(name: name)]) {
        expect(profile.title, 'Activity Monitor - $encoded');
        expect(profile.title, isNot(main.title));
        expect(
          profile.dataDirectory(root).path,
          '${root.path}/dev/worktrees/$encoded',
        );
      }
    }
    expect(resolve(name: 'dev-2').title, 'Activity Monitor - dev-2');
  });

  test('unsafe names have distinct stable single-component folders', () {
    final paths = <String>{};
    for (final name in [
      '..',
      '.',
      '../x',
      '/x',
      r'C:\x',
      'x',
      'a/b',
      r'a\b',
      'a-b',
      'a b',
      ' x ',
      '~2e',
      '///',
      '日本語',
    ]) {
      final directory = resolve(name: name).dataDirectory(root);
      expect(directory.parent.path, '${root.path}/dev/worktrees');
      final component = directory.uri.pathSegments
          .where((s) => s.isNotEmpty)
          .last;
      expect(component, matches(RegExp(r'^[a-zA-Z0-9._~-]+$')));
      expect(component, isNot(anyOf('.', '..')));
      expect(paths.add(directory.path), isTrue, reason: name);
      expect(resolve(name: name).dataDirectory(root).path, directory.path);
    }
  });
}
