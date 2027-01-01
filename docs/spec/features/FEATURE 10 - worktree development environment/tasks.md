# SECTION 3: TASKS

From the [spec](spec.md) and the [plan](plan.md). The original tasks, 1 to 4, and
the revision with Tasks 5 and 6 were approved by the user on 2026-12-24. The lock
wait and the double Retry guard in Task 6 were approved on 2026-12-25.

## Required context

Read [Constitution](../../project/constitution.md) always, and
[Conventions](../../project/conventions.md) before changing production code.
Follow Red, Green, Refactor in that order. Check an item only after verifying it.

## Task 1: Separate the data and identify the run

**What to build:** Profile detection, a separate database for each profile, and
the matching window title.
**Files:** `app/lib/app/runtime_profile.dart`,
`app/lib/app/dependencies/database_dependencies.dart`, `app/lib/main.dart`,
`app/linux/runner/my_application.cc`, `app/test/runtime_profile_test.dart`,
`app/test/database_startup_test.dart`
**Acceptance criteria:** AC-DEV-003 to AC-DEV-008
**Dependencies:** none

- [x] Exercise development startup against temporary support and verify failure.
- [x] Cover build modes, Git discovery, overrides, hostile names and collisions.
- [x] Verify the selected path and database migrations with startup tests.
- [x] Connect the title to the same profile, including the Linux window.
- [x] Run the application from a worktree and confirm that a separate database is
      created and the existing one is unchanged.

## Task 2: Document profiles and reset

**What to build:** Where each profile keeps its data, and how to reset one.
**Files:** `app/README.md`
**Acceptance criteria:** AC-DEV-009
**Dependencies:** Task 1

- [x] Document profile selection, data locations and the reset of one profile.
- [x] Follow the documented reset for one of two temporary profiles, and confirm
      that it starts empty and the other is unchanged.

## Task 3: Test worktree creation

**What to build:** Automated tests for `create_worktree.sh`, run against a
temporary repository with a stand-in for the `flutter` command, so that they need
neither the network nor real worktrees.
**Files likely affected:** `app/test/worktree_scripts_test.dart` (create),
`.agents/skills/git-worktree/scripts/create_worktree.sh` only if a test shows a
defect
**Acceptance criteria:** AC-DEV-001. An unsafe branch name, an existing
destination and a branch that is open elsewhere are each rejected, with existing
worktrees unchanged.
**Dependencies:** none

- [x] Write a test that creates a new branch and an existing branch in the default
      location, including when started from another worktree.
- [x] Write a test for each rejected case, comparing the worktree list before and
      after.
- [x] Break the script temporarily to confirm that each test can fail, since the
      behavior already exists.
- [x] Run `dart format .`, `flutter analyze` and `flutter test`.

## Task 4: Launch on Linux by default

**What to build:** `run_flutter.sh` starts the Linux application when no device is
given. A browser is used only when chosen explicitly.
**Files likely affected:** `.agents/skills/git-worktree/scripts/run_flutter.sh`,
`app/test/worktree_scripts_test.dart`, `.agents/skills/git-worktree/SKILL.md`
**Acceptance criteria:** AC-DEV-002. Without options, the device is `linux` and no
browser option is passed. Occupied ports are skipped.
**Dependencies:** Task 3

- [x] Write a test, with a stand-in for `flutter`, that expects `linux` by default,
      and see it fail.
- [x] Change the default and the help text, and see the test pass.
- [x] Write a test that occupies the first port range and expects another one, and
      confirm that it can fail.
- [x] Update the skill's examples, and say that the browser is not supported.
- [x] Start two checkouts together on Linux and confirm that both keep running.
- [x] Run `dart format .`, `flutter analyze` and `flutter test`.

## Task 5: Correct the scripts, the reserved name and the missing tests

**What to build:** Corrections to the two scripts and to the reserved profile
name, and tests for behavior that had none.
**Files:** `.agents/skills/git-worktree/scripts/`,
`.agents/skills/git-worktree/SKILL.md`, `app/lib/app/runtime_profile.dart`,
`app/README.md`, `app/test/worktree_scripts_test.dart`,
`app/test/runtime_profile_test.dart`, `app/test/database_startup_test.dart`
**Acceptance criteria:** AC-DEV-001, AC-DEV-002, AC-DEV-006, AC-DEV-007 and
AC-DEV-008
**Dependencies:** Tasks 3 and 4

- [x] Place the linked worktree of the tests under another parent, and confirm that
      a default location taken from the current checkout fails.
- [x] Test the commit of a new branch, the start point, and the arguments that are
      passed on to Flutter.
- [x] Give desktop applications the printed VM service port, and confirm with a
      Linux run that the application listens on it.
- [x] Test that a corrupt development database is reported, without creating or
      changing a release file.
- [x] Create a branch that exists only on a remote from that remote branch, and
      track it. A given start point wins, and several matching remotes are rejected.
- [x] Keep the worktree when its dependencies cannot be prepared, exit with an
      error, and print the commands that finish or remove it.
- [x] Reject the branch name `@` before anything is written.
- [x] Encode a profile or worktree called `dev`, in any letter case.
- [x] Run `dart format .`, `flutter analyze` and `flutter test`.

## Task 6: Report a database that cannot be opened

**What to build:** A visible message as soon as startup fails, a Retry button that
works, a wait for short database locks, and a destination that `CDPATH` cannot
change.
**Files:** `app/lib/app/dependencies/database_dependencies.dart`,
`app/lib/app/dependencies/profile_dependencies.dart`,
`app/lib/app/dependencies/app_dependencies.dart`,
`app/lib/data/services/database/app_database.dart`,
`app/lib/data/services/database/wait_for_locks.dart`,
`app/lib/data/services/goal_database.dart`,
`app/test/database_startup_test.dart`, `app/test/database_initialization_test.dart`,
`app/test/worktree_scripts_test.dart`,
`.agents/skills/git-worktree/scripts/create_worktree.sh`, `app/README.md`,
[spec.md](spec.md)
**Acceptance criteria:** AC-DEV-001 and AC-DEV-007
**Dependencies:** Task 5

- [x] With the default retry settings, see tests fail for a corrupt database on the
      first screen and for a database exception while the calendar data loads.
- [x] Turn off automatic retry for the database, the profile repository and the
      calendar data, and see both tests pass. After a failed startup, the user can
      reach only the first screen.
- [x] See a test fail in which Retry does not open a repaired database, and make
      Retry start the database again.
- [x] See a test fail in which selecting Retry twice at once starts the database
      twice, and start it only when it is not already starting.
- [x] See tests fail for a lock that another connection holds briefly during startup
      and for one that is never released. Wait up to 5 seconds of elapsed time, with
      the same code as the goals, and then report the failure.
- [x] Resolve a relative destination in the current directory when `CDPATH` is set,
      with a test that was seen failing.
- [x] Describe the failure message, retries and the old `dev` folder in
      `app/README.md`.
- [x] Add the remote-only branch and the failed dependencies to the edge cases of
      the spec.
- [x] Run `dart format .`, `flutter analyze` and `flutter test`.

## Task 7: Use the worktree tools on Windows

**What to build:** The launch helper needs only Bash, Git and Flutter, because
Windows has no Python by default. Claude offers the `/worktree` command that
OpenCode already had.
**Files:** `.agents/skills/git-worktree/scripts/`,
`app/test/worktree_scripts_test.dart`, `.agents/skills/git-worktree/SKILL.md`,
`.claude/commands`
**Acceptance criteria:** AC-DEV-002
**Dependencies:** Task 5

- [x] Write a test in which `python3` only reports that it is missing, and see the
      helper fail without Python on Windows.
- [x] Look for free ports with Dart, and see the script tests pass.
- [x] Start the Windows application with the helper beside another run, and confirm
      that both keep running on the printed ports.
- [x] Explain in the skill that Windows needs a short destination, after a long
      worktree name made the build exceed the path limit.
- [x] Link `.claude/commands` to the OpenCode commands, and confirm that Claude
      loads `/worktree`.
- [x] Explain in the skill how to restore skill links that Git checked out as text.
- [x] Run `dart format .`, `flutter analyze` and `flutter test`.

## Task 8: Check the Windows tools on Windows

**What to build:** The port search is tested on Windows too, and restoring the skill
links works when one is already missing.
**Files:** `app/test/worktree_scripts_test.dart`, `.agents/skills/git-worktree/SKILL.md`
**Acceptance criteria:** AC-DEV-002
**Dependencies:** Task 7

- [x] Test on every platform that the port search returns four free ports and skips
      a range with a port in use.
- [x] Restore the links when some of them are already missing.

## Review checkpoint

Confirmed by the user on 2026-12-24: Linux is the platform when no device is
given, and these tests run with the rest of the suite.

## Assumptions to review

1. Assumption: The main checkout keeps one development database for all its
   branches. — Impact: MEDIUM
   Assumption answer: Accepted on 2026-12-24.

2. Assumption: Removing a worktree leaves its development data in place. —
   Impact: LOW
   Assumption answer: Accepted on 2026-12-24.

3. Assumption: Running in a browser is not supported. — Impact: LOW
   Assumption answer: Accepted on 2026-12-24.

4. Assumption: Linux is the right default for the launch helper, and the browser
   options stay available when chosen explicitly. — Impact: LOW
   Assumption answer: Accepted on 2026-12-24.
