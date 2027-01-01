import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Runs the port search by itself on every platform, and the Bash scripts
/// against a temporary repository. A stand-in for `flutter` records its calls,
/// so nothing is downloaded, built or launched.
void main() {
  group('find_free_ports.dart', () {
    const checkout = '/projects/activity-monitor';

    test('returns four consecutive free ports', () async {
      final ports = await _findFreePorts(checkout);

      expect(ports, hasLength(4));
      expect(ports, [for (var i = 0; i < 4; i++) ports.first + i]);
      for (final port in ports) {
        final listener = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          port,
        );
        await listener.close();
      }
    });

    test('returns the same ports for the same path', () async {
      expect(await _findFreePorts(checkout), await _findFreePorts(checkout));
    });

    test('accepts a path with a space', () async {
      expect(await _findFreePorts('/my projects/monitor'), hasLength(4));
    });

    test('skips a range when any of its ports is in use', () async {
      final first = await _findFreePorts(checkout);

      for (final port in first) {
        final listener = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          port,
        );
        try {
          final next = await _findFreePorts(checkout);
          expect(
            next.toSet().intersection(first.toSet()),
            isEmpty,
            reason: '$port is in use',
          );
        } finally {
          await listener.close();
        }
      }
    });
  });

  group(
    'worktree scripts',
    () {
      late _Sandbox sandbox;

      setUp(() {
        sandbox = _Sandbox.create();
        addTearDown(sandbox.delete);
      });

      group('create_worktree.sh', () {
        for (final fromWorktree in [false, true]) {
          final origin = fromWorktree
              ? 'started from another worktree'
              : 'started from the main checkout';

          test('creates a new branch in the default location, $origin', () {
            final current = fromWorktree ? sandbox.linked : sandbox.main;
            final commit = sandbox.commitOf('HEAD', at: current);
            final before = sandbox.snapshot();

            final result = sandbox.createWorktree([
              'feature/new',
            ], from: current);

            expect(result.exitCode, 0, reason: '${result.stderr}');
            final created = sandbox.expectCreated(
              'feature/new',
              'feature-new',
              before,
            );
            expect(sandbox.commitOf('HEAD', at: created), commit);
          });

          test('opens an existing branch in the default location, $origin', () {
            final commit = sandbox.commitOf('feature/existing');
            final before = sandbox.snapshot();

            final result = sandbox.createWorktree([
              'feature/existing',
            ], from: fromWorktree ? sandbox.linked : sandbox.main);

            expect(result.exitCode, 0, reason: '${result.stderr}');
            final created = sandbox.expectCreated(
              'feature/existing',
              'feature-existing',
              before,
            );
            expect(sandbox.commitOf('HEAD', at: created), commit);
          });
        }

        test('creates a new branch from the given start point', () {
          final commit = sandbox.commitOf('feature/existing');
          final destination = '${sandbox.root}/chosen';

          final result = sandbox.createWorktree([
            'feature/new',
            destination,
            'feature/existing',
          ]);

          expect(result.exitCode, 0, reason: '${result.stderr}');
          expect(
            sandbox.git(['branch', '--show-current'], at: destination),
            'feature/new',
          );
          expect(sandbox.commitOf('HEAD', at: destination), commit);
        });

        test('keeps a relative destination when CDPATH has the same name', () {
          final decoy = '${sandbox.root}/decoy';
          Directory('$decoy/chosen/app').createSync(recursive: true);
          sandbox.extraEnvironment = {'CDPATH': decoy};

          final result = sandbox.createWorktree(['feature/new', 'chosen']);

          expect(result.exitCode, 0, reason: '${result.stderr}');
          expect(sandbox.flutterCall, [
            '${sandbox.main}/chosen/app',
            'pub',
            'get',
          ]);
          expect(
            result.stdout,
            contains('Worktree ready: ${sandbox.main}/chosen\n'),
          );
        });

        test('opens a branch that exists only on the remote and tracks it', () {
          final commit = sandbox.addRemoteBranch('origin', 'feature/remote');
          final before = sandbox.snapshot();

          final result = sandbox.createWorktree(['feature/remote']);

          expect(result.exitCode, 0, reason: '${result.stderr}');
          final created = sandbox.expectCreated(
            'feature/remote',
            'feature-remote',
            before,
          );
          expect(sandbox.commitOf('HEAD', at: created), commit);
          expect(
            sandbox.git([
              'rev-parse',
              '--symbolic-full-name',
              '@{upstream}',
            ], at: created),
            'refs/remotes/origin/feature/remote',
          );
        });

        test('prefers the given start point to a remote branch', () {
          sandbox.addRemoteBranch('origin', 'feature/remote');
          final commit = sandbox.commitOf('feature/existing');
          final destination = '${sandbox.root}/chosen';

          final result = sandbox.createWorktree([
            'feature/remote',
            destination,
            'feature/existing',
          ]);

          expect(result.exitCode, 0, reason: '${result.stderr}');
          expect(sandbox.commitOf('HEAD', at: destination), commit);
        });

        test('rejects a branch that exists on several remotes', () {
          sandbox
            ..addRemoteBranch('origin', 'feature/remote')
            ..addRemoteBranch('upstream', 'feature/remote');
          final before = sandbox.snapshot();

          final result = sandbox.createWorktree(['feature/remote']);

          expect(result.exitCode, isNot(0));
          expect(result.stderr, contains('origin/feature/remote'));
          expect(result.stderr, contains('upstream/feature/remote'));
          expect(sandbox.snapshot(), before);
          expect(Directory(sandbox.worktrees).existsSync(), isFalse);
        });

        group('when the dependencies cannot be prepared', () {
          late ProcessResult result;
          final created = 'activity-monitor.worktrees/feature-new';

          setUp(() {
            sandbox.flutterExitCode = 69;
            result = sandbox.createWorktree(['feature/new']);
            sandbox.flutterExitCode = 0;
          });

          test('keeps the worktree and prints how to finish it', () {
            expect(result.exitCode, isNot(0));
            expect(result.stdout, isNot(contains('Worktree ready')));
            expect(Directory('${sandbox.root}/$created').existsSync(), isTrue);

            sandbox
              ..forgetFlutterCall()
              ..runPrinted(result, 'To finish it: ');

            expect(sandbox.flutterCall, [
              '${sandbox.root}/$created/app',
              'pub',
              'get',
            ]);
          });

          test('prints how to remove it', () {
            sandbox.runPrinted(result, 'To remove it: ');

            expect(Directory('${sandbox.root}/$created').existsSync(), isFalse);
            expect(
              sandbox.git(['worktree', 'list', '--porcelain']),
              isNot(contains(created)),
            );
          });
        });

        test('rejects unsafe branch names', () {
          final before = sandbox.snapshot();

          for (final name in [
            '../escape',
            '--force',
            'a..b',
            'with space',
            '@',
          ]) {
            final result = sandbox.createWorktree([name]);

            expect(result.exitCode, isNot(0), reason: name);
            expect(result.stderr, contains('not a valid branch name'));
            expect(sandbox.snapshot(), before, reason: name);
          }
          // The name is checked before anything is written.
          expect(Directory(sandbox.worktrees).existsSync(), isFalse);
          expect(sandbox.flutterCall, isNull);
        });

        test('rejects a destination that already exists', () {
          final destination = Directory('${sandbox.worktrees}/feature-new')
            ..createSync(recursive: true);
          final note = File('${destination.path}/note.txt')
            ..writeAsStringSync('keep');
          // Git itself accepts an empty directory, the script must not.
          final empty = Directory('${sandbox.root}/empty')..createSync();
          final before = sandbox.snapshot();

          for (final arguments in [
            ['feature/new'],
            ['feature/new', empty.path],
          ]) {
            final result = sandbox.createWorktree(arguments);

            expect(result.exitCode, isNot(0), reason: '$arguments');
            expect(result.stderr, contains('Destination already exists'));
            expect(sandbox.snapshot(), before, reason: '$arguments');
          }
          expect(note.readAsStringSync(), 'keep');
          expect(empty.listSync(), isEmpty);
          expect(sandbox.flutterCall, isNull);
        });

        test('rejects a branch that is open in another worktree', () {
          final before = sandbox.snapshot();

          final result = sandbox.createWorktree([
            'feature/open',
            '${sandbox.root}/second',
          ]);

          expect(result.exitCode, isNot(0));
          expect(result.stderr, contains(sandbox.linked));
          expect(sandbox.snapshot(), before);
          expect(Directory('${sandbox.root}/second').existsSync(), isFalse);
          expect(sandbox.flutterCall, isNull);
        });
      });

      group('run_flutter.sh', () {
        test('starts the Linux application without options', () {
          final run = sandbox.runFlutter();

          expect(run.directory, '${sandbox.main}/app');
          expect(run.arguments.take(4), [
            'run',
            '--print-dtd',
            '--device-id',
            'linux',
          ]);
          expect(
            run.arguments.where((argument) => argument.startsWith('--web')),
            isEmpty,
          );
        });

        test('uses a browser when it is chosen explicitly', () {
          final run = sandbox.runFlutter(['--device', 'chrome']);

          expect(run.option('--device-id'), 'chrome');
          expect(run.option('--web-port'), '${run.ports['web']}');
          expect(
            run.option('--web-browser-debug-port'),
            '${run.ports['browser-debug']}',
          );
        });

        // A desktop application takes its port from the device option and
        // ignores the host one, which is for forwarded connections.
        for (final (device, used, unused) in [
          ('linux', '--device-vmservice-port', '--host-vmservice-port'),
          ('macos', '--device-vmservice-port', '--host-vmservice-port'),
          ('windows', '--device-vmservice-port', '--host-vmservice-port'),
          ('chrome', '--host-vmservice-port', '--device-vmservice-port'),
          ('emulator-5554', '--host-vmservice-port', '--device-vmservice-port'),
        ]) {
          test('prints the ports that it gives to Flutter for $device', () {
            final run = sandbox.runFlutter(['--device', device]);

            expect(run.option(used), '${run.ports['vm-service']}');
            expect(run.arguments, isNot(contains(unused)));
            expect(run.option('--dds-port'), '${run.ports['dds']}');
            expect(run.ports.values.toSet(), hasLength(4));
          });
        }

        test('passes the arguments after -- to Flutter', () {
          final run = sandbox.runFlutter([
            '--',
            '--profile',
            '--dart-define=GREETING=good morning',
          ]);

          expect(run.arguments.skip(run.arguments.length - 2), [
            '--profile',
            '--dart-define=GREETING=good morning',
          ]);
          expect(run.arguments, isNot(contains('--')));
        });

        test('needs no Python', () {
          // Windows has a python3 that only points to its store.
          sandbox.addCommand('python3', 'exit 49');

          final run = sandbox.runFlutter();

          expect(run.ports.values.toSet(), hasLength(4));
        });

        test('skips a range when any of its ports is in use', () async {
          final first = sandbox.runFlutter().ports.values.toSet();

          for (final port in first) {
            final listener = await ServerSocket.bind(
              InternetAddress.loopbackIPv4,
              port,
            );
            try {
              final next = sandbox.runFlutter().ports.values.toSet();
              expect(
                next.intersection(first),
                isEmpty,
                reason: '$port is in use',
              );
            } finally {
              await listener.close();
            }
          }
        });
      });
    },
    skip: Platform.isWindows
        ? 'The worktree scripts need Bash and POSIX paths.'
        : false,
  );
}

/// The ports that the script prints for [checkout].
Future<List<int>> _findFreePorts(String checkout) async {
  // Inside `flutter test` the running executable is not Dart, so take the one
  // of the Flutter SDK that the tool names.
  final flutterRoot = Platform.environment['FLUTTER_ROOT']!;
  final dart = Platform.isWindows ? 'dart.exe' : 'dart';
  final script = File(
    '../.agents/skills/git-worktree/scripts/find_free_ports.dart',
  );
  final result = await Process.run(
    '$flutterRoot/bin/cache/dart-sdk/bin/$dart',
    [script.absolute.path, checkout],
  );
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return (result.stdout as String).trim().split(' ').map(int.parse).toList();
}

/// A main checkout on `main`, a linked worktree with `feature/open`, and a
/// `feature/existing` branch that is not open anywhere.
class _Sandbox {
  _Sandbox._(this.root);

  factory _Sandbox.create() {
    // Outside this repository, so that a failed setup cannot reach its Git data.
    final directory = Directory.systemTemp.createTempSync('worktree-scripts-');
    final sandbox = _Sandbox._(directory.resolveSymbolicLinksSync());
    try {
      sandbox._populate();
    } on Object {
      sandbox.delete();
      rethrow;
    }
    return sandbox;
  }

  final String root;

  String get main => '$root/activity-monitor';
  String get linked => '$root/elsewhere/linked';
  String get worktrees => '$root/activity-monitor.worktrees';
  File get _flutterLog => File('$root/flutter.log');

  /// The exit code of the stand-in for `flutter`.
  int flutterExitCode = 0;

  Map<String, String> extraEnvironment = const {};

  /// The parent environment is left out: it may carry Git variables or a
  /// configuration that changes the result.
  Map<String, String> get _environment => {
    'PATH': '$root/bin:${Platform.environment['PATH']}',
    'HOME': root,
    'LC_ALL': 'C',
    'GIT_CONFIG_GLOBAL': '/dev/null',
    'GIT_CONFIG_NOSYSTEM': '1',
    'GIT_AUTHOR_NAME': 'Test',
    'GIT_AUTHOR_EMAIL': 'test@example.com',
    'GIT_COMMITTER_NAME': 'Test',
    'GIT_COMMITTER_EMAIL': 'test@example.com',
    'FLUTTER_LOG': _flutterLog.path,
    'FLUTTER_EXIT_CODE': '$flutterExitCode',
    ...extraEnvironment,
  };

  void _populate() {
    addCommand(
      'flutter',
      r'''printf '%s\n' "$PWD" "$@" > "$FLUTTER_LOG"'''
          '\n'
          r'exit "$FLUTTER_EXIT_CODE"',
    );

    File('$main/app/pubspec.yaml')
      ..createSync(recursive: true)
      ..writeAsStringSync('name: app\n');
    git(['init', '--quiet', '--template=', '--initial-branch=main']);
    git(['add', '.']);
    git(['commit', '--quiet', '--message=first']);
    git(['branch', 'feature/existing']);
    git(['commit', '--quiet', '--allow-empty', '--message=second']);
    git(['worktree', 'add', '--quiet', '-b', 'feature/open', linked]);
    git(['commit', '--quiet', '--allow-empty', '--message=third'], at: linked);
    File('$linked/unsaved.txt').writeAsStringSync('work in progress');
  }

  /// Puts a stand-in for [name] before the real command.
  void addCommand(String name, String script) {
    final command = File('$root/bin/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync('#!/usr/bin/env bash\n$script\n');
    _run('chmod', ['+x', command.path], root);
  }

  void delete() => Directory(root).deleteSync(recursive: true);

  ProcessResult _start(String command, List<String> arguments, String at) =>
      Process.runSync(
        command,
        arguments,
        workingDirectory: at,
        environment: _environment,
        includeParentEnvironment: false,
      );

  String _run(String command, List<String> arguments, String at) {
    final result = _start(command, arguments, at);
    if (result.exitCode != 0) {
      throw StateError('$command $arguments failed: ${result.stderr}');
    }
    return (result.stdout as String).trim();
  }

  String git(List<String> arguments, {String? at}) =>
      _run('git', arguments, at ?? main);

  String commitOf(String revision, {String? at}) =>
      git(['rev-parse', revision], at: at);

  /// Records [branch] as fetched from [remote], with a commit that no local
  /// branch has, and returns the commit. The remote address is never used.
  String addRemoteBranch(String remote, String branch) {
    git(['remote', 'add', remote, '$root/no-such-repository']);
    final commit = git([
      'commit-tree',
      'HEAD^{tree}',
      '-p',
      'HEAD',
      '-m',
      'on $remote',
    ]);
    git(['update-ref', 'refs/remotes/$remote/$branch', commit]);
    return commit;
  }

  /// Runs the command that follows [label] in the error output, from outside
  /// the repository.
  void runPrinted(ProcessResult result, String label) {
    final line = (result.stderr as String)
        .split('\n')
        .singleWhere((line) => line.startsWith(label));
    _run('bash', ['-c', line.substring(label.length)], root);
  }

  void forgetFlutterCall() => _flutterLog.deleteSync();

  ProcessResult createWorktree(List<String> arguments, {String? from}) =>
      _start(_script('create_worktree.sh'), arguments, from ?? main);

  _FlutterRun runFlutter([List<String> arguments = const []]) {
    final result = _start(_script('run_flutter.sh'), arguments, main);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return _FlutterRun(result.stdout as String, flutterCall!);
  }

  static String _script(String name) =>
      File('../.agents/skills/git-worktree/scripts/$name')
          .resolveSymbolicLinksSync();

  /// The directory and arguments of the last `flutter` call, if there was one.
  List<String>? get flutterCall =>
      _flutterLog.existsSync() ? _flutterLog.readAsLinesSync() : null;

  /// What creating a worktree must preserve: the registered worktrees, the
  /// branches, and the state of the existing checkouts.
  ({String worktrees, String branches, String main, String linked})
  snapshot() => (
    worktrees: git(['worktree', 'list', '--porcelain']),
    branches: git([
      'for-each-ref',
      '--format=%(refname) %(objectname)',
      'refs/heads',
    ]),
    main: git(['status', '--porcelain', '--branch']),
    linked: git(['status', '--porcelain', '--branch'], at: linked),
  );

  /// Checks the worktree of [branch] and returns its path.
  String expectCreated(
    String branch,
    String directory,
    ({String worktrees, String branches, String main, String linked}) before,
  ) {
    final created = '$worktrees/$directory';
    expect(Directory(created).existsSync(), isTrue, reason: 'missing $created');
    expect(git(['branch', '--show-current'], at: created), branch);
    expect(flutterCall, ['$created/app', 'pub', 'get']);

    final after = snapshot();
    expect(
      after.worktrees.split('\n\n'),
      containsAll(before.worktrees.split('\n\n')),
    );
    expect(after.worktrees.split('\n\n'), hasLength(3));
    expect(after.main, before.main);
    expect(after.linked, before.linked);
    return created;
  }
}

class _FlutterRun {
  _FlutterRun(String output, List<String> call)
    : directory = call.first,
      arguments = call.sublist(1),
      ports = {
        for (final match in RegExp(r'([a-z-]+)=(\d+)').allMatches(
          output.split('\n').singleWhere((line) => line.startsWith('Ports: ')),
        ))
          match[1]!: int.parse(match[2]!),
      };

  final String directory;
  final List<String> arguments;

  /// The ports that the helper printed, by name.
  final Map<String, int> ports;

  String? option(String name) {
    final index = arguments.indexOf(name);
    return index < 0 ? null : arguments[index + 1];
  }
}
