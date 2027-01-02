# SECTION 2: PLAN

From the [approved spec](spec.md). Approved by the user on 2026-12-04 and
re-approved on 2026-12-04 after revision for the single timer, focus from any
task, and the totals row. Assumption answers are recorded in
[tasks.md](tasks.md).

## Required context

Before any change, read [Constitution](../../project/constitution.md). Before
structural or storage changes, read [Architecture](../../project/architecture.md)
and [ADR 0001](../../../adr/0001-use-sqlite.md). Before production code, read
[Conventions](../../project/conventions.md). Before UI, read the
[Design reference](../../project/design-reference.md). The spec is the source
of truth; change it first if behavior must differ.

## Architecture impact

Default flow View → ViewModel → Use Case → Repository → Service. No new
packages. Three changes to project structure:

1. **Migration convention exception.** Conventions §12.1 forbids renaming or
   reusing applied migrations. Decision G16 replaces migrations 0001–0009 with
   one baseline. §12.1 MUST be amended with a dated note: "On 2026-12 the
   pre-release migrations 0001–0009 were consolidated into
   `migration_0001_baseline`; from then on the rule applies unchanged."
2. **New destination** `AppDestination.progress` (`/progress`) and route.
3. **Cross-repository read** for goal progress is coordinated by a Use Case
   (`LoadGoalProgress`), because goals, logs, and occurrences belong to three
   repositories that MUST NOT depend on each other.

Use cases are needed for: focus-time recording (focus + tracking
repositories), goal progress (goal + tracking + task repositories), and task
contributions (same). Goal CRUD goes ViewModel → `GoalRepository` directly.
All calculations are pure domain functions, like `tracking_metrics.dart`.

## Data model changes

> Since 2027-01-01 (Task 39) one migration, `Migration0001InitialSchema`
> (`0001_initial_schema`), creates the whole schema. It replaces
> `Migration0001Baseline` and the four migrations that followed it, named below
> and in the plans of features 7 and 12. The only path from an earlier database
> is manual removal.

### Storage baseline (spec part A)

- Replace `migration_0001`–`migration_0009` with
  `migration_0001_baseline.dart` / `Migration0001Baseline`
  (`0001_baseline`). It creates the **final** shape of every table, index, and
  constraint that 0001 and 0003–0009 produced, with `ALTER TABLE` additions
  folded into `CREATE TABLE`, plus the segment table below, and with the
  `task_tracking_timer` and `focus_session` changes described below. It installs the
  built-in task-type catalog (`installBuiltinTaskTypes(initial: true)`). It
  seeds **no** calendar examples.
- Delete `Migration0002SeedCalendarExamples`, `CalendarSeeder`, the
  `calendarSeeder` parameter of `migrateDatabase`, and the
  `DatabaseMigration.seeder` hook.
- `migrateDatabase` keeps its history table and checks, except that the
  version-1 adoption branch is removed: any database with `user_version` above
  0 and no migration history fails. A database at `user_version` 9 (or any
  pre-baseline history) fails (`Unsupported database version` / history
  missing or mismatched) and surfaces as unavailable storage (REQ-GOL-003). No
  reset code.
- **Rollback:** none needed before release; the only path from a
  pre-baseline database is manual removal (G28).

Baseline additions for session time:

```sql
-- recorded_at keeps its column; it now means the session START instant.
CREATE TABLE task_activity_segments (
  log_id TEXT NOT NULL REFERENCES task_activity_logs(id) ON DELETE CASCADE,
  position INTEGER NOT NULL CHECK (position >= 0),
  started_at_utc TEXT NOT NULL,
  ended_at_utc TEXT NOT NULL CHECK (ended_at_utc > started_at_utc),
  PRIMARY KEY (log_id, position)
);
CREATE INDEX task_activity_segments_by_start ON task_activity_segments(started_at_utc);
CREATE INDEX task_activity_logs_by_start ON task_activity_logs(recorded_at, id);
```

Single timer (REQ-GOL-007): the baseline does **not** create
`task_tracking_timer`; the schema comparison of Task 1's fixture excludes that
table explicitly. `TrackingTimer`, its codec, `saveTimer`/`clearTimer`, the
timer worker operations, the timer controls in tracking views, and the
REQ-FOC-004 coexistence check are deleted.

`focus_session` in the baseline: `occurrence_id` becomes **nullable**
(REQ-GOL-049; `ON DELETE CASCADE` kept for linked sessions), plus
`log_id TEXT NOT NULL` (UUIDv7 assigned when the session is created; the log
itself is created lazily with that id) and `running_since_ms INTEGER` (start
of the currently running focus interval, `NULL` when paused or in a break).
A task-only session is removed when its task is finished (REQ-GOL-049).

### Goal storage (part of the baseline)

The goal tables below are created by `Migration0001Baseline`; there is no
second migration and the database version stays 1 (revised 2026-12-05).

```sql
CREATE TABLE goals (
  id TEXT PRIMARY KEY NOT NULL,
  title TEXT NOT NULL,            -- 1..200 after trim
  description TEXT,               -- ≤ 10,000
  measure TEXT NOT NULL CHECK (measure IN ('time','sessions','activeDays','occurrences','metric')),
  unit TEXT,                      -- non-null iff measure = 'metric'; may be ''; ≤ 32
  cadence TEXT NOT NULL CHECK (cadence IN ('week','month','quarter','year','fixed')),
  start_date TEXT NOT NULL,
  end_date TEXT,                  -- only for 'fixed'; > start_date
  state TEXT NOT NULL CHECK (state IN ('active','paused','archived')),
  archived_on TEXT,               -- local date; set when archived, cleared on restore
  revision INTEGER NOT NULL DEFAULT 0,
  created_at_utc TEXT NOT NULL
);
CREATE TABLE goal_tasks (
  goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
  task_id TEXT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  metric_id TEXT,                 -- required iff goal measure = 'metric'
  PRIMARY KEY (goal_id, task_id)
);
CREATE INDEX goal_tasks_by_task ON goal_tasks(task_id, goal_id);
CREATE TABLE goal_targets (
  goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
  effective_from TEXT NOT NULL,   -- start date of the period it applies from
  target REAL NOT NULL CHECK (target > 0),
  PRIMARY KEY (goal_id, effective_from)
);
CREATE TABLE goal_breaks (
  id TEXT PRIMARY KEY NOT NULL,
  goal_id TEXT NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
  kind TEXT NOT NULL CHECK (kind IN ('break','pause')),
  from_date TEXT NOT NULL,
  until_date TEXT,                -- inclusive; NULL only for an open pause
  CHECK (until_date IS NULL OR until_date >= from_date),
  CHECK (kind = 'pause' OR until_date IS NOT NULL)
);
```

Time targets are stored in seconds. A partial unique index allows at most one
open pause per goal. A development database created from the baseline before
the goal tables were added is removed manually.

### Domain (`lib/domain/`)

Value objects: `GoalId`, `GoalTitle`, `TimeSegment` (start < end, UTC),
`GoalPeriod` (`cadence`, `LocalDateRange`, `next/previous`, `containing(date)`,
Sunday-based weeks, calendar quarters).

Models:

- `SessionTime` — ordered, non-overlapping `List<TimeSegment>`; `span`,
  `shiftedBy(Duration)`; validation: no segment ends after `now`.
- `ActivityLog` gains `List<TimeSegment> segments` (empty for logs of types
  without Duration). `recordedAt` = session start = first segment start when
  present.
- `FocusSession` gains `logId` and `runningSince`; `pause`, `skip`,
  `complete`, `end` return the session plus the `TimeSegment` that just
  stopped (if focus was running).
- `Goal` — id, title, description, `GoalMeasure` (enum + optional unit),
  `GoalCadence`, start/end, state, revision, `List<GoalTaskLink>`,
  `List<GoalTarget>`, `List<GoalBreak>`. Validates REQ-GOL-016–025. The model
  accepts an empty link list (a stored goal that lost its tasks);
  `GoalRepository.saveGoal` rejects it with `tasks: required` (revised
  2026-12-05).
- `GoalPeriodResult` (period, target?, actual, remaining, percent?, result
  enum `inProgress|met|exceeded|notMet|onBreak`), `GoalProgress` (current
  result, history, consistency, expected?, variance?, pacePerDay?,
  pacePerWeek?, notices such as `taskNoLongerRecordsTime`).
- Goals over a type (REQ-GOL-055 to 058) need no storage change:
  `goalTaskIds` resolves their tasks from every task's setup, `GoalActivity`
  also carries the task types, and `GoalProgress` names the type, what is
  missing, and the tasks that contributed. The type field rules are shared
  with indicators.

- Limits (REQ-GOL-059 to 061) need no storage change: the measure's
  direction is already stored. `GoalPeriodResult` knows when its target is a
  limit, so it has no percentage, only how much of the limit was used.

Pure use-case functions (`lib/domain/use_cases/`):

- `allocate_log_time.dart` — `Map<LocalDate, double seconds>` for one log:
  each segment portion per local day, scaled by
  `durationValue / totalSegmentSeconds` (REQ-GOL-008: segments are never
  rewritten on correction; proportional scaling happens here). A log without
  segments contributes its whole duration to the local date of `recordedAt`.
- `measure_goal.dart` — per-period actual for each measure (REQ-GOL-028–033),
  reusing `trackingMetrics` per task for `metric` (page deltas, distinct
  units), then filtering points by period.
- `goal_progress.dart` — period results, target lookup by revision
  (REQ-GOL-023), break/pause eligibility (REQ-GOL-034), expected progress,
  pace, consistency, and `goalTotals(goals, inputs)` for the totals row
  (REQ-GOL-039): target = sum of current targets; actual measured over the
  union of the goals' linked tasks so each log, occurrence, or active day
  counts once; `overlaps` = any task linked to two of the goals. Reuses `suggestedDailyPace` logic (generalized to eligible
  days).

## Application contracts

### Repositories and services

- `TrackingRepository` / `TrackingDatabase`:
  - `saveLog` / `deleteLog` persist and remove segments in the same
    transaction; validation rejects overlapping segments, future ends, and a
    duration greater than the total segment span.
  - New `loadLogs(Set<String> taskIds, {LocalDateRange? range})` → logs with
    segments (range filter on session start or any segment overlapping).
  - New `appendFocusSegment({taskId, logId, TimeSegment segment, session?})`
    → upsert of log `logId` (creating it with the task's Duration field if
    absent) and the segment, adding its seconds to the Duration value, and
    saving the focus `session` in the same transaction. A segment starting
    where a stored one ends extends it; **idempotent** for a stored start and
    for the end part of a stored segment. Failures: `notFound`,
    `noDurationField`, `conflict`, `storageUnavailable`.
  - Removed: `saveTimer`, `clearTimer`, timer fields in `TrackingDetail`.
- `FocusRepository` / `FocusDatabase`: persist `logId`, `runningSince`, and an
  optional occurrence.
- `LocalTaskRepository`: new `loadCompletedOccurrences(Set<String> taskIds,
  LocalDateRange range)` → `(taskId, effectiveDate)` list.
- New `GoalRepository` / `GoalDatabase` (worker via `compute`, like
  `TrackingDatabase`): `loadGoals({includeArchived})`, `loadGoal(id)`,
  `loadGoalsForTask(taskId)`, `saveGoal(goal, {expected})` (goal, links,
  targets, breaks in one transaction), `setState(id, state, today, expected)`
  (pause creates an open pause; resume closes it at yesterday), `deleteGoal(id,
  expected)`, `link(goalId, taskId, metricId?)`, `unlink(goalId, taskId)`,
  `changes` stream. Failures: `validation(fields)`, `conflict`, `notFound`,
  `storageUnavailable`.

### Use cases

- `RecordFocusTime(focusRepository, trackingRepository, clock)` — called by
  `FocusViewModel` on pause, finish, skip, restart, phase change, end, leave,
  and the first load of a process, not on each app resume (`restart` and
  `select` also return the stopped segment). Takes the stopped segment from
  `FocusSession` and calls `appendFocusSegment` with the session, or only saves
  the session if there is no segment or no Duration field. A checkpoint on
  leave or first load keeps the session running and moves `runningSince`
  forward. A failed write stores neither the time nor the session.
- `LoadGoalProgress(goalRepository, trackingRepository, taskRepository,
  clock)` — `execute(goalId)` and `executeAll()` → `GoalProgress` values.
  Loads linked tasks' logs (full history for `metric` goals, because page
  deltas need earlier logs; goal span otherwise) and occurrences, then calls
  the pure functions.
- `LoadTaskContributions(...)` — goals linked to one task with that task's
  current-period contribution.

### ViewModels and views (`lib/ui/progress/`)

- `ProgressViewModel` — list grouped by cadence, totals row, archived toggle;
  reloads on `GoalRepository.changes`, `TrackingRepository.changes`, and
  `LocalTaskRepository.changes`.
- `GoalEditorViewModel` — draft goal, compatible-task picker with reasons
  (needs Duration; unit mismatch), target and break editing. The units of a
  numeric goal come from the tasks and from the task types that are not hidden.
- `GoalDetailViewModel` — one goal's progress, pause/resume/archive/delete.
- `WeekGoalsCardViewModel` — Today card summary.
- Views: `progress_view.dart`, `goal_editor_sheet.dart`,
  `goal_detail_view.dart`; widgets `goal_card.dart`, `goal_totals_row.dart`,
  `goal_history_list.dart`, `week_goals_card.dart`, `task_goals_section.dart`
  (embedded in `task_tracking_view.dart`). Strings in
  `progress_strings.dart` (en-US, pt-BR), following `TrackingStrings`.
- Log editor: start date/time plus optional finish; duration defaults to the
  span; error codes `finishBeforeStart`, `durationExceedsSpan`,
  `futureTime`.
- Focus view: advice banner for tasks without Duration (REQ-GOL-014); Record
  progress opens the log editor on the session's `logId` (creating it first
  if no focus time ran yet).
- `openFocus` accepts a task without an occurrence; task details offer Start
  focus for every unfinished task (REQ-GOL-049). `FocusViewModel` ends a
  linked session on occurrence completion/deletion only when an occurrence is
  linked, and ends a task-only session when the task is finished. Occurrence
  subtasks are shown only for linked sessions.

## Patterns to follow

Constructor injection; immutable models with validating constructors;
`ChangeNotifier` view models; Riverpod providers in `app/dependencies/`
(`goal_dependencies.dart`); `compute` workers per database service; revision
columns for conflicts; presentation-safe failure codes; UUIDv7 via the
injected generator; `MetricChart`-style `Semantics` text for bars.

## Testing strategy

Red-Green-Refactor for every item.

- **Domain (pure):** `GoalPeriod` boundaries (Sunday weeks, quarter edges,
  Feb 29 2028, DST weeks), `allocateLogTime` (23:50–00:40 → 10/40; two
  segments scaled 0.75; week boundary), `SessionTime` validation,
  `FocusSession` segment emission (1 h + pause + 1 h), `measure_goal` for all
  five measures, `goal_progress` (revision mid-period, lowered target keeps
  past not met, full/partial breaks, pause as break, zero/missing target,
  >100 %, expected linear over eligible days, pace rounding, per-week pace,
  consistency counts, totals counting shared logs once with the overlap
  flag; `FocusSession` without an occurrence).
- **Storage (real SQLite):** baseline on a fresh file creates every table,
  index, and constraint previously produced by 0001–0009 (compare against a
  checked-in schema listing taken from the current version-9 database before
  the squash, with only the documented differences: no `task_tracking_timer`,
  the new `focus_session` columns and nullable occurrence, the segment table,
  and the two new indexes); applying twice is a no-op; a version-9 file reports
  unsupported and is byte-identical afterwards; segments cascade with logs;
  `appendFocusSegment` idempotency; `focus_session` with a null occurrence;
  no `task_tracking_timer` table; goal table constraints; conflicts.
- **Existing tests:** migration-upgrade tests (`numbered_migrations_test`,
  `people_migration_test`, `profile_migration_test`, `task_migration_test`,
  `calendar_seeder_test`, seeded-example assertions elsewhere) are rewritten
  as fresh-baseline tests that keep their constraint and behavior assertions;
  upgrade-only assertions are deleted with a note in `tasks.md`. Other tests
  MUST keep passing without weakening.
- **Widgets:** goal list states and totals note, editor picker reasons, detail
  history and pace text, Today card visibility, task goals section, log
  editor finish/duration errors, no timer control anywhere, focus advice,
  Start focus from task details without an occurrence, Progress navigation;
  en-US and pt-BR; 320 px with doubled text.
- Timer tests (`tracking_view_model_test`, timer storage and REQ-FOC-004
  coexistence tests, AC-CFL-012/AC-FOC-005 coverage) are deleted with the
  feature and listed in `tasks.md`.
- Gates: `dart format .`, `flutter analyze`, `flutter test`; Android emulator
  check of Progress, goal detail, Today card, focus, and log editor.

## Documentation to synchronize

Conventions §12.1 note; Calendar, Tasks, People, Profile, Task custom fields
specs per the spec's amendment table; README if it lists migrations.

## Security and performance constraints

All data stays on the device; no network. Inputs are validated in domain
constructors and again by database constraints. No titles, notes, or values
in logs or error messages. Progress is computed on read in a worker isolate;
expected scale is thousands of logs. Range queries use the new
`recorded_at` and segment-start indexes. Goal progress is not cached; it is
recomputed on every load until measured slow.
