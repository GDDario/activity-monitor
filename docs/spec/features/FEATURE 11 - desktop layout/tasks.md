# SECTION 3: TASKS

From the [spec](spec.md) and the [plan](plan.md). On 2026-12-26 the user asked for
all three documents and the implementation without approval stops, and for questions
at the end. The assumptions below are therefore still open.

## Required context

Read [Constitution](../../project/constitution.md) always,
[Conventions](../../project/conventions.md) before production code,
[Architecture](../../project/architecture.md) for structure and
[Design reference](../../project/design-reference.md) for UI. Follow Red, Green,
Refactor. Check an item only after verifying it.

## Task 1: Wide frame

**What to build:** Layout rules, sidebar, header, primary action with Ctrl+N, split
view, and the focus card in the sidebar.
**Files likely affected:** `app/lib/ui/core/layout/window_layout.dart` (create),
`app/lib/ui/core/widgets/` (shell, sidebar, header, split view),
`app/lib/ui/focus/widgets/`, every view that uses `ApplicationShell`,
`app/test/application_navigation_test.dart`, `app/test/desktop/` (create)
**Acceptance criteria:** AC-DSK-001 to 005; compact tests pass unmodified.
**Dependencies:** none

- [x] Write failing tests for the wide sidebar, header, absence of phone controls,
      active destination, shortcut and focus card.
- [x] Implement the wide frame and give each destination its title and action.
- [x] Write failing tests for `SplitView` with and without room and with doubled
      text, then implement it.
- [x] Replace wide rail and drawer tests with the new behavior; keep compact ones.
- [x] Refactor and pass the quality gates.

## Task 2: Mark, plant and first run

**What to build:** The two animated drawings and the wide first-run screen.
**Files likely affected:** `app/lib/ui/core/widgets/living_mark.dart` (create),
`app/lib/ui/profile/widgets/welcome_plant.dart` (create),
`app/lib/ui/profile/views/profile_view.dart`, `app/test/desktop/`
**Acceptance criteria:** AC-DSK-021 and 022.
**Dependencies:** Task 1

- [x] Write failing unit tests for both poses: movement, rests, two plant movements,
      continuity where they meet.
- [x] Write failing widget tests for no frames at rest or with reduced motion, and
      for clean disposal.
- [x] Implement both and use the mark in the sidebar.
- [x] Write a failing test for the wide setup screen, then implement it.
- [x] Refactor and pass the quality gates.

## Task 3: Today

**What to build:** Summary, filters, quick add, agenda rows, task pane and Undo bar.
**Files likely affected:** `app/lib/ui/dashboard/`,
`app/lib/ui/tasks/widgets/`, `app/lib/domain/use_cases/`,
`app/lib/app/dependencies/task_dependencies.dart`, `app/test/`
**Acceptance criteria:** AC-DSK-006 to 011 and 020.
**Dependencies:** Task 1

- [x] Write failing tests for quick add: saved, blank, failed; then implement it.
- [x] Write failing tests for selection and its fallback; then implement it.
- [x] Write failing widget tests for rows, pane, subtasks, actions and Undo; then
      implement them.
- [x] Refactor and pass the quality gates.

## Task 4: Calendar

**What to build:** Header controls, cells with titles, and the selected-day pane.
**Files likely affected:** `app/lib/ui/calendar/views/`, `app/test/calendar_*`
**Acceptance criteria:** AC-DSK-003, 006, 007 and 012.
**Dependencies:** Task 3

- [x] Write failing tests for header controls, titles, remaining count, markers and
      the narrow fallback; then implement them.
- [x] Write failing tests for the day pane and its completion and opening; then
      implement it.
- [x] Refactor and pass the quality gates.

## Task 5: Dialogs

**What to build:** Two-column task and goal editors, one wide frame for the other
editors, confirmations, and notifications beside their button.
**Files likely affected:** `app/lib/ui/tasks/views/task_editor_sheet.dart`,
`app/lib/ui/progress/views/goal_editor_sheet.dart`,
`app/lib/ui/tracking/`, `app/lib/ui/people/views/person_editor_sheet.dart`,
`app/lib/ui/notifications/views/notification_panel.dart`, matching tests
**Acceptance criteria:** AC-DSK-018 and 019; drafts, validation and discard behavior
unchanged.
**Dependencies:** Task 1

- [x] Write failing tests for two columns and visible actions at 1280 × 720; then
      implement both editors.
- [x] Write failing tests for the notification popover, Escape, outside click and
      returned focus; then implement it.
- [x] Write failing tests for the wide frame of the remaining editors and for
      confirmation wording; then implement them.
- [x] Refactor and pass the quality gates.

## Task 6: People

**What to build:** The people table and person pane.
**Files likely affected:** `app/lib/ui/people/`, `app/test/people_*`
**Acceptance criteria:** AC-DSK-006, 007 and 013.
**Dependencies:** Task 1

- [x] Write failing tests for columns, search and filters, selection, order and
      paging; then implement them by sharing the existing detail content.
- [x] Refactor and pass the quality gates.

## Task 7: Progress

**What to build:** The goal list and goal pane.
**Files likely affected:** `app/lib/ui/progress/`, `app/test/goals/`
**Acceptance criteria:** AC-DSK-006, 007 and 014.
**Dependencies:** Tasks 1 and 5

- [x] Write failing tests for rows, archive, selection, every pane action and a
      deleted goal; then implement them by sharing the existing detail content.
- [x] Refactor and pass the quality gates.

## Task 8: Task details page

**What to build:** Task details as a page on wide windows.
**Files likely affected:** `app/lib/ui/tracking/views/task_tracking_view.dart`,
`app/lib/ui/tracking/views/open_tracking.dart`, `app/test/tracking/`
**Acceptance criteria:** AC-DSK-015; compact dialog unchanged.
**Dependencies:** Tasks 1 and 5

- [x] Write failing tests for the page, its way back, header actions, history table
      and side column; then implement them.
- [x] Refactor and pass the quality gates.

## Task 9: Task types and Finished tasks

**What to build:** Both destinations with their panes, and the wider finished read.
**Files likely affected:** `app/lib/ui/tracking/views/`,
`app/lib/app/dependencies/app_dependencies.dart`,
`app/lib/app/profile_route_policy.dart`,
`app/lib/data/repositories/tracking_repository.dart`,
`app/lib/data/services/tracking_database.dart`, `app/test/tracking/`
**Acceptance criteria:** AC-DSK-006, 016 and 017.
**Dependencies:** Tasks 1, 5 and 8

- [x] Write a failing SQLite test for type and last activity; then implement it.
- [x] Write failing tests for both routes, selection, in-place editing, the unsaved
      changes question and reopening; then implement them.
- [x] Refactor and pass the quality gates.

## Task 10: Profile and focus

**What to build:** The wide Profile rows, the same segmented Appearance and Language
controls in the wide first-run form, and the side-by-side focus screen.
**Files likely affected:** `app/lib/ui/profile/`, `app/lib/ui/focus/views/`,
matching tests
**Acceptance criteria:** REQ-DSK-018 and 023; compact screens unchanged.
**Dependencies:** Task 1

- [x] Write failing tests for both layouts; then implement them.
- [x] Refactor and pass the quality gates.

## Task 11: Fit, documents and review

**What to build:** Proof that every screen fits, synchronized documents, and a
review of the whole change.
**Files likely affected:** `app/test/desktop/`, `docs/spec/`
**Acceptance criteria:** AC-DSK-002, 023 and 024.
**Dependencies:** Tasks 1 to 10

- [x] Cover the size, language, theme and text matrix and resizing across the
      threshold; fix what it finds.
- [x] Mark the replaced requirements in Features 1 to 5 and 8, and describe the wide
      layout and motion in the design reference.
- [x] Run the Linux application and compare each screen with the canvas.
- [x] Polish Today: quick-add text at body size, the last pane actions aligned with its
      text, and the week summary on the first line at 1280 pixels.
- [x] Polish the wide editors: short fields side by side, segmented cadence and priority,
      goal menus at normal field height, and the priority named as the editor names it.
- [x] Show the percentage in the history table of the Progress pane, as Goal details does.
- [x] Tighten the Task details page: metrics without values take no chart room, the history
      starts within the first 1280 by 720 window, and durations read as hours and minutes.
- [x] Review the whole change, fix accepted findings and pass the quality gates.

## Review checkpoint

Open the application at 1280 × 720 and at a narrow width, and confirm that the wide
screens match the canvas and the narrow ones look as before.

## Assumptions to review

1. Assumption: D01. Compact windows and phones stay exactly as they are — Impact: HIGH
   Assumption answer: Approved by the user on 2026-12-26
2. Assumption: D02. A window is wide from 840 pixels on any device, so a tablet in
   landscape gets the computer layout — Impact: HIGH
   Assumption answer: Approved by the user on 2026-12-26
3. Assumption: D03. Quick add creates a one-time personal task for today, without a
   time, with the defaults of an untouched New task — Impact: MEDIUM
   Assumption answer: Approved by the user on 2026-12-26
4. Assumption: D05. Ctrl+N (Command+N on macOS) is the only new shortcut — Impact: MEDIUM
   Assumption answer: Approved by the user on 2026-12-26
5. Assumption: D06. The first item is selected at the start, Today prefers the next
   activity, and selection is not saved — Impact: MEDIUM
   Assumption answer: Pending
6. Assumption: D07. Rows made for a pointer may be 40 to 47 pixels high — Impact: MEDIUM
   Assumption answer: Pending
7. Assumption: D08. A finished task shows only progress that was saved, without the
   canvas's written "Result" — Impact: LOW
   Assumption answer: Pending
8. Assumption: D09. A month cell counts daily habits ("2 daily") instead of naming
   them, unless Daily Habits is chosen; a week names them — Impact: LOW
   Assumption answer: Approved by the user on 2026-12-26
9. Assumption: P01. Selection on People, Progress, Task types and Finished tasks is
   view state — Impact: LOW
   Assumption answer: Pending
10. Assumption: P02. With enlarged text, the serif header title grows to at most 1.34
   times its size, as app bar titles do; everything else grows fully — Impact: LOW
   Assumption answer: Pending
