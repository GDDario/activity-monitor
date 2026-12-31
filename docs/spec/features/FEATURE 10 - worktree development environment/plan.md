# SECTION 2: PLAN

From the [spec](spec.md). The original plan and this revision were
approved by the user on 2026-12-24, and the wait for a locked database and the
guard against two Retry presses on 2026-12-25. It records the design as it is
implemented; the [tasks](tasks.md) record how it was verified.

## Required context

Before any change, read [Constitution](../../project/constitution.md). Before
structural or storage changes, read [Architecture](../../project/architecture.md)
and [ADR 0001](../../../adr/0001-use-sqlite.md). Before production code, read
[Conventions](../../project/conventions.md). The spec is the source of truth;
change it first if behavior must differ.

## Architecture impact

No change to the layers and no new packages. The profile is a startup concern: it
is resolved once in `main.dart` and injected through `runtimeProfileProvider` at
the composition boundary. No Use Case is needed.

| Part | File |
|---|---|
| Profile detection, safe names, data directory and title | `app/lib/app/runtime_profile.dart` |
| Provider and database startup | `app/lib/app/dependencies/database_dependencies.dart` |
| Failure message and Retry on the first screen | `app/lib/app/dependencies/profile_dependencies.dart` |
| Wait for a database lock, shared with the goals | `app/lib/data/services/database/wait_for_locks.dart` |
| Startup and window title | `app/lib/main.dart`, `app/lib/app/activity_monitor_app.dart`, `app/linux/runner/my_application.cc` |
| Worktree creation and launch | `.agents/skills/git-worktree/scripts/` |

## Data model changes

No schema change and no migration. Only the location of the database changes,
relative to the application-support directory:

| Run | Database |
|---|---|
| Release | `activity_monitor.db` |
| Main checkout, or no worktree identified | `dev/activity_monitor.db` |
| Worktree or chosen profile | `dev/worktrees/<name>/activity_monitor.db` |

Rollback needs no data migration, because no existing file is moved.

## Application contracts

- `RuntimeProfile.current()` reads the build mode, environment and working
  directory. Any failure returns the unnamed development profile.
- `RuntimeProfile.detect(isRelease, environment, start)` is the testable form.
  Only `isRelease == true` selects release. Otherwise a nonblank
  `ACTIVITY_MONITOR_PROFILE` wins, then the identifier in the nearest `.git`
  file, then the unnamed profile.
- `RuntimeProfile.dataDirectory(support)` returns the directory, and throws
  `FileSystemException` when a development directory or database is a symbolic
  link.
- `RuntimeProfile.title` supplies the title. On Linux it also reaches the native
  window through the `activity_monitor/window` channel.
- Database startup reports the error type only and rethrows. It never tries
  another path.
- The providers of the database, the profile repository and the calendar data turn
  off Riverpod's automatic retry, which hid a startup failure for 38 seconds or
  more. The first screen, which is the only one that the user can reach then,
  reports the failure at once. Its Retry button starts the database again, on the
  same path, unless it is already starting.
- Startup waits up to 5 seconds of elapsed time for a lock of another connection,
  and then reports the failure. It does not use `PRAGMA busy_timeout`, which can
  end much earlier; `wait_for_locks.dart` explains why.

Unsafe names are encoded as `~` plus the hexadecimal bytes of the name. `~` is
reserved, so an encoded name can never equal a literal one. `dev`, in any letter
case, is encoded too, because the title of the main checkout uses it.

The worktree scripts follow these rules:

- `create_worktree.sh` opens an existing local branch. Otherwise it creates the
  branch from the given start point, from the only remote branch of the same name
  as last fetched, which it then tracks, or from `HEAD`. It never fetches, and it
  rejects a branch that several remotes have.
- Unsafe names, existing destinations and ambiguous remote branches are rejected
  before anything is written. Git rejects a branch that is open elsewhere.
- A relative destination belongs to the current directory, even when `CDPATH` is
  set.
- If the dependencies cannot be prepared, the worktree stays, and the script fails
  and prints the commands that finish or remove it.
- `run_flutter.sh` starts `linux` unless a device is given. It passes the VM
  service port as `--device-vmservice-port` to desktop devices, which ignore the
  host option, and as `--host-vmservice-port` to all others.

## Testing strategy

Failing test first, then the minimum implementation, then refactoring. Tests use
temporary directories and synthetic Git metadata, never real application data.

| Criterion | Evidence |
|---|---|
| AC-DEV-003, 005, 006 | `app/test/runtime_profile_test.dart` |
| AC-DEV-004, 007 | `app/test/runtime_profile_test.dart`, `app/test/database_startup_test.dart`, which also opens a corrupt and a locked development database and checks the first screen; `app/test/database_initialization_test.dart` for a lock that is never released |
| AC-DEV-008 | Title values in `app/test/runtime_profile_test.dart`; the native title is checked by hand |
| AC-DEV-001, 002 | `app/test/worktree_scripts_test.dart`; two checkouts running together are checked by hand |
| AC-DEV-009 | By hand, following `app/README.md` |

Gates: `dart format .`, `flutter analyze`, `flutter test`, and
`flutter build linux` when native code changes.

## Remaining work

The [tasks](tasks.md) are complete.

The launch helper checks that its ports are free and releases them before Flutter
takes them, so two starts from one checkout at almost the same time can get the
same ports. The spec supports one run at a time per checkout, as the user decided
on 2026-12-24.

## Security and performance constraints

- The profile name, Git metadata and environment are untrusted input. They can
  only choose a directory inside the development data.
- Logs carry the error type, never paths or activity content.
- Detection runs once at startup and reads at most one small Git file.
- Deliberate bypasses are out of scope, as recorded in the spec.
