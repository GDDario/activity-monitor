# SECTION 2: PLAN

From the [spec](spec.md). Required reading for implementers:
[constitution](../../project/constitution.md),
[conventions](../../project/conventions.md),
[architecture](../../project/architecture.md) and
[design reference](../../project/design-reference.md).

## Architecture impact

No architectural changes, dependencies or migrations. The work is in `ui/`, with
two routes and one wider read in the data layer. View → ViewModel → Use Case or
Repository → Service stays as it is, and existing ViewModels remain the owners of
data. Views get wide variants; they never read repositories.

### Layout rules

`ui/core/layout/window_layout.dart` is the only place with thresholds:

- `isWideWindow(context)`: window width ≥ 840 (today's shell threshold).
- `SplitView(widths, list, details)`, in `ui/core/widgets/split_view.dart`, takes a
  `SplitWidths` from the table below. It shows both when the available width ≥ the sum
  of its two widths, each multiplied by the text scale (never less than 1). Otherwise it shows the list only and reports it, so a
  selection opens the compact details. The pane scrolls on its own, on the canvas
  color with a left border.

| Screen | Details | Minimum list |
| --- | --- | --- |
| Today, People, Finished tasks, task details | 336 | 520 |
| Calendar | 300 | 700 |
| Progress | 400 | 520 |
| Task types | 420 | 520 |

With the 232 px sidebar, all fit in 1280 px.

### Frame

`ApplicationShell` keeps its compact branch. The wide branch is
`DesktopSidebar` + `DesktopHeader` + body, without a drawer or floating button, and
without the 1120 px limit on bodies that own the whole area (`fillsBody`). It receives `title`, `phrase`, `headerActions` and a
`PrimaryAction(label, icon, onPressed, showsShortcut)`; the compact floating button
stays a separate argument. `AppDestination` gains `taskTypes` and `finishedTasks`;
compact navigation keeps its five destinations and two tools by listing them
explicitly instead of using every value.

Ctrl+N and Command+N are bound in the shell with `CallbackShortcuts` and a `Focus`
scope, so a dialog, being another route, does not trigger them.

`WideTheme` sits above every route and gives wide windows standard control density on
every platform and the bounded message bar; compact windows keep the theme as it is.
The shell is one widget tree for both layouts, and keyboard focus goes through the
sidebar, header, list and pane in that order.

The header title grows with enlarged text only up to 1.34 times.
`[ASSUMPTION P02: as app bar titles do, so that the content keeps room.]`

### Routes

`/task-types` and `/finished-tasks` join the router and `ProfileRoutePolicy`. On
compact windows the drawer still opens the dialogs; the routes render a
single-column version if a window is narrowed while there. Task details stay a
pushed page created by `openTaskTracking`, which keeps its model's lifetime, as the
focus screen does: `showDialog` on compact, a `MaterialPageRoute` with
`ApplicationShell` on wide.

### Motion

`ui/core/widgets/living_mark.dart` and `ui/profile/widgets/welcome_plant.dart`
paint the paths of the canvas with `CustomPainter`. One `AnimationController` runs
only while something moves; a cancellable `Timer` covers the rests, so no frames are
requested then and `pumpAndSettle` still settles. `MediaQuery.disableAnimationsOf`
stops both. Both are excluded from semantics. The pose is a pure function of time,
tested without widgets.

## Data model changes

No schema change. `TrackingRepository.loadFinished()` returns, for each finished
task, `id`, `title`, its `TaskType` and `lastActivity` (`DateTime?`), from the tables
it already reads.

## Application contracts

| Contract | Input → output | Failures |
| --- | --- | --- |
| `QuickAddTask.execute(title, date)` (use case) | title, `LocalDate` → saved `OccurrenceId`; builds `TaskDraft.newTask` and calls `SaveTask` | `validation` for a blank or invalid title; storage failures unchanged |
| `ToggleSubtask.execute(aggregate, subtaskId, completed)` (use case, extracted from the focus screen and shared with it) | → `TaskResult` | stale revision, not found, unavailable |
| Today's selection, in `TodayViewModel` | `select(OccurrenceId)`; a selection that disappears moves to the item after it, else to the next activity, the first pending one, the first one | none |
| `TrackingRepository.loadFinished()` | → finished tasks with type and last activity | unavailable |

People, Progress, Task types and Finished tasks keep their selection in the state of
their wide view, which owns the detail ViewModel made by the existing factories and
disposes it when the selection changes. Late responses of a replaced selection are
ignored.

`[ASSUMPTION P01: selection of these four is view state, since no rule depends on it.]`

## Patterns to follow

- Extract the content of `GoalDetailView`, `TypeManagerView` and `PersonDetailSheet`
  from their dialog or sheet frame (`GoalDetailContent`, `TypeEditorForm`,
  `PersonDetailContent`), and use it in both places. Do not copy it.
  `TaskTrackingView` shows either its dialog or its page.
- `TrackingSurface` stays the frame of compact dialogs; on wide windows it takes a
  `maxWidth` and right-aligned Cancel and main actions.
- Strings go in the feature's existing localization class.
- Colors come from `ActivityPalette`, text from the theme. Canvas colors map to the
  palette: `#15422e` primary, `#2e5a44` primaryContainer, `#dbe5df` selectedBadge,
  `#f3f4f0` surfaceMuted, `#e1e3df` border.
- `calendar_view_model.dart` is not changed: the main checkout has unfinished work
  in it.

## Testing strategy

Red, Green, Refactor. Use-case and pose tests are plain unit tests. Finished-task
reading uses real SQLite. Widget tests use the existing fakes, and cover wide
behavior at 1280 × 720 plus the fit matrix of AC-DSK-023. Existing compact tests must
pass unmodified; wide tests that assert the rail, drawer or floating button change
with the requirement they covered. Gates: `dart format .`, `flutter analyze`,
`flutter test`. The Linux application is then run and photographed against the
canvas.

## Security and performance

- No new external input beyond the quick-add title, validated by `TaskTitle`.
- No personal data in logs or failure messages.
- Agenda and calendar rows are built from loaded state; selecting must not reload
  the list.
- Animations request no frames at rest and stop when their screen is disposed.
