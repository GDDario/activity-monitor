# SECTION 2: PLAN

From the [spec](spec.md). Required reading for implementers:
[constitution](../../project/constitution.md),
[conventions](../../project/conventions.md),
[architecture](../../project/architecture.md),
[ADR 0001](../../../adr/0001-use-sqlite.md) and
[design reference](../../project/design-reference.md). The canvas "Activity Monitor
indicators" is exported to `.scratches/indicators-design/`.

## Architecture impact

No architectural changes and no new dependencies. The flow is View → ViewModel →
Use Case → Repository → Service. New code lives in `domain/`, `data/` and
`ui/indicators/`. Calculation is one use case over the existing repositories; the
new repository only owns panel definitions.

## Data model changes

### Migration 0002

> Since 2027-01-01 these tables, in their final shape, are part of the single
> migration `0001_initial_schema` (FEATURE 9, Task 39). This section and migration
> `0005_open_overdue` below describe how they were first added.

`migration_0002_indicator_panels.dart`, class `Migration0002IndicatorPanels`,
registered after the baseline. It only creates tables, so existing data is
untouched. The migrations of one start run in one transaction, so a failure leaves
version 1 as it was. Tests that expect version 1 as the latest move to 2.

An application from before this feature refuses a version 2 database, as the
existing version check does. To go back, restore a copy, or drop both tables and
their `migrations` row and set `user_version` to 1; only panels are lost.

| Table | Columns |
| --- | --- |
| `indicator_panels` | `id` TEXT PK; `name` TEXT, the baseline's bounded text, 60; `period` in day, week, month, quarter, year; `position` INTEGER ≥ 0; `revision` INTEGER ≥ 0; `created_at_utc` TEXT |
| `indicators` | `id` TEXT PK; `panel_id` → `indicator_panels` ON DELETE CASCADE; `position` INTEGER ≥ 0; `measure`; `source_kind` in everything, type, task, goal; `source_id` TEXT NULL; `field_type_id`, `field_id` TEXT NULL; `view`; `period` NULL or as above; `wide` 0 or 1; `name` NULL or bounded text, 60; UNIQUE (`panel_id`, `position`) |

Checks: `source_id` is null exactly for everything; both field columns are set
exactly for measure `field`; source goal exactly for measure `goal`. Sources have
**no foreign key**: a deleted source must leave a visible indicator (REQ-IND-019).

### Domain

| Type | Content |
| --- | --- |
| `IndicatorPanel` | id, name, period, indicators, revision; validates REQ-IND-015 |
| `Indicator` | id, measure, source, field, view, own period, wide, custom name; validates the combinations of REQ-IND-008, 009 and 013 and reports a code per field, as `Goal` does |
| `IndicatorMeasure` | completedTasks, completionRate, trackedTime, sessions, activeDays, field, goalsReached, goal |
| `IndicatorView` | number, overTime, ranking, progress, list; `viewsFor(measure, source)` is the only place with the table of REQ-IND-009 |
| `IndicatorPeriod` | day, week, month, quarter, year |
| `IndicatorSpan` | From a period and calculation date: `range`, `elapsed`, `previous` and `parts`. A closed past period compares with the whole previous period; otherwise comparison uses the same number of elapsed days, capped at the previous period, or the whole previous day. Built on `GoalPeriod`. Week parts of a quarter are Sunday to Saturday, cut at the quarter's ends |
| `PanelTemplate` | key, group and the indicators of REQ-IND-004; names come from the UI's strings when a panel is created |

New identifiers are UUID v7 from the injected generator.

## Application contracts

| Contract | Input → output | Failures |
| --- | --- | --- |
| `IndicatorRepository.loadPanels()` | → panels by position | `storageUnavailable` |
| `savePanel(panel, {expected})` | creates at the end when `expected` is null, else replaces that revision with all its indicators, in one transaction | `validation`, `conflict`, `notFound`, `storageUnavailable` |
| `movePanel(id, offset, expected)`, `deletePanel(id, expected)` | positions stay consecutive | same |
| `IndicatorRepository.changes` | stream of changed panel ids | |
| `TaskRepository.loadOccurrenceSlots(range)` | every occurrence scheduled or effective in the range: task, scheduled and effective dates, completed, deleted | existing `TaskResult` failures |
| `LoadIndicators.execute(indicators, viewed, {asOf})` | → one `IndicatorReading` per indicator, in order, and the instant of calculation | `IndicatorFailure('storageUnavailable')` |

`IndicatorDatabase` follows `GoalDatabase`: a `compute` worker, foreign keys on, the
same lock wait, and only result codes in failures.

`IndicatorReading` holds the span used, `value`, `previous`, `whole` (what a rate or
goals reached is out of), `parts` with `partWholes`, `entries` (ranking or goals),
`unit`, `wholeNumber`, and a status: `ready`, `nothingPlanned`, `noGoals`, `sourceMissing`.
Values are numbers; formatting belongs to the UI's strings.

### Calculation

`LoadIndicators` reads once for all indicators and calculates in a worker isolate
through an injected calculator, as `LoadGoalProgress` does. It reads only what the
measures need, over the union of their current and previous spans:

- **Tasks and types:** `TrackingRepository.loadTasks()` and `loadTypes()`.
- **Time, sessions, active days:** `loadLogs(all tasks, range)`, then
  `allocateLogTime`, `localDateOf` and `elapsedByDate`, the functions goals use.
- **Progress field:** the full history of the tasks that have, or had, that type;
  `trackingMetrics(setup, logs of that type)`, whose points are then filtered by
  date. Only additive metrics are offered. The session duration is not offered as a
  field, because Tracked time covers it.
- **Completed tasks:** slots, by effective date.
- **Planned:** slots not deleted whose effective date is elapsed, plus the
  occurrences `expandTaskOccurrences` gives for `loadScheduleSnapshot(range)`
  without the slots that exist. Nothing is written. Over the period counts the
  elapsed part once by day and adds the days of each part; a part without plans,
  including one after the calculation date, has no rate.
- **Goals:** `LoadGoalProgress.executeAll(includeArchived: true)`, only when a goal
  measure is present, and `execute(id)` for an archived goal that is shown. Past
  calculations pass the as-of date and indicate that its day has ended, so the
  goal rules determine closed results and pace.

Ranking groups by current type for everything, else by task; five entries, then the
sum of the rest; ties by name.

Open and overdue values use the current day even when a past period is selected.
A one-time occurrence is overdue however old it is, so all stored slots are read.
Past schedules are not expanded: only the last occurrence of a task that came due
can be waiting. It is the latest in schedule order among the stored slots due by
today (deleted and completed ones included) and the last day without a slot,
found by walking each rule back from today to that slot. Open values expand the
schedules from today to the end of the period only. Schedules are one-time, daily
or weekly, so the walk is short.

Migration `0005_open_overdue` rebuilds `indicators` to allow the two measures and
the source kind `tag`.

## Tag sources

- `IndicatorSource.tag(id)` keeps `tags.id`, which a rename does not change, so
  no migration is needed.
- `TrackingRepository.loadTaggedTasks()` gives the tasks with every tag by name
  and the tags of each task, read in one transaction. `LoadIndicators` asks for
  it only when an indicator has a tag; other readers of tasks do not carry tags.
- `indicatorIncludesTask` selects by those current tags. A tag without a row is
  a missing source; one on no task selects nothing. A ranking is by task.
- The editor offers the tags on some task, and the chosen one, last among the
  sources under a heading, each named as a tag.
- Saving a task reports a task change, which already reloads an open panel.

## Presentation

- **Route:** `/indicators`, also in `ProfileRoutePolicy`. `AppDestination.indicators`
  follows Progress in the sidebar and in the compact list, not in the bottom bar.
- **`IndicatorsViewModel`** (kept for the application's life): panels, selected
  panel, viewed period, readings, last update, unavailable. It reloads as
  `ProgressViewModel` does: changes of panels, goals, tracking and tasks, a new day,
  and resuming. Late results of a replaced selection are ignored.
  Changes that arrive together cause one reload.
  The selected panel's optional as-of date navigates closed past periods and is
  cleared on panel or period changes. Draft values are loaded for now.
- **`PanelEditorViewModel`:** the draft of a panel, adding, replacing, moving and
  removing indicators, dirty state, save, conflict, reload and draft readings.
  Customize refreshes those readings when the panel's calculation changes or
  becomes unavailable, including activity changes, a new day and resuming.
  **`IndicatorEditorViewModel`:** the draft of one indicator, valid choices only,
  and its preview through `LoadIndicators`. Changing the measure keeps every other
  choice that is still valid.
- **Grid:** tiles fill rows in order. The number of columns is what fits at 220 px
  per tile times the text scale, between 1 and 4 (on compact windows 150 px, at most
  2). Small is one column and wide two. Tiles of a row have one height, and an
  incomplete row grows to the full width, so there are no holes.
- **Tiles:** as the canvas. Every bar is `palette.primaryContainer` (dark:
  `primary`) on `surfaceStrong`; one series, so no legend. Bars name the largest and
  the current part; each part has a tooltip. A tile narrower than 240 px shows
  Progress as a bar instead of a ring. Charts are one semantic image with every
  value in its label.
- **Remove and undo:** Removing a saved tile retains its indicator, position,
  panel definition and the revision after removal. Undo saves that definition
  only at that revision, including after switching panels. The shared task undo
  banner offers the action for five seconds, pauses while focused or accessible
  navigation is enabled, and reports a conflict or missing panel without writing.
  A newer removal replaces the offer; the restored tile menu receives focus when
  its panel is visible.
- **Editors:** New panel and indicator editors use the existing dialog frame.
  Customizing an existing panel uses a full-window route with the same grid and
  calculated readings as the saved panel. Tile controls change the draft order and
  size, and the add tile follows the grid on its own row. A handle supports mouse
  dragging and touch or stylus long presses. The view calculates an insertion from
  the pointer and tile rectangles, shows a mark without rearranging the draft, and
  scrolls near the viewport edges until the drag ends or is canceled.
- **Display mode:** a full-window route above the shell, larger text scale, own
  Escape shortcut and close button, fed by the same `IndicatorsViewModel`.
- **Strings:** `ui/indicators/indicator_strings.dart`, following `ProgressStrings`.

`[ASSUMPTION P01: panels are calculated on every change instead of cached. Goals
already do this; a cache can be added if a large history proves slow.]`

### One goal over time

The reading carries the last 12 periods of `GoalProgress` (history and current),
so nothing is calculated again and no migration is needed. The source alone does
not know the cadence: `viewsFor` allows `overTime` for every goal, the editor
offers it for recurring ones, and the reading shows Progress for a fixed one.
`IndicatorChart` draws both the parts of a period and the periods of a goal.

## Details behind a number

- A calculation asked as `detailed` also gives the rows of each reading
  (`domain/models/indicator_row.dart`), from the values that make the number.
  `LoadIndicators` then reads, for a completion rate, the slots and schedules
  through the current day, which the overdue state needs.
- `IndicatorDetailViewModel` loads one indicator that way, with the panel's
  period and as-of date, each time `IndicatorsViewModel` has new readings. A
  ranking entry by type is the same indicator narrowed to that type.
- Only the panel screen gives tiles an action. A task row looks up the occurrence
  of its day with the same use case as Today, which stores a day never opened,
  and opens the task details with it.

## Patterns to follow

`GoalDatabase`, `GoalRepository`, `LoadGoalProgress`, `ProgressViewModel`,
`GoalEditorViewModel` and `goal_editor_sheet.dart`, and their tests and fakes in
`app/test/goals/` and `app/test/helpers/fake_goal_sources.dart`. Extract instead of
copying when the same rule is needed twice.

## Testing strategy

Red, Green, Refactor. Periods, validation, templates and calculation are plain unit
tests with a fixed clock and an explicit start of day. Storage and the slot read use
real SQLite. ViewModels use fakes.
Widget tests cover behavior, semantics and the fit matrix of AC-IND-019 with the
helpers in `app/test/desktop/`. AC-IND-020 compares a goal and an indicator over the
same logs. Gates: `dart format .`, `flutter analyze`, `flutter test`. The Linux
application is then run and compared with the canvas.

## Security and performance

- Panel names are untrusted text: bounded, passed as parameters and never logged.
- Failures carry codes only, as in goals.
- Reads and calculation stay off the interface's isolate. A yearly panel over 200
  tasks and 10,000 logs MUST calculate in under one second in the calculator's test
  environment.
