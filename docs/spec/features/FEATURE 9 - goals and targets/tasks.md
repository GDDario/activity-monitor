# SECTION 3: TASKS

From the [spec](spec.md) and [plan](plan.md), approved by the user on
2026-12-04 and re-approved on 2026-12-04 after the assumption review. Revised
on 2026-12-05 at the user's direction: one migration and one database version
(Tasks 3 and 17).

## Required context for every task

- Always read [Constitution](../../project/constitution.md).
- For storage, structure, or dependency changes, read
  [Architecture](../../project/architecture.md) and
  [ADR 0001](../../../adr/0001-use-sqlite.md).
- Before production code, read [Conventions](../../project/conventions.md).
- Before UI, read the [Design reference](../../project/design-reference.md).
- The spec is the source of truth. If behavior must differ, update the spec
  first and get it approved.
- Red-Green-Refactor in order: write the test, run it and confirm it fails for
  the expected reason, implement the minimum, confirm it passes, refactor.
- Check an item only after verifying it. Record blockers next to unchecked items.
- Run commands from `app/`. Flutter is at `/home/gddario/Flutter/bin/flutter`
  if `flutter` is not on `PATH`.

---

## Part A — Storage baseline

## Task 1: Capture the version-9 schema reference

**What to build:** A checked-in listing of every table, column, index, trigger, and constraint produced by migrations 0001–0009 on a fresh database (examples excluded), used to verify the baseline.
**Files likely affected:** `app/test/fixtures/schema_v9.sql` (create), `app/test/helpers/schema_listing.dart` (create)
**Acceptance criteria:** The fixture is generated from the current migrations before any are removed; a helper produces the same normalized listing for any database.
**Dependencies:** none

- [x] Write a test asserting the helper's normalized listing of a freshly migrated version-9 database equals `schema_v9.sql`; confirm it fails because the fixture does not exist.
- [x] Implement the helper (sorted `sqlite_master` SQL, normalized whitespace) and generate the fixture; verify the test passes.
- [x] Refactor; run `dart format .` and `flutter analyze`.

## Task 2: Remove the start/stop timer

**What to build:** Delete the start/stop duration timer (REQ-GOL-007): `TrackingTimer`, its codec, `TrackingRepository.saveTimer`/`clearTimer`, the timer worker operations, `TrackingDetail.timer`, timer prefill in the log editor, timer controls in tracking views and Today tools, timer strings, and the REQ-FOC-004 coexistence check in focus. The `task_tracking_timer` table stays until Task 3 removes it with the baseline.
**Files likely affected:** `app/lib/domain/models/task_tracking.dart`, `app/lib/data/services/tracking_codec.dart`, `app/lib/data/services/tracking_database.dart`, `app/lib/data/repositories/tracking_repository.dart`, `app/lib/ui/tracking/view_models/tracking_view_model.dart`, `app/lib/ui/tracking/view_models/log_editor_model.dart`, `app/lib/ui/tracking/views/task_tracking_view.dart`, `app/lib/ui/tracking/widgets/tracking_home_tools.dart`, `app/lib/ui/tracking/widgets/tracking_surface.dart`, `app/lib/ui/tracking/tracking_strings.dart`, `app/lib/ui/focus/view_models/focus_view_model.dart`, timer tests
**Acceptance criteria:** No timer control is rendered on task details, Today, or Calendar; starting focus is never refused because of a timer; `flutter test` passes with timer-only tests removed and listed below.
**Dependencies:** none

- [x] Write failing widget tests asserting no timer control on task details and Today; confirm they fail.
- [x] Write a failing focus view-model test asserting focus starts with no coexistence refusal; confirm it fails.
- [x] Remove the timer model, storage operations, view-model logic, controls, strings, and coexistence check; verify the new tests pass.
- [x] Delete timer-only tests (AC-CFL-012, AC-FOC-005 coverage) and record them here:
  - `app/test/focus/focus_storage_test.dart`: "a running duration timer refuses a running focus countdown"
  - `app/test/focus/focus_storage_test.dart`: "a running focus countdown refuses a duration timer"
  - `app/test/tracking/tracking_task_integration_test.dart`: "durable singleton timer restores elapsed time and detects stale updates"
  - `app/test/tracking/tracking_screens_test.dart`: "stopped timer becomes an editable log draft and is consumed on save"
- [x] Run `flutter test`; refactor; `dart format .`, `flutter analyze`.

## Task 3: Baseline migration replaces 0001–0009

**What to build:** `migration_0001_baseline.dart` (`Migration0001Baseline`, `0001_baseline`) creating the final schema without seeding examples, without `task_tracking_timer`, and with the new `focus_session` shape (nullable `occurrence_id`, `log_id`, `running_since_ms`) and session segment table and indexes; remove 0001–0009, `CalendarSeeder`, and the seeder hook.
**Files likely affected:** `app/lib/data/services/database/migrations.dart`, `app/lib/data/services/database/database_migration.dart`, `app/lib/data/services/database/migrations/*`, `app/lib/data/services/calendar_seeder.dart` (or its actual file), `app/lib/app/dependencies/*`
**Acceptance criteria:** A fresh database matches `schema_v9.sql` (Task 1) except for the plan's documented differences, with `migrations` holding one row `0001_baseline`; no calendar entries exist after startup (AC-GOL-001); a database at version 9, or a version-1 database without history, is reported unavailable and its bytes are unchanged (AC-GOL-002, REQ-GOL-003).
**Dependencies:** Tasks 1, 2

- [x] Write a test: fresh database after `migrateDatabase` matches the fixture and has one history row; confirm it fails.
- [x] Write a test: a fresh database has zero calendar entries; confirm it fails (examples are seeded today).
- [x] Write a test: a version-9 database file raises the unsupported/history error and is byte-identical afterwards; confirm it fails against the new expectations.
- [x] Implement the baseline with `ALTER TABLE` additions folded into `CREATE TABLE`, including `installBuiltinTaskTypes(initial: true)`; remove migrations 0001–0009, the seeder, and the hook; verify the three tests pass.
- [x] Write a test: a version-1 database without migration history is rejected and byte-identical afterwards; confirm it fails; remove the version-1 adoption branch; verify.
- [x] Express the documented differences (no `task_tracking_timer`, new `focus_session` shape, segment table, two indexes) explicitly in the comparison test; every other object must match exactly.
- [x] Refactor; run `dart format .`, `flutter analyze`.

## Task 4: Rewrite upgrade-dependent tests

**What to build:** Convert migration-upgrade tests to fresh-baseline tests that keep their constraint and behavior assertions.
**Files likely affected:** `app/test/numbered_migrations_test.dart`, `people_migration_test.dart`, `profile_migration_test.dart`, `task_migration_test.dart`, `calendar_seeder_test.dart`, `database_initialization_test.dart`, `database_startup_test.dart`, any test asserting seeded examples
**Acceptance criteria:** `flutter test` passes; every removed assertion is upgrade-only and is listed below with its file; no behavior assertion is weakened.
**Dependencies:** Task 3

- [x] Run `flutter test` and list every failure caused by Task 3.
- [x] For each failing test, keep constraint/behavior assertions against a fresh baseline database; delete only upgrade-path or example-seed assertions and record them here.
- [x] Verify `flutter test` passes.
- [x] Removed upgrade-only assertions:
  - `schema_listing_test.dart`: "a fresh version-9 database matches the checked-in schema" (superseded by `baseline_migration_test.dart`).
  - `calendar_seeder_test.dart` (file deleted): example seeding, version-1 upgrade, seeder rollback, no re-seeding after deletion, injected seeder hook. "Rejects inconsistent migration history" and run-once behavior moved to `database_initialization_test.dart`.
  - `task_migration_test.dart`: upgrades from versions 0–3 (4 tests); per-version failure stages (28 tests, replaced by 6 baseline stage tests with retry); legacy conversion checks for empty/NUL ids, dates `2026-02-30` and `0000-01-01`, preservation comparisons (3), and pre-existing foreign-key corruption.
  - Upgrade-only values (old versions, history rows, legacy table names, seeded rows) replaced by baseline values in `calendar_completion_test`, `calendar_database_test`, `calendar_repository_test`, `numbered_migrations_test`, `people_migration_test`, `people_repository_test`, `profile_migration_test`, `profile_repository_test`, `notification_database_test`, `tracking_storage_test`, `database_initialization_test`, `database_startup_test`; upgrade and rollback tests there became reopen and baseline-rollback tests.

## Task 5: Synchronize documentation for the baseline

**What to build:** Amend conventions §12.1 and the specs listed in the spec's amendment table for part A.
**Files likely affected:** `docs/spec/project/conventions.md`, `docs/spec/features/FEATURE 2 - calendar/spec.md`, `FEATURE 3 - tasks/spec.md`, `FEATURE 5 - people screen/spec.md`, `FEATURE 6 - profile screen/spec.md`, `FEATURE 8 - task custom fields/spec.md`, `README.md` (if it lists migrations)
**Acceptance criteria:** §12.1 carries the dated consolidation note; each superseded statement is marked as superseded by FEATURE 9 with a link; no other requirement text changes.
**Dependencies:** Task 3

- [x] Add the §12.1 note exactly as in the plan.
- [x] Mark REQ-CAL-008 (example sentence), REQ-CAL-010, REQ-CAL-011 (version-1 adoption), and upgrade ACs in Calendar.
- [x] Mark the Tasks migration appendix and upgrade ACs; People AC-PEO-015; Profile upgrade wording; AC-CFL-001.
- [x] Mark the navigation statements in FEATURE 1 (application foundation) superseded by REQ-GOL-040, per the spec's amendment table.
- [x] Review the diff to confirm only superseded statements changed.

---

## Part B — Session time

## Task 6: Time segments in the domain

**What to build:** `TimeSegment` value object and `SessionTime`; `ActivityLog.segments` with `recordedAt` = first segment start.
**Files likely affected:** `app/lib/domain/value_objects/time_segment.dart` (create), `app/lib/domain/models/session_time.dart` (create), `app/lib/domain/models/task_tracking.dart`, `app/test/tracking/session_time_test.dart` (create)
**Acceptance criteria:** Segments with end ≤ start, overlapping segments, unordered segments, or an end after `now` are rejected; a duration value above the total span is rejected; `shiftedBy` preserves gaps.
**Dependencies:** Task 3

- [x] Write failing tests for each rejection and for `shiftedBy`; confirm they fail.
- [x] Implement the value object and model; verify the tests pass.
- [x] Write a failing test that an `ActivityLog` with segments reports `recordedAt` as the first segment start; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 7: Day allocation of logged time

**What to build:** Pure `allocateLogTime(log)` returning seconds per local date, with proportional scaling by the Duration value.
**Files likely affected:** `app/lib/domain/use_cases/allocate_log_time.dart` (create), `app/test/tracking/allocate_log_time_test.dart` (create)
**Acceptance criteria:** 23:50–00:40 (50 min) → 600 s / 2,400 s (AC-GOL-003); two 60-min segments with Duration 90 min → 45/45 (AC-GOL-006); a log without segments puts its whole Duration on the local date of `recordedAt`.
**Dependencies:** Task 6

- [x] Write the three failing tests plus a DST-transition day test; confirm they fail.
- [x] Implement; verify all pass.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 8: Persist segments

**What to build:** Save, load, and delete segments with logs in `TrackingDatabase` transactions; validation codes for overlapping segments, future time, duration above span.
**Files likely affected:** `app/lib/data/services/tracking_database.dart`, `app/lib/data/services/tracking_codec.dart`, `app/lib/data/repositories/tracking_repository.dart`, `app/test/tracking/tracking_storage_test.dart`
**Acceptance criteria:** A log with two segments survives restart unchanged; deleting a log removes its segments; an invalid segment set stores nothing and returns field errors.
**Dependencies:** Tasks 3, 6

- [x] Write failing real-SQLite tests for round-trip, cascade, and rejection without partial writes; confirm they fail.
- [x] Implement; verify they pass along with existing tracking storage tests.
- [x] Write a failing test: with two session-level Duration fields, the first in type order is checked against the segment span and the other is unrestricted; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 9: Manual entry with start and optional finish

**What to build:** Log editor asks for start date/time and optional finish; duration defaults to the span; errors `finishBeforeStart`, `durationExceedsSpan`, `futureTime`, localized in en-US and pt-BR.
**Files likely affected:** `app/lib/ui/tracking/view_models/log_editor_model.dart`, `app/lib/ui/tracking/views/activity_log_view.dart` (or the log form view), `app/lib/ui/tracking/tracking_strings.dart`, `app/test/tracking/log_editor_test.dart`
**Acceptance criteria:** 14:00–15:00 saves at 45 min and rejects 70 min with nothing saved (AC-GOL-004); without a finish, start + duration form one segment; types without Duration show only the start.
**Dependencies:** Task 8

- [x] Write failing view-model tests for defaults, lowering, rejection, and no-finish segments; confirm they fail.
- [x] Implement the view model; verify.
- [x] Write failing widget tests for the fields and localized errors at 320 px with doubled text; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

---

## Part C — Focus time as progress

## Task 10: Focus session emits stopped segments

**What to build:** `FocusSession.logId` and `runningSince`; pause, finish, skip, and end return the focus segment that stopped (none for breaks); persistence of both fields.
**Files likely affected:** `app/lib/domain/models/focus_session.dart`, `app/lib/data/services/focus_database.dart`, `app/lib/data/repositories/focus_repository.dart`, `app/test/focus/focus_session_test.dart`, `app/test/focus/focus_storage_test.dart`
**Acceptance criteria:** Each uninterrupted focus run emits one segment; breaks emit none; a session reloaded after its interval elapsed while closed emits that interval's segment; `logId` is assigned once at creation.
**Dependencies:** Task 6

- [x] Write failing domain tests for each emission case; confirm they fail.
- [x] Implement; verify.
- [x] Write failing storage tests for `logId`/`runningSince` round-trip; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 11: Idempotent focus segment append

**What to build:** `TrackingRepository.appendFocusSegment({taskId, logId, segment})`: creates the log on first call using the task's Duration field, adds the segment and its seconds, ignores a repeated segment start; `noDurationField` failure for tasks without Duration.
**Files likely affected:** `app/lib/data/services/tracking_database.dart`, `app/lib/data/repositories/tracking_repository.dart`, `app/test/tracking/focus_append_test.dart` (create)
**Acceptance criteria:** Two appends of 60 min produce one log of 120 min with two segments (AC-GOL-007); repeating an append changes nothing; a General task returns `noDurationField` and stores nothing.
**Dependencies:** Tasks 8, 10

- [x] Write failing real-SQLite tests; confirm they fail.
- [x] Implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 12: Record focus time from the focus screen

**What to build:** `RecordFocusTime` use case called on pause, finish, skip, restart, phase change, end, leaving the screen, and app resume; Record progress edits the session's log; advice for tasks without Duration; deleting the focus log mid-session starts a new log for later focus time.
**Files likely affected:** `app/lib/domain/use_cases/record_focus_time.dart` (create), `app/lib/ui/focus/view_models/focus_view_model.dart`, `app/lib/ui/focus/views/focus_view.dart`, `app/lib/ui/focus/focus_strings.dart`, `app/lib/app/dependencies/focus_dependencies.dart`, `app/test/focus/*`
**Acceptance criteria:** AC-GOL-007, AC-GOL-008, AC-GOL-009, AC-GOL-010 pass; a session with no focus time leaves no log.
**Dependencies:** Task 11

- [x] Write failing use-case tests with fake repositories (including session save failure followed by retry without duplication); confirm they fail.
- [x] Implement the use case; verify.
- [x] Write failing view-model and widget tests for write points, Record progress on the same log, and the advice banner (en-US, pt-BR); implement; verify.
- [x] Write failing domain and view-model tests: restarting or changing phase during a running focus interval records the time already focused; implement; verify.
- [x] Write a failing storage test: `appendFocusSegment` on a Book task (required Current page) creates the focus log with empty required fields; a later user save of that log requires them; metric measurement ignores the missing value; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 13: Focus from any task

**What to build:** Focus without an occurrence (REQ-GOL-049): `FocusSession.occurrenceId` optional; `openFocus` accepts a task without an occurrence; task details offer Start focus for every unfinished task; a linked session ends on occurrence completion/deletion, a task-only session ends when the task is finished; occurrence subtasks shown only for linked sessions.
**Files likely affected:** `app/lib/domain/models/focus_session.dart`, `app/lib/data/services/focus_database.dart`, `app/lib/data/repositories/focus_repository.dart`, `app/lib/ui/focus/views/open_focus.dart`, `app/lib/ui/focus/view_models/focus_view_model.dart`, `app/lib/ui/focus/views/focus_view.dart`, `app/lib/ui/tracking/views/open_tracking.dart`, `app/lib/ui/tracking/views/task_tracking_view.dart`, `app/test/focus/*`
**Acceptance criteria:** AC-GOL-005 passes; a task-only session survives completing an occurrence of the same task; finishing the task ends it; storage round-trips a null occurrence.
**Dependencies:** Tasks 3, 12

- [x] Write failing domain and storage tests for a session without an occurrence; confirm they fail.
- [x] Implement; verify.
- [x] Write failing view-model and widget tests for Start focus from task details without an occurrence and the lifecycle rules; implement; verify.
- [x] Write a failing test that skipping a break starts the next focus interval (REQ-GOL-049); implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 14: Synchronize documentation for session and focus time

**What to build:** Mark as superseded by FEATURE 9: REQ-CFL-013 (session instant), REQ-CFL-022 and AC-CFL-012 (start/stop timer removed), timer state in REQ-CFL-025, and in Tasks REQ-FOC-001 (entry points), the REQ-FOC-004 duration-timer sentence and AC-FOC-005, REQ-FOC-008 (lifecycle), and the focus "out of scope" line.
**Files likely affected:** `docs/spec/features/FEATURE 3 - tasks/spec.md`, `docs/spec/features/FEATURE 8 - task custom fields/spec.md`
**Acceptance criteria:** Each statement links to the replacing REQ-GOL items; nothing else changes.
**Dependencies:** Tasks 2, 12, 13

- [x] Edit both specs.
- [x] Review the diff.

---

## Part D — Goals

## Task 15: Calendar periods

**What to build:** `GoalPeriod` with Sunday–Saturday weeks, calendar months, quarters, years; `containing(date)`, `next`, `previous`, day count.
**Files likely affected:** `app/lib/domain/value_objects/goal_period.dart` (create), `app/test/goals/goal_period_test.dart` (create)
**Acceptance criteria:** Week containing Sunday 2027-01-03 starts that day; Q1 2028 includes Feb 29; a DST week has 7 days.
**Dependencies:** none

- [x] Write failing tests including year-boundary weeks and leap years; confirm they fail.
- [x] Implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 16: Goal model and validation

**What to build:** `GoalId`, `GoalTitle`, `Goal`, `GoalMeasure`, `GoalCadence`, `GoalTaskLink`, `GoalTarget`, `GoalBreak`, states; validation of REQ-GOL-016–025 (titles, positive finite targets, fixed end after start, unit required for metric goals, at least one target, at most one open pause).
**Files likely affected:** `app/lib/domain/models/goal.dart` (create), `app/lib/domain/value_objects/goal_id.dart`, `goal_title.dart` (create), `app/test/goals/goal_test.dart` (create)
**Acceptance criteria:** Each invalid case is rejected with a field code; valid goals are immutable; target revision effective dates snap to the start of their period.
**Dependencies:** Task 15

- [x] Write failing tests per rule; confirm they fail.
- [x] Implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 17: Goal storage and repository

**What to build:** Goal tables added to `Migration0001Baseline` (no second migration; version stays 1), `GoalDatabase` worker, `GoalRepository` with load, save, state change, delete, link, unlink, `changes`, and conflict detection.
**Files likely affected:** `app/lib/data/services/database/migrations/migration_0001_baseline.dart`, `app/test/baseline_migration_test.dart`, `app/lib/data/services/goal_database.dart` (create), `app/lib/data/repositories/goal_repository.dart` (create), `app/lib/app/dependencies/goal_dependencies.dart` (create), `app/test/goals/goal_storage_test.dart` (create)
**Acceptance criteria:** Goals with links, targets, and breaks survive restart; a stale revision returns `conflict` and stores nothing (AC-GOL-025); pause creates an open pause and resume closes it; deleting a task removes its links; database constraints reject invalid rows.
**Dependencies:** Tasks 3, 16

- [x] Write failing real-SQLite tests; confirm they fail.
- [x] Write failing tests: the model loads a goal with no links, `saveGoal` rejects an empty link list with `tasks: required`, and deleting a task or unlinking leaves the goal loadable; implement; verify.
- [x] Add the goal tables to the baseline, express them as documented differences in the baseline schema test, and implement service, repository, and provider; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 18: Measuring goals

**What to build:** Pure `measureGoal` for tracked time (via `allocateLogTime`), sessions, active days, completed occurrences, and metric totals (via `trackingMetrics`), limited to the goal span and linked tasks.
**Files likely affected:** `app/lib/domain/use_cases/measure_goal.dart` (create), `app/test/goals/measure_goal_test.dart` (create)
**Acceptance criteria:** A cross-midnight session counts once as a session in its start period and on two active days; a postponed occurrence counts on its effective date (AC-GOL-019); April–July logs with a June–July goal count only from June (AC-GOL-020); one log feeds three goals once each (AC-GOL-014); overlapping logs of two tasks both count.
**Dependencies:** Tasks 7, 15, 16

- [x] Write failing tests for each measure and the criteria above; confirm they fail.
- [x] Implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 19: Goal progress calculations

**What to build:** Pure `goalProgress`: period results, revision lookup, breaks and pause eligibility, percentage, expected progress, variance, pace per day/week, consistency, `goalTotals` (union of linked tasks so shared logs count once, plus an overlap flag), notices for tasks that no longer record the measure.
**Files likely affected:** `app/lib/domain/use_cases/goal_progress.dart` (create), `app/test/goals/goal_progress_test.dart` (create)
**Acceptance criteria:** AC-GOL-011, 012, 013, 015, 016, 017, 022 hold at the domain level; no percentage for zero/missing target; no pace after met, after end, or without end date.
**Dependencies:** Task 18

- [x] Write failing tests for each criterion and rule; confirm they fail.
- [x] Implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 20: Loading progress across repositories

**What to build:** `TrackingRepository.loadLogs`, `LocalTaskRepository.loadCompletedOccurrences`, and use cases `LoadGoalProgress` and `LoadTaskContributions`.
**Files likely affected:** `app/lib/data/services/tracking_database.dart`, `app/lib/data/repositories/tracking_repository.dart`, `app/lib/data/services/database/task_database_operations.dart`, `app/lib/data/repositories/local_task_repository.dart`, `app/lib/domain/use_cases/load_goal_progress.dart`, `load_task_contributions.dart` (create), tests
**Acceptance criteria:** Range queries return exactly the logs and occurrences in range for the given tasks (real SQLite); editing or deleting a log changes the next `LoadGoalProgress` result (AC-GOL-021); metric goals load each task's full history.
**Dependencies:** Tasks 8, 17, 19

- [x] Write failing repository tests; implement; verify.
- [x] Write failing use-case tests with fakes; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 21: Progress destination

**What to build:** `AppDestination.progress` (`/progress`), route, compact bar Today · Calendar · Progress, drawer and rail entries, localized labels.
**Files likely affected:** `app/lib/ui/core/widgets/application_shell.dart`, `app/lib/app/dependencies/app_dependencies.dart`, `app/test/application_navigation_test.dart`
**Acceptance criteria:** The compact bar shows exactly Today, Calendar, Progress; drawer and wide rail list all destinations; navigation works in en-US and pt-BR.
**Dependencies:** none

- [x] Write failing navigation tests; confirm they fail.
- [x] Implement with a placeholder Progress view; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 22: Goals list

**What to build:** `ProgressViewModel` and `ProgressView`: goals grouped by cadence with result, actual vs. target, bar with text equivalent, totals row per cadence and measure (target = sum of targets, actual counting each log, occurrence, or active day once) with an overlap note when goals share a task, archived section, empty state, loading and unavailable states.
**Files likely affected:** `app/lib/ui/progress/view_models/progress_view_model.dart`, `views/progress_view.dart`, `widgets/goal_card.dart`, `widgets/goal_totals_row.dart`, `progress_strings.dart` (create), tests
**Acceptance criteria:** AC-GOL-015 at UI level; calm wording only; reloads after goal, log, or occurrence changes.
**Dependencies:** Tasks 20, 21

- [x] Write failing view-model tests with fakes; implement; verify.
- [x] Write failing widget tests (states, totals, note, en-US/pt-BR, 320 px doubled text, dark theme); implement; verify.
- [x] Write a failing widget test: a goal without linked tasks says so; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 23: Goal editor

**What to build:** `GoalEditorViewModel` and sheet: title, description, measure, unit, cadence, dates, target (hours/minutes for time), compatible-task picker with reasons, target revisions, breaks.
**Files likely affected:** `app/lib/ui/progress/view_models/goal_editor_view_model.dart`, `views/goal_editor_sheet.dart`, tests
**Acceptance criteria:** AC-GOL-018; validation errors keep the draft; saving creates or updates the goal; a stale save shows reload guidance.
**Dependencies:** Task 22

- [x] Write failing view-model tests; implement; verify.
- [x] Write failing widget tests for picker reasons and errors (both languages, enlarged text); implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 24: Goal details

**What to build:** `GoalDetailViewModel` and view: current period, pace, expected progress, history with breaks, consistency, revisions, linked tasks opening task details, pause/resume/archive/restore/delete.
**Files likely affected:** `app/lib/ui/progress/view_models/goal_detail_view_model.dart`, `views/goal_detail_view.dart`, `widgets/goal_history_list.dart`, tests
**Acceptance criteria:** AC-GOL-011, 012, 016, 017, 022 visible with textual equivalents; actions update state and history.
**Dependencies:** Task 23

- [x] Write failing view-model tests; implement; verify.
- [x] Write failing widget tests; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.
  - Note: the Red run was not observed for the view-model and widget tests (written after the implementation; first runs exposed real defects that were fixed). Rendered screenshots and the design-reference comparison are deferred to Task 27.

## Task 25: Task goals section

**What to build:** "Contributes to" section in task details listing linked goals with this period's contribution, plus link/unlink.
**Files likely affected:** `app/lib/ui/progress/widgets/task_goals_section.dart`, `app/lib/ui/tracking/views/task_tracking_view.dart`, view model, tests
**Acceptance criteria:** AC-GOL-024.
**Dependencies:** Tasks 20, 23

- [x] Write failing tests; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 26: Today "This week" card

**What to build:** `WeekGoalsCardViewModel` and card on Today summarizing active weekly goals, opening Progress; hidden without weekly goals.
**Files likely affected:** `app/lib/ui/progress/widgets/week_goals_card.dart`, `app/lib/ui/dashboard/views/dashboard_view.dart`, tests
**Acceptance criteria:** AC-GOL-023; neutral presentation of goals behind.
**Dependencies:** Task 22

- [x] Write failing tests; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 28: Follow-ups from approved decisions

**What to build:** Changes to finished tasks required by the 2026-12-05 decisions: (a) a new log entry's start defaults to now minus the entered duration until the user picks one (REQ-GOL-006); (b) goals store `archived_on` in the baseline, archive history ends on that date, and restoring adds a break covering the archived days (REQ-GOL-025); (c) expected progress also for yearly goals (REQ-GOL-036); (d) goal progress calculations run in a worker isolate (plan, performance constraints).
**Files likely affected:** `app/lib/ui/tracking/view_models/log_editor_model.dart`, `app/lib/data/services/database/migrations/migration_0001_baseline.dart`, `app/lib/data/services/goal_database.dart`, `app/lib/data/repositories/goal_repository.dart`, `app/lib/domain/models/goal.dart`, `app/lib/domain/use_cases/goal_progress.dart`, `load_goal_progress.dart`, matching tests, `app/test/baseline_migration_test.dart`
**Acceptance criteria:** Each item has a failing-then-passing test; existing tests keep passing; a development database from before the change is removed manually.
**Dependencies:** Tasks 9, 17, 19, 20

- [x] (a) Write a failing view-model test: with only a duration entered, save succeeds and the segment ends at about now; a picked start is respected; implement; verify.
- [x] (b) Write failing storage and progress tests: archiving stores the date, history stops there, restoring creates a break for the archived days; update the baseline schema test; implement; verify.
- [x] (c) Write a failing test: a yearly goal shows expected progress and variance; implement; verify.
- [x] (d) Write a failing test or measurement showing progress calculation runs off the calling isolate; implement; verify.
- [x] Refactor; `dart format .`, `flutter analyze`.

## Task 29: Units before any task exists

**What to build:** The editor of a new numeric goal offers the units of the task types as well as those of existing tasks, and names the types that record the chosen unit while no task can provide it (issue #76).
**Files likely affected:** `app/lib/domain/use_cases/goal_task_compatibility.dart`, `app/lib/ui/progress/view_models/goal_editor_view_model.dart`, `app/lib/ui/progress/views/goal_editor_sheet.dart`, `app/lib/ui/progress/progress_strings.dart`, matching tests
**Acceptance criteria:** REQ-GOL-019 as revised on 2026-12-27; AC-GOL-027.
**Dependencies:** Task 21

- [x] Write failing view-model tests: units without tasks, custom types, hidden types, and the types that record the chosen unit; implement; verify.
- [x] Write a failing widget test for choosing a unit and reading the guidance without tasks (both languages, enlarged text at 320 px); implement; verify.
- [x] `dart format .`, `flutter analyze`, `flutter test` pass.
- [x] Check the editor in the Linux application without tasks.
  - 2026-12-27: debug build with an empty database, at 1280×800 and 400×850, in English and the dark theme. Not run on Android.

Added after Task 27, which does not cover it.

## Task 30: Goal units in the application's language

**What to build:** Units supplied by the built-in task types are translated wherever a goal shows its unit; stored units are unchanged (issue #78).
**Files likely affected:** `app/lib/domain/use_cases/goal_task_compatibility.dart`, `app/lib/ui/progress/progress_strings.dart`, `app/lib/ui/progress/views/goal_editor_sheet.dart`, `app/lib/ui/progress/widgets/task_goals_section.dart`, matching tests
**Acceptance criteria:** REQ-GOL-048 as revised on 2026-12-27; AC-GOL-028.
**Dependencies:** Task 29

- [x] Write failing tests for unit names, amounts, totals, and mismatch messages in both languages, a user's own unit, and units that read the same; implement; verify.
- [x] Write failing widget tests for the unit list and the target suffix in Portuguese; implement; verify.
- [x] Write tests for the unit of a goal shown by an indicator and by the goals of a task; verify that they fail without the translation.
- [x] Write failing tests for two totals of one cadence whose units read the same, and for a user's unit named like the blank one; implement; verify.
- [x] `dart format .`, `flutter analyze`, `flutter test` pass.
- [x] Check the editor in the Linux application in Portuguese.
  - 2026-12-27: debug build with an empty database, at 1280×800 and 400×850, dark theme: the unit list and the chosen unit. Not run on Android.

Added after Task 27, which does not cover it.

## Task 27: Final validation

**What to build:** Full verification against the spec.
**Files likely affected:** `docs/spec/features/FEATURE 9 - goals and targets/tasks.md`
**Acceptance criteria:** All AC-GOL criteria verified; gates pass; documentation synchronized.
**Dependencies:** Tasks 1–26 and 28

- [x] `dart format .`, `flutter analyze`, `flutter test` pass.
- [x] Walk AC-GOL-001 to AC-GOL-026 and note the test covering each.
- [x] Android emulator check: Progress, goal editor, goal details, Today card, focus with advice, focus started from a goal's task (no occurrence), no timer controls, log editor (default and enlarged text, both languages, dark theme). Save screenshots in `.scratches/`.
  - Screenshots in `.scratches/task27/`. Not verified on the device: light theme at 2x, yearly/fixed goals, pause/break/archive/restore, goal deletion, stale-edit conflict, a real 25-minute focus run, wide layouts, TalkBack, keyboard, AC-GOL-002 (covered by tests only).
- [x] Confirm Tasks 5 and 14 documentation edits are complete.

## Task 31: Additive goal metrics (#90)

**What to build:** Offer additive metrics for new links while retaining saved
links to readings, their calculation, and a notice in details and the editor.
**Files likely affected:** Goal compatibility, progress, editor and task goals,
localized strings, and matching tests.
**Acceptance criteria:** REQ-GOL-017–019 and AC-GOL-029.
**Dependencies:** Tasks 18, 23, 24, 25

- [x] Update the requirements and acceptance criteria.
- [x] Test choices, refusal reasons, built-in metrics, and the 80/79 history.
- [x] Test saved goal editing, task linking, and notices in both languages.
- [x] Restrict new links and units; retain existing links and calculations.
- [x] Add localized notices and refusal guidance.
- [x] Verify tests, formatting, analysis, and acceptance criteria.

---

## Task 32: Goal kinds and sources

**What to build:** Define and store new measures, directions, readings, and
type sources, preserving existing goals through a transactional migration.
New measures and type sources return no reading until their
calculation is implemented in subsequent work.
**Acceptance criteria:** REQ-GOL-017, 018, 022, 034–039 and REQ-IND-007.
**Dependencies:** Tasks 17–19

- [x] Test domain validation and copying for every measure and source.
- [x] Test upgrade, rollback, row order, indexes and cascading on real SQLite.
- [x] Test storage round trips and rejection of links to type sources.
- [x] Test null readings, limits, totals and Goals reached.
- [x] Implement domain, migration, storage and calculation rules.
- [x] Preserve new fields when editing and localize measure names.
- [x] Run formatting, analysis and tests; verify acceptance criteria.

## Task 33: Completion rate goals

**What to build:** Measure and present completion rate goals using the same
occurrence counting as indicators.
**Acceptance criteria:** REQ-GOL-050 and AC-GOL-034–037.
**Dependencies:** Task 32

- [x] Verify that goal and indicator counts agree for completed, postponed,
  deleted, and unopened occurrences, and that 3 of 5 yields 60%.
- [x] Verify start, today, closed, past, archive, and break boundaries.
- [x] Verify the 80% and 79% outcomes, missing readings, consistency, totals,
  and open-period status.
- [x] Verify editor target validation, decimal entry, the percent suffix, and
  the translated cards, rows, history, details, task contributions, week card,
  and One goal indicator.
- [x] Share occurrence counting and load rate activity once for all goals.
- [x] Present counts and target across goal views and indicators.
- [x] Run formatting and static analysis.
- [x] Run tests and verify fit and acceptance criteria.

## Task 34: Start a goal from its tasks

**What to build:** Task-first goal creation with compatible suggestions,
measure explanations, a summary and options disclosed on request.
**Acceptance criteria:** REQ-GOL-051–054 and AC-GOL-038–042.
**Dependencies:** Tasks 23, 31 and 33

- [x] Update the requirements and acceptance criteria.
- [x] Test shared measures, units and suggestions for built-in and custom tasks,
  including that no pair of tasks gets a refused suggestion.
- [x] Test that chosen tasks and measures are kept, cleared and restored, and
  that shared and missing measures are explained.
- [x] Test summaries, suggested and typed titles, form order and More options.
- [x] Test nested creation, drafts, failures, errors, keyboard, semantics and fit
  in both languages and themes.
- [x] Implement compatible suggestions and task-first editing.
- [x] Localize explanations and summaries and call goal breaks "Folgas".
- [x] Run formatting, analysis and tests; verify acceptance criteria.

## Task 35: Goals over every task of a type

**Acceptance criteria:** REQ-GOL-055–058 and AC-GOL-043–048.
**Dependencies:** Tasks 31, 32 and 34

- [x] Update the requirements and acceptance criteria.
- [x] Test which tasks a type goal counts, later ones included, and its missing
  type and field.
- [x] Test that a goal and an indicator of the same type, measure and week are
  equal for every measure.
- [x] Test totals, overlap, loading, task contributions and refreshing.
- [x] Resolve a goal's tasks in one place and share the field rules with
  indicators.
- [x] Test and implement choosing the source, its type and field, and keeping
  each choice while switching.
- [x] Test and show the source on cards, details and task details, without
  unlinking.
- [x] Add both languages and fit the new states.
- [x] Run formatting, analysis and tests; verify acceptance criteria.

## Task 36: Goals that stay within a limit

**Acceptance criteria:** REQ-GOL-059–061 and AC-GOL-049–053.
**Dependencies:** Tasks 31, 32, 34 and 35

- [x] Update the requirements and acceptance criteria.
- [x] Test limit results open and closed, on a break, and in consistency.
- [x] Test and implement choosing the direction in the editor, its reset for
  other measures, and keeping it when editing.
- [x] Test and implement the limit wording in the summary, title, cards, rows,
  details, histories, task details and indicators, without percentage.
- [x] Add both languages and fit the new states.
- [x] Run formatting, analysis and tests; verify acceptance criteria.

## Task 37: Goals that reach a level

**Acceptance criteria:** REQ-GOL-062–065 and AC-GOL-054–059.
**Dependencies:** Tasks 31, 32, 34 and 36

- [x] Update the requirements and acceptance criteria.
- [x] Test and implement latest and best readings of recorded values, including
  exercise weights and a book's current page, within the span and breaks.
- [x] Test and implement level results, open and closed, on a break, without a
  reading, and in consistency and Goals reached.
- [x] Test and implement creating a level in the editor: one task only, the
  number, latest or best, direction, and a decimal target; editing keeps them.
- [x] Test and implement the level wording in the summary, title, cards, rows,
  details, histories, task details and One goal, without percentage or bar.
- [x] Add both languages and fit the new states.
- [x] Run formatting, analysis and tests; verify acceptance criteria.

## Task 38: Goals that count finished tasks

**Acceptance criteria:** REQ-GOL-066–068 and AC-GOL-060–065.
**Dependencies:** Tasks 31, 32 and 35

- [x] Update the requirements and acceptance criteria.
- [x] Test and implement the day a task was finished, and counting finished
  tasks, chosen or by type, within the span and breaks, once in totals.
- [x] Test and implement results, consistency, and pace and expected progress
  in whole tasks.
- [x] Test and implement offering the measure in the editor, its explanation,
  summary and suggested title.
- [x] Test and implement the finished tasks in goal details, and updating goals,
  task details and One goal after finishing and reopening.
- [x] Add both languages and fit the new states.
- [x] Run formatting, analysis and tests; verify acceptance criteria.

## Task 39: One migration again

**What to build:** Replace migrations 0001–0005 with one,
`Migration0001InitialSchema`, at version 1, decided by the user on 2027-01-01.
Databases from before it are not upgraded.
**Acceptance criteria:** REQ-GOL-001–003, AC-GOL-001 and AC-GOL-002.
**Dependencies:** Task 32

- [x] Record the schema the five migrations build in `app/test/fixtures/schema_v5.sql`.
- [x] Test that one migration builds that schema, with one history row; confirm it fails.
- [x] Test that version-1, 2 and 5 databases with the earlier history are rejected
      and byte-identical afterwards; confirm it fails.
- [x] Write the migration, remove the five, and verify.
- [x] Remove upgrade tests: `goal_kinds_migration_test.dart`, the focus revision
      upgrade, and the indicator upgrades. Their constraint checks now run on a new
      database, and the rollback check uses an injected second migration.
- [x] Update the conventions, architecture and the specifications of features 7, 9
      and 12.
- [x] Run formatting, analysis and the full test suite.

**Review checkpoint:** Before handing these tasks to an agent, confirm the
assumptions below and check that Task 1's schema fixture will be generated
before Task 3 removes the old migrations.

## Assumptions to review

1. Assumption: The Goals list totals goals of the same cadence and measure (and unit) with no linked task in common; when goals share a task, the total is hidden with a note (REQ-GOL-039). — Impact: HIGH
   Assumption answer: Revised (2026-12-04): always show the total; total target sums the goals' current targets; total actual counts each log, occurrence, or active day once; a note appears when goals share a task (REQ-GOL-039).

2. Assumption: Logs from different tasks that overlap in time both count fully (REQ-GOL-033). — Impact: HIGH
   Assumption answer: Accepted.

3. Assumption: The first period of a recurring goal is the one containing its start date and keeps its full target (REQ-GOL-021). — Impact: MEDIUM
   Assumption answer: Accepted (2026-12-04): the first period requires the full target even when the goal starts mid-period (REQ-GOL-021).

4. Assumption: A goal may be deleted with confirmation, because it owns no recorded activity (REQ-GOL-016). — Impact: MEDIUM
   Assumption answer: Accepted: only when the user explicitly asks to delete it, with confirmation.

5. Assumption: The single-timer rule (REQ-FOC-004) is unchanged; the focus log is distinct from the start/stop timer (REQ-GOL-015). — Impact: MEDIUM
   Assumption answer: Superseded (2026-12-04): the focus session is the only timer; the start/stop duration timer is removed (REQ-GOL-007). Focus can start from any unfinished task, with or without an occurrence; intervals stay 25/5/15 (REQ-GOL-049).

6. Assumption: Editing the start of a multi-segment log shifts all segments by the same amount, preserving gaps (REQ-GOL-010). — Impact: LOW
   Assumption answer: Accepted.

7. Assumption: Required pace is also shown per week for yearly goals and fixed goals longer than eight weeks (REQ-GOL-037). — Impact: LOW
   Assumption answer: Accepted.

8. Assumption: Goal titles are trimmed, nonblank, at most 200 characters; descriptions at most 10,000 (REQ-GOL-016). — Impact: LOW
   Assumption answer: Accepted.

9. Assumption: No composite or overall "life score" is shown anywhere (REQ-GOL-045). — Impact: LOW
   Assumption answer: Accepted.

10. Assumption: The migration seeder hook is removed entirely, as nothing else uses it (plan). — Impact: LOW
    Assumption answer: Accepted.

11. Assumption: Goal progress is recomputed on every load, without caching, until measured slow (plan). — Impact: LOW
    Assumption answer: Accepted.

12. Assumption: Hidden task types add no units to a new numeric goal, because no new task can have them (REQ-GOL-019, Task 29). — Impact: LOW
    Assumption answer: Pending.

13. Assumption: Units that only exist once logged, such as `kg` of exercise sets, are not offered before a log has them, because a new task could not be linked in them yet (REQ-GOL-019, Task 29). — Impact: MEDIUM
    Assumption answer: Pending.

14. Assumption: In goals, a unit the user wrote with the same text as a built-in one (`pages`, `seconds`) is also translated, because a goal stores only the text (REQ-GOL-048, Task 30). — Impact: LOW
    Assumption answer: Pending.

## Goal creation with new tasks (#28)

- [x] Cover nested creation, selection, cancellation and storage rollback.
- [x] Reuse task preparation and storage in a single transaction with goal links.
- [x] Keep selected drafts through validation and retry. Publish changes after commit.
- [x] Verify the nested editor and existing goal tests.

## Goal loading presentation

- [x] Test delayed goal placeholders.
- [x] Add a dedicated test that goal content remains visible during refresh.
- [x] Apply shared loading regions to goal list, details and task goal section; verify existing progress displays.

## Open issue gaps (#28, #33)

- [x] Test and keep the goal end date's clear action on the same row.
- [x] Test that cancelling either form leaves no goal or task behind.
