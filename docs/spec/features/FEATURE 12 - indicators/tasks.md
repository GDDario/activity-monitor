# SECTION 3: TASKS

From the [spec](spec.md) and the [plan](plan.md). On 2026-12-26 the user asked for
the documents, the design and the implementation without stops, and delegated the
decisions. The assumptions below are decisions of the implementing agent and are
still open; nobody has approved them.

## Required context

Read [Constitution](../../project/constitution.md) always,
[Conventions](../../project/conventions.md) before production code,
[Architecture](../../project/architecture.md) and
[ADR 0001](../../../adr/0001-use-sqlite.md) for structure and storage, and
[Design reference](../../project/design-reference.md) for UI. The canvas is exported
to `.scratches/indicators-design/`. Follow Red, Green, Refactor. Check an item only
after verifying it.

## Task 1: Panels, periods and templates

**What to build:** The domain types of the plan: `IndicatorPanel`, `Indicator`, its
enums and source, `viewsFor`, `IndicatorSpan` and the five `PanelTemplate`s. No
storage, calculation or UI.
**Files likely affected:** `app/lib/domain/models/indicator.dart`,
`app/lib/domain/models/panel_template.dart`,
`app/lib/domain/value_objects/indicator_span.dart` (create),
`app/test/indicators/` (create)
**Acceptance criteria:** Invalid combinations of REQ-IND-008, 009, 013 and 015 cannot
be built and name the invalid field; spans match REQ-IND-006 and 010, including both
month edge cases; every template of REQ-IND-004 is valid.
**Dependencies:** none

- [x] Write failing tests for limits, names and each invalid combination; then
      implement the models.
- [x] Write failing tests for the range, elapsed part, previous part and parts of
      each period, at month ends, year ends and leap years; then implement
      `IndicatorSpan`.
- [x] Write failing tests for the contents and validity of the templates; then
      implement them.
- [x] Refactor and pass the quality gates.

## Task 2: Storage

**What to build:** Migration 0002, `IndicatorDatabase`, `IndicatorRepository` and its
provider, as in the plan.
**Files likely affected:**
`app/lib/data/services/database/migrations/migration_0002_indicator_panels.dart`,
`app/lib/data/services/indicator_database.dart`,
`app/lib/data/repositories/indicator_repository.dart`,
`app/lib/app/dependencies/indicator_dependencies.dart` (create),
`app/lib/data/services/database/migrations.dart`, tests that state the latest version
**Acceptance criteria:** AC-IND-017; the storage half of AC-IND-002 and 014.
**Dependencies:** Task 1

- [x] Write failing tests for a fresh database, an upgrade from version 1 with data
      in every table, a failed upgrade, and each constraint; then implement the
      migration.
- [x] Write failing tests for saving, reopening, replacing, moving and deleting
      panels, and for conflict, not found and unavailable; then implement the service
      and the repository.
- [x] Refactor and pass the quality gates.

## Task 3: Values

**What to build:** `TaskRepository.loadOccurrenceSlots`, the pure calculation and
`LoadIndicators`, as in the plan.
**Files likely affected:** `app/lib/domain/use_cases/measure_indicators.dart`,
`app/lib/domain/use_cases/load_indicators.dart` (create),
`app/lib/data/repositories/task_repository.dart`, `local_task_repository.dart`,
`app/lib/data/services/task_database.dart`, `app/test/helpers/`, `app/test/indicators/`
**Acceptance criteria:** AC-IND-003 to 010 and 020, without UI; the performance bound
of the plan.
**Dependencies:** Tasks 1 and 2

- [x] Write failing storage tests for slots: postponed, deleted, outside the range;
      then implement the read.
- [x] Write failing tests for each measure, source, comparison, part and ranking, and
      for the spec's edge cases; then implement the calculation.
- [x] Write failing tests for planned days never opened and for finished tasks; then
      implement them without writing to storage.
- [x] Write failing tests for missing sources, goals and failures; then implement
      `LoadIndicators`.
- [x] Verify equality with a goal over the same logs, and the performance bound.
- [x] Refactor and pass the quality gates.

## Task 4: Panel screen

**What to build:** The destination, `IndicatorsViewModel`, panel switcher and menu,
period control, grid, every tile, templates on the first visit, and all states.
Creating and customizing beyond using a template, duplicating, moving and deleting
belongs to Task 5.
**Files likely affected:** `app/lib/ui/indicators/` (create),
`app/lib/ui/core/widgets/application_shell.dart`,
`app/lib/app/dependencies/app_dependencies.dart`, `app/lib/app/profile_route_policy.dart`,
`app/test/indicators/`, `app/test/application_navigation_test.dart`
**Acceptance criteria:** AC-IND-001, 002, 009, 010, 011, 015 and 018. Other screens
change only by the new navigation entry.
**Dependencies:** Task 3

- [x] Write failing ViewModel tests for loading, selecting, the viewed period,
      reloading, late results, a new day and failures; then implement it.
- [x] Write failing widget tests for navigation, first visit, switching, the panel
      menu and deleting; then implement them.
- [x] Write failing widget tests for the grid, each tile, its semantics and each
      state; then implement them against the canvas.
- [x] Refactor and pass the quality gates.

## Task 5: Creating and customizing

**What to build:** New panel, Customize panel and Add or Edit indicator, with
`PanelEditorViewModel` and `IndicatorEditorViewModel`.
**Files likely affected:** `app/lib/ui/indicators/`, `app/test/indicators/`
**Acceptance criteria:** AC-IND-012, 013 and 014.
**Dependencies:** Task 4

- [x] Write failing ViewModel tests for drafts, valid choices, order, limits, saving,
      conflict, failure and reload; then implement both.
- [x] Write failing widget tests for the three dialogs, keyboard order, preview and
      the discard question; then implement them against the canvas.
- [x] Refactor and pass the quality gates.

## Task 6: Display mode

**What to build:** Display mode, as in the plan.
**Files likely affected:** `app/lib/ui/indicators/`, `app/test/indicators/`
**Acceptance criteria:** AC-IND-016.
**Dependencies:** Task 4

- [x] Write failing tests for opening, content, absent controls, updates, a new day,
      Escape, the close button and scrolling; then implement it against the canvas.
- [x] Refactor and pass the quality gates.

## Task 7: Fit, access and documentation

**What to build:** The checks across every screen, and synchronized documents.
**Files likely affected:** `app/test/indicators/`, `app/lib/ui/indicators/`,
`docs/spec/project/architecture.md`, `docs/spec/project/design-reference.md`, the
Feature 9 and Feature 11 specs
**Acceptance criteria:** AC-IND-019; Definition of Done.
**Dependencies:** Tasks 5 and 6

- [x] Write the fit matrix for every screen and dialog, see what fails, and fix it.
- [x] Verify keyboard order, focus and announcements.
- [x] Run the Linux application with recorded data and compare it with the canvas.
- [x] Review the whole change independently and resolve the findings.
- [x] Update the architecture, the design reference and the superseded statements.
- [x] Pass the quality gates.

## Task 8: A goal as a number

**What to build:** One goal also offers Number, which shows the amount reached
instead of the percentage. Progress stays the first choice.
**Files likely affected:** `app/lib/domain/models/indicator.dart`,
`app/lib/ui/indicators/`, `app/test/indicators/`
**Acceptance criteria:** AC-IND-021. No migration: the stored presentations already
include Number.
**Dependencies:** Tasks 4 and 5

- [x] Write failing tests for the offered presentations, the editor, saving and the
      tile, for counts and time; then implement them.
- [x] Add the tile to the fit matrix.
- [x] Pass the quality gates.

## Task 9: Customize on the panel grid

**What to build:** A full-window editor using the saved panel grid, live draft
values and accessible tile controls. New panels retain their dialog.
**Files likely affected:** `app/lib/ui/indicators/`, `app/test/indicators/`,
localizations and the design reference.
**Acceptance criteria:** AC-IND-012, 013, 014, 019, 022, 023, 024 and 025.
**Dependencies:** Tasks 4 and 5

- [x] Test matching rows at 840, 1280 and 1920 pixels with mixed tile sizes.
- [x] Test move-to-first and size action counts, focus, announcements and names.
- [x] Test new and edited readings, activity updates and stale result rejection.
- [x] Test the 24-indicator limit, save, discard, conflict and system Back.
- [x] Test the fit matrix in both languages and themes, including 320 pixels with
      doubled text, and preserve the existing editor and keyboard coverage.
- [x] Calculate draft readings from the shared use case when the panel refreshes;
      keep prior readings on failure and avoid recalculation for order and size.
- [x] Open existing panels on a full-window route with pinned actions, notices,
      matching grid width and a separate add row; retain the New panel dialog.
- [x] Provide accessible movement, size, edit and removal controls with focus
      restoration and position announcements.
- [x] Run the quality gates and check the implementation against the specification.

## Task 10: Drag tiles on the panel grid

**What to build:** Pointer-specific handles, insertion feedback, edge scrolling and
cancellation, retaining keyboard controls and draft-only changes.
**Acceptance criteria:** AC-IND-019 and 026 to 028.
**Dependencies:** Task 9

- [x] Test insertion positions, gaps, wide rows and moves in both directions.
- [x] Test mouse and touch dragging, edge scrolling, saving and matching rows.
- [x] Test cancellation, unchanged drops, touch scrolling and draft persistence.
- [x] Add pointer-specific handles, feedback, insertion mark and edge scrolling.
- [x] Cancel safely on navigation, pointer loss and draft changes; announce drops.
- [x] Check fit in both languages and themes and run the quality gates.

## Task 11: View past periods

**What to build:** Navigate and calculate past periods, with accessible controls,
localized wording, display mode and current previews.
**Acceptance criteria:** AC-IND-029 to 034.
**Dependencies:** Tasks 3 to 10

- [x] Test previous spans, calendar boundaries and whole-period comparisons.
- [x] Test historical activity, planned occurrences and goal targets and states.
- [x] Test navigation, refreshes, stale results and current editor readings.
- [x] Test controls, focus, announcements, display mode and localized wording.
- [x] Test the fit matrix in both languages and themes.
- [x] Implement calculations, navigation and presentation.
- [x] Update the plan, architecture and design reference.
- [x] Run format, analysis and the test suite; verify the acceptance criteria.

## Task 12: Undo indicator removal

**What to build:** Restore a removed saved indicator with revision protection and
accessible feedback, including across panel switches.
**Acceptance criteria:** AC-IND-035 to 037.
**Dependencies:** Tasks 2 and 4

- [x] Test durable restoration of order and settings with SQLite.
- [x] Test conflicts, deleted panels, panel switches and replacement of the offer.
- [x] Test feedback, keyboard access, focus and announcements in both languages.
- [x] Add the feedback state to the fit matrix in both languages and themes.
- [x] Implement revision-checked restoration and accessible localized feedback.
- [x] Run formatting, analysis and tests; validate the acceptance criteria.

## Task 13: Open and overdue tasks

**What to build:** Current open and overdue indicators, persistence, editor and
localized tiles.
**Acceptance criteria:** AC-IND-038 to 044 and AC-IND-019.
**Dependencies:** Tasks 3 to 12

- [x] Test source and presentation validation for both measures.
- [x] Test old one-time occurrences, daily and weekly recurrence, replaced rules,
      postponement, deletion, completion and finished tasks.
- [x] Test never-opened schedules, current values in past panels and refreshes.
- [x] Test lists, rankings, empty states, editor previews and both languages.
- [x] Test upgrade, rollback, retry, storage and the refusal of tag sources.
- [x] Implement the current calculations without expanding past schedules.
- [x] Implement the migration, the editor and accessible tiles.
- [x] Add all states to the fit matrix and update architecture and design.
- [x] Run format, analysis and the test suite; verify the acceptance criteria.

## Task 14: Completion rate over the period

**What to build:** Show the completion rate as one bar per part of the period.
**Acceptance criteria:** AC-IND-045 to 047.
**Dependencies:** Tasks 3 to 5, 11 and 13

- [x] Test that Over the period is offered for a completion rate, not for a day,
      and that it is saved and reopened without a migration.
- [x] Test the rate and counts of each part for a week, a quarter and a year, with
      nothing planned, 0%, the current day, later days and a past period.
- [x] Test the fixed scale, missing bars, the zero mark, and each part's text in
      both languages.
- [x] Add the chart to the fit matrix in both languages and themes.
- [x] Count the occurrences once by day and show the parts in the chart.
- [x] Update the plan and design reference.
- [x] Run formatting, analysis and tests; validate the acceptance criteria.

## Task 15: Open what is behind a number

**What to build:** Details of a tile's number: the rows of the calculation, in a
full screen or a dialog, leading to task and goal details.
**Files likely affected:** `app/lib/domain/use_cases/measure_indicators.dart`,
`load_indicators.dart`, `count_occurrences.dart`,
`app/lib/domain/models/indicator_row.dart`, `app/lib/ui/indicators/`,
`app/test/indicators/`
**Acceptance criteria:** AC-IND-048 to 054 and AC-IND-019.
**Dependencies:** Tasks 3 to 14

- [x] Test that the rows of every measure and source add up to the number, now and
      in past periods, and that active days count a shared day once.
- [x] Test the state and order of occurrence rows, never-opened days included.
- [x] Give the calculation its rows, and load what they need.
- [x] Test opening with the pointer, keyboard and screen reader, the menu, the
      focus after closing, and the tiles that open nothing.
- [x] Test the full screen and the dialog, task, goal and ranking entries, and
      completing a task from the details with the scroll position kept.
- [x] Make the tiles buttons and add the details in both languages.
- [x] Add the details to the fit matrix in both languages and themes.
- [x] Update the plan, architecture and design reference.
- [x] Run formatting, analysis and tests; validate the acceptance criteria.

## Task 16: One goal over time, against its targets

**What to build:** Over the period of a recurring goal, one bar per period with
its target, and the expected progress on Number and Progress.
**Files likely affected:** `app/lib/domain/models/indicator.dart`,
`app/lib/domain/use_cases/measure_indicators.dart`, `app/lib/ui/indicators/`,
`app/test/indicators/`
**Acceptance criteria:** AC-IND-055 to 059 and AC-IND-019.
**Dependencies:** Tasks 3 to 15

- [x] Test that Over the period is offered only for a recurring goal, falls back
      to Progress for a fixed one, and is saved without a migration.
- [x] Test the last 12 periods, a younger goal, past panels, a panel by day and a
      saved Over the period of a fixed goal.
- [x] Test each period's target, breaks, missing readings, zero, the current
      period, the common scale, limits, rates and levels, and their text in both
      languages.
- [x] Test the expected sentence on Number and Progress and its absence.
- [x] Add the chart to the fit matrix in both languages and themes.
- [x] Give the reading its periods and draw them in the chart that exists.
- [x] Update the plan and design reference.
- [x] Run formatting, analysis and tests; validate the acceptance criteria.

## Task 17: Templates for direction, management and day to day

**What to build:** Group the templates by the question they answer, add Strategy
and Weekly review, and change Operations.
**Acceptance criteria:** AC-IND-060 to 064.
**Dependencies:** Tasks 13 and 14

- [x] Test the groups, order, periods and indicators of every template.
- [x] Test the headings, their semantics and contents on the first visit and in
      New panel, in both languages.
- [x] Test that using each new or changed template saves its panel.
- [x] Test that a stored panel of the previous Operations is unchanged.
- [x] Add the group to the templates and change their contents.
- [x] Add the shared group headings, names and purposes in both languages.
- [x] Add a panel of each new or changed template to the fit matrix.
- [x] Update the plan, architecture, design reference and README.
- [x] Run format, analysis and the test suite; verify the acceptance criteria.

## Task 18: Filter by tag

**What to build:** A tag as the source of an indicator.
**Files likely affected:** `app/lib/domain/models/`,
`app/lib/domain/use_cases/measure_indicators.dart`, `load_indicators.dart`,
`app/lib/data/`, `app/lib/ui/indicators/`, `app/test/indicators/`
**Acceptance criteria:** AC-IND-070 to 075 and AC-IND-019.
**Dependencies:** Tasks 3 to 15

- [x] Test which measures and presentations accept a tag, and that it is saved
      and reopened without a migration.
- [x] Test that the tasks are read with their current tags, against the database,
      with a renamed, an unused and a deleted tag.
- [x] Test every measure over a tag, now and in a past period, with a task with
      two tags, and a ranking by task.
- [x] Accept the source, load the tags with the tasks and count by them.
- [x] Test the editor's group, names, sentence and automatic title in both
      languages, and that a change of tags updates an open panel.
- [x] Test the missing message, the details and a ranking entry.
- [x] Offer the tags in the editor and name them in both languages.
- [x] Add the editor and tiles with tags to the fit matrix.
- [x] Update the plan, architecture and design reference.
- [x] Run formatting, analysis and tests; validate the acceptance criteria.

## Review checkpoint

Before relying on the numbers, use the Overview panel for a few days beside Progress
and the Calendar, and check that the completion rate and the comparison mean what you
expect.

## Assumptions to review

The application works with what each assumption says. The options are what can be
chosen instead.

1. Assumption: I06. Indicators have no target of their own; targets belong to goals,
   which cannot express a rate such as "completion above 80%" — Impact: HIGH
   Options: an optional target on an indicator, without history; or completion rate as
   a goal measure (suggested, it keeps one kind of target).
   Assumption answer: Pending
2. Assumption: I05. Planned occurrences go through today, today included, and include
   days never opened, so the rate starts low each morning — Impact: HIGH
   Options: count today only when its tasks are completed; or leave daily habits out or
   show them separately. Suggested: keep.
   Assumption answer: Pending
3. Assumption: I04. Comparison uses the same point of the previous period, in neutral
   words — Impact: MEDIUM
   Options: the whole previous period; or the same point with an arrow and the
   difference in percent. Suggested: keep.
   Assumption answer: Pending
4. Assumption: I03. The seven templates and their contents (REQ-IND-004) — Impact: MEDIUM
   Options: change some; or add others, such as Exercise. Suggested: use them for a
   week first.
   Assumption answer: Pending
5. Assumption: I07. Display mode fills the window with one panel — Impact: MEDIUM
   Options: alternate between chosen panels (suggested next); or real full screen, which
   needs a new dependency.
   Assumption answer: Pending
6. Assumption: I01. The compact bottom bar does not change — Impact: MEDIUM
   Options: add Indicators to it. Suggested: keep.
   Assumption answer: Pending
7. Assumption: I02. No panel is created by itself — Impact: LOW
   Options: create Overview automatically. Suggested: keep.
   Assumption answer: Pending
8. Assumption: P01. Values are recalculated on every change, without a cache — Impact: LOW
   Assumption answer: Pending

The user delegated these decisions on 2026-12-26, so the pending HIGH-impact ones do
not stop the implementation.

## Possible next indicators

Left out because each needs a rule from the user:

- daily streaks;
- a filter by companion;
- values per person, which needs logs to say who did the work;
- sharing or exporting a panel.
