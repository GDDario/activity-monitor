# app

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## CI and versioning

On pull requests and pushes to `main`, CI runs `flutter pub get`, checks Dart
formatting, runs `flutter analyze` and `flutter test`, and builds the Linux app
and a debug Android APK.

Keep the app version in `app/pubspec.yaml` as `MAJOR.MINOR.PATCH+BUILD`.
Follow semantic versioning and stay on `0.x` until the first stable release.

## Android build toolchain

The Android build uses Gradle 9.5.0, Android Gradle Plugin 9.3.1, and Kotlin
Gradle Plugin 2.4.20, matching the installed Flutter SDK's template versions.
Keep the wrapper distribution in `android/gradle/wrapper/gradle-wrapper.properties`
and plugin versions in `android/settings.gradle.kts` aligned when upgrading
Flutter. The app explicitly applies the Kotlin Android plugin while
`android.builtInKotlin=false` remains configured.

Build a debug APK from this directory with `flutter build apk --debug`. The first
build after a toolchain upgrade needs network access to download Gradle and the
updated plugins; Flutter's dependency validation should remain enabled.

## Local database and development reset

The native app selects one database at startup. Paths below are relative to
the platform's application-support directory.

| Build and checkout | Database |
| --- | --- |
| Release, including linked checkouts and overrides | `activity_monitor.db` |
| Debug or profile, main checkout or no Git metadata | `dev/activity_monitor.db` |
| Debug or profile, linked checkout or explicit name | `dev/worktrees/<name>/activity_monitor.db` |

Existing data stays at the release location. Development starts fresh and
shows only records from its selected database, including avatars and preferences.
SQLite journal files live alongside that database.

Start from the checkout's `app/` directory. The nearest `.git` file supplies
the final identifier in `gitdir: .../worktrees/<name>`. A directory marker,
missing or malformed metadata, or a device without Git (such as Android)
selects `dev`. To override detection, use a process environment variable,
for example `ACTIVITY_MONITOR_PROFILE=demo flutter run -d linux`. Blank values
are ignored. Runs with the same name share a database within one support root.

Linux shows `Activity Monitor - dev` or `Activity Monitor - <name>` during
development. Simple names like `feature-calendar` keep their spelling.
Unsafe names, and `dev` in any letter case because it identifies the unnamed
profile, use `~` followed by the original UTF-8 bytes in hexadecimal so `a/b`,
`a-b` and `a\\b` select distinct folders. Use the exact suffix shown in the
title for a named folder. Choose a shorter override if the encoded name exceeds
the filesystem's component limit. Data of a profile or worktree already called
`dev` stays in its old folder, `dev/worktrees/dev/`, and is no longer opened.

Startup applies pending
SQLite migrations before calendar data can be read. Web persistence is not yet
configured. If initialization fails, the app keeps the existing database and
opens on a message that the profile is unavailable. It never deletes the database
or retries by itself. After correcting the cause, select **Retry** or restart the
app.

Migrations are registered in `lib/data/services/database/migrations.dart` and
recorded by name and batch in the `migrations` table. SQLite `user_version` is
kept in sync with that history. The pre-release migrations were consolidated
into a single baseline, `migration_0001_baseline.dart`
(`Migration0001Baseline`, recorded as `0001_baseline`), which creates the whole
schema, installs the built-in task types, and adds no sample records. A database
created before the baseline, including a version-1 database without migration
history, is reported unavailable and left untouched. The development reset
below applies only to databases inside `dev/`.

Add a new consecutive migration in its own file under
`lib/data/services/database/migrations/`, using matching zero-padded numbers in
the filename and class name, and register it in numeric order. Do not edit an
already-released migration or rename its recorded identifier. Pending
migrations run in one transaction: if one fails, schema, data, and migration
history roll back together. Plan a data transformation and backup before any
destructive schema change; a transaction rollback is not a downgrade of a
committed database.

## Task cards, editor, and recurring schedules

The task feature adds local creation/editing to Today and Calendar. Both screens
use the same cards and actions. Today derives its filters, pending/done counts
and progress from stored occurrences. Calendar retains its selected date, mode,
cadence filter and participant filter when committed changes refresh its data.

Tasks are stored in canonical `tasks` and `task_occurrences` tables, with tag,
checklist, participant-link and schedule history tables.

New daily and weekly tasks materialize only requested date intervals. An
occurrence keeps its original scheduled slot when postponed; its effective date
determines agenda placement. Deleting one occurrence retains a tombstone so
reloading or restarting cannot regenerate it. It does not delete the series.
Completion, reopening, postponement and deletion affect the selected occurrence;
subtask completion is independent from its parent.

The editor distinguishes shared details/checklist definitions and scheduling
defaults from the selected occurrence's date/time override. Shared details
apply to the task's cards, including past cards. Recurrence edits take effect
from tomorrow and preserve past/today, completed and explicitly modified slots;
historical rule snapshots reconstruct previously unvisited dates. Changing to
one-time stops further repeats from the effective boundary. Daily streaks use
original scheduled dates, including intentional backfilled completions, and
never count future dates.

Timed tasks support Off, At start, 5, 15, 30 and 60 minute reminders. Open the
notification bell to explicitly enable native delivery and grant permission.
Android and iOS schedule notifications through the operating system; other
platforms retain preferences and show unsupported status. Android timing is
approximate unless precise alarms are authorized, and device restrictions may
still delay delivery. The queue contains at most 64 reminders firing in the next
30 days; reopening/resuming the app replenishes recurring reminders. See
`docs/spec/features/FEATURE 7 - notifications/` for behavior and verification.
Notification permission is never requested merely by starting the app or saving
a task.

Completion and deletion offer the latest five-active-second Undo window.
Remaining time survives navigation between Today and Calendar, uses elapsed
time independent of device-clock changes, and pauses/extends for accessible
interaction. Restarting closes the recovery window while preserving committed
data. Conditional task/occurrence revisions prevent stale editors or Undo from
overwriting newer changes.

All aggregate writes and migrations are transactional. A failed write preserves
the editor draft; a failed migration preserves the previous schema, data and
history. No startup error automatically resets the database. Before upgrading
data that must be recoverable, stop the app and retain a consistent
pre-upgrade database backup, including any WAL/SHM companions. Operational
rollback requires restoring that backup with the matching older app while
stopped; preserve/export post-upgrade data before any deliberate conversion.
There is no automatic destructive down migration.

Feature contracts and verification checklists are in
[`../docs/spec/features/FEATURE 3 - tasks/`](../docs/spec/features/FEATURE%203%20-%20tasks/).
Run `dart format .`, `flutter analyze`, and `flutter test` from this directory.
For runtime inspection start Flutter with `--print-dtd`; from a worktree root,
the repository's `.agents/skills/git-worktree/scripts/run_flutter.sh` helper
allocates isolated runtime ports and starts the Linux application unless another
device is given. Running in a browser is not supported. Screenshots and working
artifacts belong in that worktree's `.scratches/` directory.

### Reset one development database

**Stop every instance using that profile.** Locate the application-support
root. On Linux it is normally
`~/.local/share/tech.gdario.activitymonitor/` (or
`$XDG_DATA_HOME/tech.gdario.activitymonitor/` when `XDG_DATA_HOME` is set).
Builds before this application ID used `com.example.app`; that folder is left in
place and is not read. The path provider may use a legacy executable-named
directory if it already exists. Other platforms use their own application
support directory accessible through the platform's app-container tools.

Open only `dev/` for unnamed development or `dev/worktrees/<name>/` for
a named run. Move `activity_monitor.db` and its existing `-wal`, `-shm` and
`-journal` companions together to a separate backup directory. Leave the
support root's files and all other profiles in place. Restart the same
development profile to create a fresh database.

## Indicators

**Indicators** shows panels of chosen numbers: completed tasks, completion rate,
tracked time, sessions, active days, progress fields such as pages read, and goals.
Start from a template or an empty panel, and use **Customize** to add, order, size
and remove indicators. Templates are grouped by direction, management, day to day
and subject. **Display** fills the window with one panel and keeps it up
to date. Values are calculated from recorded activity and are never stored.

## Task types, custom fields, and activity metrics

Choose a task type in the task editor to reveal its setup fields. Today’s
**Task types** action lets you create custom types and configure text, number,
date, checkbox, choice, duration, exercise-set, episode-list, and checklist fields.
Each field belongs to task setup or individual activity logs. Built-in types
cannot be edited, but can be hidden from the picker and restored.

Use **Task details** on a card to record sessions, inspect charts and summaries,
or correct logs. Progress logging and occurrence completion are independent. A
desired finish date suggests a pace for additive progress; **Finish task** stops
future occurrences while retaining history. Finished tasks remain accessible
from Today and can be reopened.

The baseline schema holds the catalog, tracking setup snapshots, and activity
logs. Field names, kinds, units, and values in historical logs remain readable
after type changes. Replacing a field’s kind or unit creates another identity
instead of converting historical values. Catalog additions in future migrations
use `installBuiltinTaskTypes` to preserve visibility and notice-dismissal
preferences. All tracking data stays local to this installation.
