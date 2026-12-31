# SECTION 1: SPEC

## One-line purpose

Give people on a computer an Activity Monitor that uses the window, the pointer
and the keyboard, instead of a phone interface stretched to fit.

## Status and sources

**Implemented before review.** On 2026-12-26 the user asked for this
specification to be written and implemented without stopping for approval, with
questions left for the end. Every decision they did not make is marked as an
assumption and listed in [tasks.md](tasks.md).

Source: the design canvas "Activity Monitor desktop redesign" (2026-12-26), which
the user reviewed, and the [design reference](../../project/design-reference.md).
Its names, dates and figures are examples; the application shows saved data only.

Features 1 to 9 keep owning their behavior. This feature owns how that behavior
is arranged on wide windows, and replaces the requirements listed under
[Replaced requirements](#replaced-requirements) there.

## Users and use cases

- As a computer user, I want every destination visible at the side so that I can
  move around without opening a menu.
- As a computer user, I want to select an item and see its details beside the
  list so that I keep my place.
- As a computer user, I want to create things from a labeled button or the
  keyboard so that I do not hunt for a floating button.
- As a computer user, I want forms that use the available width so that I scroll
  less.
- As a phone user, I want my interface to stay as it is.

## Definitions

- **Wide window:** at least 840 logical pixels wide. Any other window is compact.
  Width alone decides, so a tablet in landscape is also wide.
- **Details pane:** the area beside a list that shows the selected item.

## Requirements

### A. Frame

1. **REQ-DSK-001 — Sidebar:** Wide windows MUST show a permanent, labeled sidebar
   with the application mark and name, Today, Calendar, Progress, People, Task
   types and Finished tasks, and Profile at the bottom with the saved name and
   picture. The active destination MUST be identified by more than color.
   _(Indicators, after Progress, is added by
   [FEATURE 12](../FEATURE%2012%20-%20indicators/spec.md) REQ-IND-001.)_
2. **REQ-DSK-002 — No phone controls:** Wide windows MUST NOT show bottom
   navigation, a floating button, a menu button or a navigation drawer.
3. **REQ-DSK-003 — Header:** Each wide destination MUST have one header row with a
   serif title, a short phrase, notifications, and its main create action as a
   labeled button: New task on Today and Calendar, New person on People, New goal
   on Progress, Create type on Task types. It MUST stay visible while content
   scrolls.
4. **REQ-DSK-004 — Keyboard creation:** Ctrl+N (Command+N on macOS) MUST run the
   main create action of the current wide destination, and MUST do nothing while
   that action is unavailable or a dialog is open. The New task button MUST show
   the shortcut. No other shortcut is added.
5. **REQ-DSK-005 — Focus session:** While a focus session exists, the sidebar MUST
   show its task, interval position and remaining time, and open it. Today MUST
   NOT repeat it in its content on wide windows.
6. **REQ-DSK-006 — Compact unchanged:** Compact windows MUST keep their current
   navigation, layouts, dialogs and controls.
   The wide design does not cover them.
7. **REQ-DSK-007 — Resizing:** Crossing between compact and wide MUST keep the
   destination, filters, search and selection, and MUST NOT lose an open editor's
   draft.

### B. Lists and details

8. **REQ-DSK-008 — Details pane:** Today, Calendar, People, Progress, Task types
   and Finished tasks MUST show a details pane beside the list when both fit at a
   readable width, which MUST include a 1280 × 720 window at normal text size.
   When they do not fit, selecting an item MUST open its details as on compact
   windows, and Calendar's selected day MUST follow the grid.
9. **REQ-DSK-009 — Selection:** The selected row MUST be identified by more than
   color and exposed to assistive technology. If the selected item disappears, the
   next available item is selected. With no items, no pane is shown.
   `[ASSUMPTION D06: the first item is selected at the start; Today starts with
   the next activity, else the first pending one. Selection is not saved.]`
10. **REQ-DSK-010 — Today:** Today MUST show, in order, the rhythm summary with
    next activity, companion count and weekly goals; scope filters; quick add; and
    the grouped agenda as compact rows with completion, time, title, companions,
    cadence and high priority. Its pane MUST show schedule, notes, subtasks that
    can be checked, cadence, companions and priority, and offer Start focus, Edit,
    Postpone, Delete, completion and Open progress and history.
11. **REQ-DSK-011 — Quick add:** Entering a title in quick add MUST create a
    one-time, personal task for today without a time, keep the field ready for the
    next one, and select the new task. An empty title MUST do nothing. A failure
    MUST keep the text and say so.
    Quick add uses the same defaults as an untouched New task.
12. **REQ-DSK-012 — Calendar:** Period, previous, next, Today and Month/Week MUST
    sit in the header. Day cells MUST show task titles with solo and collaborative
    markers and the number of tasks that did not fit. When cells are too narrow
    for titles, the existing indicators remain. The pane MUST show the selected
    day's counts and tasks, with completion and opening available.
    A month cell MUST count daily habits ("2 daily") instead of naming them,
    unless Daily Habits is chosen; a week names them.
13. **REQ-DSK-013 — People:** People MUST be a table with person, categories,
    today's shared activity and the last activity together. The pane MUST show the
    person's details, edit action, and ordered, paged shared activities.
14. **REQ-DSK-014 — Progress:** Goals MUST be listed by cadence with result,
    amount and percentage, archived goals on request. The pane MUST offer
    everything in Goal details (REQ-GOL-042).
15. **REQ-DSK-015 — Task details page:** On wide windows task details MUST be a
    page with a way back, the actions in its header, progress, metrics and a
    history table in the main area, and setup and goals beside them when they fit.
16. **REQ-DSK-016 — Task types page:** Task types MUST be a destination listing
    every type with its group, number of fields and hidden state. The pane MUST
    show built-in types read-only and edit custom types in place. Leaving unsaved
    changes MUST ask first.
17. **REQ-DSK-017 — Finished tasks page:** Finished tasks MUST be a destination
    listing title, type and last activity. The pane MUST show the activity history
    and offer Open details and, after confirmation, Reopen task.
    `[ASSUMPTION D08: the design's "Result" is shown only as saved progress.]`
18. **REQ-DSK-018 — Profile:** Profile MUST place each setting's name and
    explanation beside its control, within a readable width.

### C. Dialogs and focus

19. **REQ-DSK-019 — Editors:** On wide windows, New task and Goal editors MUST use
    two columns: what it is, and when it happens or how it is measured. Every
    editor MUST keep its actions visible, fit the window, and end with Cancel and
    one main action.
20. **REQ-DSK-020 — Notifications:** On wide windows notifications MUST open next
    to their button and close with Escape or a click outside.
21. **REQ-DSK-021 — Confirmations:** Confirmations MUST name the consequence and
    use verbs that say what each button does.
22. **REQ-DSK-022 — Undo:** On wide windows Undo feedback MUST appear as a compact
    bar at the bottom of the content without covering controls or stretching
    across the window, keeping its existing timing.
23. **REQ-DSK-023 — Focus screen:** On wide windows the timer and the task with its
    steps MUST sit side by side.

### D. First run and motion

24. **REQ-DSK-024 — First run:** On wide windows first-time setup MUST show a
    welcome panel with a plant drawing beside the form.
25. **REQ-DSK-025 — Plant motion:** The plant MUST sway in a breeze for about 4
    seconds, rest for 3, bend in a gust and spring back for about 4, rest for 3,
    and repeat.
26. **REQ-DSK-026 — Mark motion:** The leaves of the sidebar mark MUST move gently
    for about 5 seconds and rest for about 9.
27. **REQ-DSK-027 — Reduced motion:** With reduced motion requested, the plant and
    the mark MUST stay still. Motion MUST NOT carry information or be announced,
    and nothing may be redrawn during rests.

### E. Language and access

28. **REQ-DSK-028 — Access:** Everything new MUST support en-US and pt-BR, light and
    dark themes, keyboard use with visible focus, screen readers and targets of at
    least 40 logical pixels for pointer rows and 48 for icon buttons.
    `[ASSUMPTION D07: rows made for a pointer may be 40 to 47 pixels high.]`
29. **REQ-DSK-029 — Fit:** Wide layouts MUST have no overflow and keep all content
    reachable at 840 × 600, 1280 × 720 and 1920 × 1080, also with doubled text.
30. **REQ-DSK-030 — Empty and failed states:** Empty, filtered-empty and unavailable
    states MUST remain distinct, say what happened in plain words, and offer the
    one useful action.

## Replaced requirements

On wide windows only:

| Requirement | Replaced by |
| --- | --- |
| Feature 1 REQ-NAV-006, 008, 009, 010 (menu button and drawer) | REQ-DSK-001 to 003 |
| Feature 2 REQ-CAL-013 (Month/Week under the title, floating action) | REQ-DSK-003, 012 |
| Feature 3 floating creation, REQ-TSK-029 | REQ-DSK-003, 015 |
| Feature 3 REQ-FOC-007 (In Focus card on Today) | REQ-DSK-005 |
| Feature 4 REQ-HOM-008, 013 (floating action, card order) | REQ-DSK-003, 010 |
| Feature 5 REQ-PEO-015 (New person under the title) | REQ-DSK-003, 013 |
| Feature 8 interface revision (Task types and Finished tasks in the drawer) | REQ-DSK-001, 016, 017 |

## Business rules

- This feature adds no stored data and changes no rule of Features 1 to 9.
- Selection, filters and pane visibility are presentation state.
- Completing, postponing, deleting, undoing and saving use the existing commands,
  with their revision checks and failure messages.
- A summary, a list and its pane MUST describe the same saved records.

## Edge cases

| Situation | Expected behavior |
| --- | --- |
| The selected task is deleted, postponed or filtered out | The next available item is selected; Undo stays available. |
| Midnight passes with a task selected | Today reloads and selects from the new day. |
| The window narrows while an item is selected | The list remains; the item can be opened as on compact windows. |
| A long title, name or translated label | It wraps or is shortened with the full text available; controls keep their size. |
| A custom type has unsaved changes and another is selected | The person is asked to keep editing or discard. |
| A stale edit in a pane | The existing conflict message and reload appear; nothing is overwritten. |
| Ctrl+N while typing in a field | The create action opens; typed quick-add text is kept. |
| Text is doubled on a small wide window | The pane gives way and the sidebar scrolls. |
| Storage is unavailable | Navigation works; the content says so and offers to try again. |

## Acceptance criteria

```text
AC-DSK-001
Given a wide window
When any main destination is shown
Then the sidebar lists every destination, marks the active one, and there is no bottom bar, floating button, menu button or drawer

AC-DSK-002
Given a compact window
When any main destination is shown
Then its navigation, floating button and drawer are as before this feature

AC-DSK-003
Given Today or Calendar on a wide window with data available
When the person selects New task or presses Ctrl+N
Then the task editor opens for today or for the selected day

AC-DSK-004
Given a create action that is unavailable, or an open dialog
When Ctrl+N is pressed
Then nothing opens

AC-DSK-005
Given a focus session
When any wide destination is shown
Then the sidebar shows its task and remaining time, and selecting it opens the session

AC-DSK-006
Given a 1280 by 720 window at normal text size
When Today, Calendar, People, Progress, Task types or Finished tasks has items
Then the list and the details of the selected item are visible together

AC-DSK-007
Given a wide window without room for a pane
When an item is selected
Then its details open as on a compact window

AC-DSK-008
Given a selected task on Today
When it is deleted, postponed or excluded by a filter
Then the next available task is selected and the pane shows it

AC-DSK-009
Given Today on a wide window
When a title is entered in quick add
Then one one-time task for today is saved, selected and counted, and the field is empty

AC-DSK-010
Given quick add
When the title is blank, or saving fails
Then nothing is created, and after a failure the text is kept and an error is shown

AC-DSK-011
Given a subtask in Today's pane
When it is checked
Then the change is saved and survives reopening

AC-DSK-012
Given Calendar on a wide window
When a day has more tasks than fit in its cell
Then the cell shows titles and the number of remaining tasks, and the pane lists all of them

AC-DSK-013
Given People with saved people
When a person is selected
Then the pane shows their details and shared activities, which can be reordered and paged

AC-DSK-014
Given Progress with goals
When a goal is selected
Then the pane shows its period, history, linked tasks and every existing action

AC-DSK-015
Given task details opened on a wide window
When the person goes back
Then the previous destination appears with its filters and selection

AC-DSK-016
Given a custom type with unsaved changes
When another type or destination is selected
Then the person is asked before the changes are discarded

AC-DSK-017
Given a finished task
When the person confirms Reopen task
Then it leaves the list and its history is kept

AC-DSK-018
Given the task or goal editor on a wide window
When it opens at 1280 by 720
Then its fields are in two columns and Cancel and the main action are visible

AC-DSK-019
Given notifications opened on a wide window
When Escape is pressed or the person clicks outside
Then they close and focus returns to their button

AC-DSK-020
Given an undoable action on a wide window
When its feedback appears
Then it is a bounded bar that offers Undo for the existing time

AC-DSK-021
Given first-time setup on a wide window
When it is shown
Then the plant alternates two movements with a rest after each, and saving continues as before

AC-DSK-022
Given reduced motion
When the plant or the mark is shown
Then neither moves and no frames are requested

AC-DSK-023
Given 840 by 600, 1280 by 720 and 1920 by 1080, both languages, both themes and doubled text
When each wide screen is shown
Then nothing overflows and all content is reachable

AC-DSK-024
Given a window that crosses the wide threshold in either direction
When it is resized
Then destination, filters, search and selection are kept
```
