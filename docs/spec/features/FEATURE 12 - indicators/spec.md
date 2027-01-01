# SECTION 1: SPEC

## One-line purpose

Let people build panels of the numbers that matter to them, from what the
application already records, and keep them in sight.

## Status and sources

**Implemented before review.** On 2026-12-26 the user asked for this feature to
be specified, designed and implemented without stopping, delegated the decisions,
and asked for the ones worth reviewing to be left in the backlog. Decisions the
user did not make are marked as assumptions, and [tasks.md](tasks.md) lists them
with their options. None of them is approved yet.

- Design: the canvas "Activity Monitor indicators" (2026-12-26). Its names, dates
  and figures are examples; the application shows saved data only.
- Canonical context: [Constitution](../../project/constitution.md),
  [Architecture](../../project/architecture.md),
  [Conventions](../../project/conventions.md),
  [Design reference](../../project/design-reference.md).
- Governing features: [Tasks](../FEATURE%203%20-%20tasks/spec.md),
  [Task custom fields](../FEATURE%208%20-%20task%20custom%20fields/spec.md),
  [Goals and targets](../FEATURE%209%20-%20goals%20and%20targets/spec.md),
  [Desktop layout](../FEATURE%2011%20-%20desktop%20layout/spec.md).

Those features keep owning what a completion, a session, tracked time, a metric
and a goal result are. This feature only reads them. It supersedes the "Insights/
analytics dashboard" entry in Feature 9's out-of-scope list, and adds one entry to
the navigation of REQ-DSK-001 and of the compact drawer.

## Users and use cases

- As a person following my own routine, I want pages read, time and completed
  tasks in one place so that I see my rhythm without opening each task.
- As someone responsible for a company's work, I want a panel with its key numbers
  left on a screen so that everyone sees how the work is going.
- As a user, I want to choose, order and size the indicators so that the panel
  answers my questions and nothing else.
- As a user, I want several panels so that reading, work and goals do not compete.
- As a new user, I want ready-made panels so that I do not start from nothing.

## Definitions

- **Indicator:** one measure, over a source and a period, shown in one way.
- **Panel:** a named, ordered set of indicators with a default period.
- **Template:** a ready-made panel definition. Using it creates an ordinary panel.
- **Source:** whose activity counts: everything, one task type, one task, or the
  tasks with one tag.
- **Elapsed part:** the days of a period from its first day through today.

## Requirements

### A. Panels

1. **REQ-IND-001 — Destination:** The application MUST have an Indicators
   destination, in the wide sidebar after Progress and in the compact drawer.
   `[ASSUMPTION I01: the compact bottom bar keeps Today, Calendar and Progress.]`
2. **REQ-IND-002 — Several panels:** Users MUST be able to create, rename,
   customize, duplicate, reorder and delete panels, and switch between them. The
   first panel is shown when the application starts; the one last shown is kept
   while the application runs. Deleting MUST ask for confirmation and MUST NOT
   touch recorded activity.
3. **REQ-IND-003 — Start:** With no panels, Indicators MUST offer the templates and
   an empty panel. No panel MUST be created without the user asking.
   `[ASSUMPTION I02: the user chooses the first panel; none appears by itself.]`
4. **REQ-IND-004 — Templates:** The application MUST offer these templates, each
   showing its group, name, purpose, period and indicators before it is used.
   The templates MUST be presented by group, in the order Direction, Management,
   Day to day and By subject, each group under a heading announced as a heading,
   with the same groups on the first visit and in New panel. The group MUST be
   only part of the presentation: a panel MUST NOT keep it. New panel MUST start
   with Overview chosen.
   `[ASSUMPTION I03: this set and its contents.]`

   | Group | Template | Period | Indicators |
   | --- | --- | --- | --- |
   | Direction | Strategy | Quarter | Goals one by one; goals reached; completion rate over the period; tracked time by type; completed tasks over the year |
   | Management | Weekly review | Week | Completion rate over the period; completed tasks; tracked time over the period; completed tasks by type; overdue tasks by type; goals one by one |
   | Day to day | Operations | Day | Open tasks; overdue tasks as a list; completion rate; completed tasks; tracked time; completion rate this week |
   | By subject | Overview | Week | Completed tasks; completion rate; tracked time; active days; tracked time over the period; completed tasks by type; goals reached as a list |
   | By subject | Reading | Month | Pages read; reading time; reading sessions; reading days; pages over the period; pages by book |
   | By subject | Focus and study | Week | Tracked time; sessions; active days; time over the period; time by type; study time |
   | By subject | Goals | Month | Goals reached; goals one by one; completed tasks; tracked time |

5. **REQ-IND-005 — Independent copies:** A panel made from a template or by
   duplicating MUST be independent of its origin.
6. **REQ-IND-006 — Period:** A panel MUST have a default period: day, week, month,
   quarter or year, using the calendar periods of REQ-GOL-021. The user MUST be
   able to change the period being viewed without changing the saved default. An
   indicator MUST either follow the panel or keep its own period, and then say
   which. The user MUST be able to move to earlier periods, move forward up to
   now, and return to now. The selection MUST remain in memory only for the
   selected panel and MUST clear when the panel or period kind changes. A past
   period MUST use its last day as the calculation date and MUST update when
   activity changes. The dates MUST be announced and MUST include the year when
   it differs from the current year. Previous and Next MUST name the period in
   their tooltips; Next MUST be disabled at now and Back to now MUST appear in
   the past. Focus MUST remain on the control used or move to Previous when that
   control disappears or becomes disabled.

### B. Indicators

7. **REQ-IND-007 — Measures:** These measures MUST be available:

   | Measure | Value |
   | --- | --- |
   | Completed tasks | Completed, non-deleted occurrences by effective date (REQ-GOL-031) |
   | Open tasks | Occurrences still to be done from today (REQ-IND-029) |
   | Overdue tasks | Occurrences still waiting from an earlier day (REQ-IND-029) |
   | Completion rate | Completed ÷ planned occurrences of the elapsed part |
   | Tracked time | Duration by day, as REQ-GOL-028 |
   | Sessions | Logs by start, as REQ-GOL-029 |
   | Active days | Distinct days with activity, as REQ-GOL-030 |
   | Progress field | The total of one additive numeric field of one task type, such as pages read or episodes watched, as REQ-GOL-032 |
   | Goals reached | Active goals whose current period is met or exceeded, out of the active goals with a current period |
   | One goal | Progress of a chosen goal in its own current period |

   Past goals MUST use the period containing the selected date and the target
   valid for that period. Goals that have not started MUST be excluded from Goals
   reached. A period ending on a past selected date MUST be shown as closed.
   Current paused and archived states MUST be retained when viewing the past:
   they MUST be excluded from Goals reached and One goal MUST show their state.
   Goals reached MUST exclude open at-most and completion rate goals from
   both counts, while its list MUST continue to show them.

8. **REQ-IND-008 — Sources:** Completed tasks, completion rate, tracked time,
   sessions, active days, open tasks and overdue tasks MUST accept everything,
   one task type, one task, or one tag. A progress field MUST accept all tasks of
   its type or one of them. Task type
   means the task's current type, except for a progress field, where only values
   recorded under that type count.

   A task MUST count for a tag when it has the tag now, in every period, past
   ones included. A task with several tags MUST count in full for each of them,
   and once in everything. An indicator MUST keep its tag when the tag is
   renamed. Goals reached, One goal and a progress field MUST NOT accept a tag.

   The editor MUST offer the tags as a group of sources of their own, by name:
   those on at least one task, and the one already chosen. Without any, the group
   MUST NOT appear. A tag MUST be told apart in words from a task or type of the
   same name, also to assistive technology and in the automatic name
   (REQ-IND-013). With a tag chosen, the editor MUST say that the tasks are those
   with the tag now, also in past periods. Tag names MUST NOT be translated.
9. **REQ-IND-009 — Presentations:** An indicator MUST be shown as one of:

   | Presentation | Shows | Available for |
   | --- | --- | --- |
   | Number | The value and its comparison; for One goal, the amount reached and its target instead of a percentage | every measure |
   | Over the period | The value and one bar per part: days for a week or a month, weeks for a quarter, months for a year; for One goal, one bar per period of the goal (REQ-IND-035) | completed tasks, completion rate, tracked time, sessions, progress field, one goal that repeats |
   | Ranking | The largest contributions: by task type when the source is everything, otherwise by task | completed tasks, tracked time, sessions, progress field, open tasks, overdue tasks; not for one task |
   | Progress | The value against its natural whole | completion rate, goals reached, one goal |
   | List | Each active goal with its progress, or the oldest five overdue or next five open occurrences, with dates and a remaining count | goals reached, open tasks, overdue tasks |

   One goal of a level goal MUST be shown as a number where it would be Progress
   (FEATURE 9, REQ-GOL-065).

   One goal MUST start as Progress, and the user MAY choose Number (requested by
   the user on 2026-12-31).

   Over the period MUST NOT be offered for a day; when a panel is viewed by day,
   such an indicator MUST show its number. One goal uses the goal's own periods,
   so this does not apply to it. One goal MUST NOT be offered Over the period
   for a goal with fixed dates: choosing such a goal MUST change that choice to
   Progress, and a saved one MUST show Progress.
10. **REQ-IND-010 — Comparison:** Number and Over the period MUST show the value at
    the same point of the previous period, in words and without judging it. The
    same point is the same number of elapsed days, at most the whole previous
    period; for a day it is the whole previous day. Goal, open and overdue
    measures MUST NOT have a comparison. `[ASSUMPTION I04: same point rather than
    the whole previous period, and no colors or arrows for better or worse.]`
    A finished past period MUST compare with the whole previous period, even when
    it is longer. An unfinished indicator period MUST retain the same-point
    comparison.
11. **REQ-IND-011 — Planned:** Planned occurrences MUST include those the schedule
    of a task called for, even if their day was never opened in the application,
    and exclude deleted ones. A postponed occurrence counts on its new day.
    `[ASSUMPTION I05: today counts as elapsed, so the rate starts low and grows
    during the day.]`
12. **REQ-IND-012 — No own targets:** An indicator MUST NOT have a target of its
    own. Targets belong to goals and appear through One goal and Goals reached.
    `[ASSUMPTION I06: a second kind of target would compete with goals.]`
13. **REQ-IND-013 — Names and size:** An indicator MUST have an automatic name from
    its measure and source, which the user MAY replace, and a size: small or wide.
    Ranking, List and Over the period are wide.
14. **REQ-IND-014 — Customizing:** Users MUST be able to add, edit, order and remove
    indicators with the keyboard using controls on a full-window panel grid. The
    grid MUST match the saved panel in the same window and show live calculated
    values for draft indicators. The indicator editor MUST preview real values.
    Draft values and previews MUST show now even when the panel shows the past;
    returning MUST retain the selected past period. Each tile MUST offer earlier,
    later, size where allowed, edit, move to first, move to last and remove.
    Movement MUST preserve focus and announce the new
    position. Controls MUST name their indicator. The last tile MUST add an
    indicator and explain the limit when disabled. Changes MUST be saved together,
    or discarded together after a confirmation. Users MUST be able to drag a tile
    by its handle with a mouse or a long press with touch or a stylus. The grid
    MUST show the insertion position and scroll near its edges while dragging.
    Other tiles MUST remain in place until the drop. Dropping outside, losing the
    pointer, changing the draft, Escape or Back MUST cancel the drag. Escape and
    Back during a drag MUST leave the editor open. A drop in the original place
    MUST NOT make the draft dirty. Dragging MUST be unavailable while busy.
15. **REQ-IND-015 — Limits:** Panel and indicator names are trimmed, nonblank and at
    most 60 characters. A panel MUST have at most 24 indicators; there MUST be at
    most 30 panels. A panel MAY be empty and then invites adding an indicator.

### C. Calculation

16. **REQ-IND-016 — Source of truth:** Values MUST be calculated from recorded
    activity when shown, never stored. Changes to tasks, logs and goals, a new day,
    and returning to the application MUST update an open panel without action.
17. **REQ-IND-017 — One truth:** The same measure, source and period MUST give the
    same value in every indicator, and the same value a goal gives for the same
    activity.
18. **REQ-IND-018 — No data is not zero:** A rate with nothing planned, or goals
    reached with no active goal, MUST say so instead of showing 0. Counts and time
    without activity are 0.
19. **REQ-IND-019 — Missing source:** When the task, type, field, goal or tag of
    an indicator no longer exists, the indicator MUST stay, say so, and offer
    editing or removing. It MUST NOT silently count everything. A tag that exists
    and is on no task is not missing: the indicator MUST show what it shows with
    nothing to count. When only the field was
    removed from its type, the values already recorded MUST still count, and the
    indicator MUST say that the field is no longer recorded.
20. **REQ-IND-020 — Shared work:** Activity on shared tasks counts once and in full.
    Values MUST NOT be attributed to a person.

### D. Display mode

21. **REQ-IND-021 — Display mode:** A panel MUST have a display mode that fills the
    window with the panel, without navigation or editing controls, with larger
    figures, the panel's name and the time of the last update. It MUST keep
    updating and close with Escape or a visible button. A panel too tall for the
    window MUST scroll. Display mode MUST show the selected period and dates.
    `[ASSUMPTION I07: it fills the application window, not the screen, and shows
    one panel; it does not alternate between panels.]`

### E. Presentation, safety and access

22. **REQ-IND-022 — Tone:** Indicators MUST be calm: no alarm colors, scores,
    rankings of people, or urgency.
23. **REQ-IND-023 — Text equivalents:** Every bar, ring and ranking MUST have its
    values available as text to assistive technology, and MUST NOT depend on color.
24. **REQ-IND-024 — States:** Loading, empty, nothing recorded and unavailable MUST
    be distinct. A failed update MUST keep the last values, say they may be
    outdated and offer to try again.
25. **REQ-IND-025 — Durable changes:** Panel changes MUST survive a restart, be
    all-or-nothing, and never overwrite a newer change; a failed or conflicting
    save MUST keep the draft and offer to try again or reload.
26. **REQ-IND-026 — Upgrade:** Existing data MUST be kept when the application is
    updated to include panels.
27. **REQ-IND-027 — Access and fit:** Everything new MUST support en-US and pt-BR,
    both themes, the keyboard with visible focus, screen readers, 320 px with
    doubled text, and 840 × 600, 1280 × 720 and 1920 × 1080. The create action of
    this destination is New panel, also with the shortcut of REQ-DSK-004.

28. **REQ-IND-028 — Undo removal:** Removing a saved indicator MUST offer an
    accessible Undo for five seconds, retaining it while focused or accessible
    navigation is enabled. Undo MUST restore its position and settings only if
    the panel has not changed; otherwise it MUST say the removal could not be
    undone. A newer removal MUST replace the earlier offer. Undo MUST work after
    switching panels without selecting the original panel, and MUST restore focus
    to the restored tile menu when that panel is shown. Draft removal MUST remain
    part of the changes saved or discarded together.

### F. Open and overdue tasks

29. **REQ-IND-029 — Open and overdue:** Open tasks MUST count the planned,
    uncompleted and non-deleted occurrences from today through the end of the
    indicator's current period. Overdue tasks MUST count the uncompleted and
    non-deleted occurrences whose day has passed, of tasks that are not finished.
    Both MUST use the day an occurrence was postponed to and include days never
    opened in the application (REQ-IND-011).

    An occurrence MUST stop being overdue for good once the next occurrence of
    its task, in schedule order, comes due on its own day, even if that one is
    then completed or deleted. A one-time occurrence therefore stays overdue
    however old it is, and at most one occurrence of a task is overdue.

    Both MUST describe now, also when a past period is viewed, MUST say Now and
    MUST NOT have a comparison. Open tasks with a period of their own MUST also
    name it; overdue tasks MUST NOT offer a period. With nothing to count they
    MUST say “Nothing left in this period.” and “Nothing is late.” A ranking
    groups as REQ-IND-009 says. A list MUST show the five oldest overdue or the
    next five open occurrences, each with its day, and how many more there are.

### G. Rate over the period

30. **REQ-IND-030 — Rate over the period:** Over the period of a completion rate
    MUST give each part the rate of its own planned occurrences, on a fixed scale
    from 0% to 100%. A part containing the calculation date MUST count only
    through that date. A part with nothing planned, or after the calculation
    date, MUST have no bar and MUST say which of the two it is; it MUST NOT be
    shown as 0%. A part at 0% MUST keep the mark of a recorded zero. Each part
    MUST give its rate with its completed and planned counts as text. The value
    MUST remain the rate of the whole elapsed part, not the average of the parts.

### H. Details

31. **REQ-IND-031 — Opening a tile:** Activating a tile of a panel MUST open what
    is behind its number, for the same source and period, past periods included.
    The whole tile MUST be the target, with visible focus and hover states, and
    MUST be announced as a button that says what it opens. Its options menu MUST
    remain a separate control. Customizing, dragging and display mode MUST NOT
    open details, and a tile whose source is missing MUST open nothing. The
    details MUST fill a compact window and MUST be a dialog on a wide one, with
    the indicator's name, period and value at the top. Closing them MUST return
    the focus to the tile.
32. **REQ-IND-032 — Rows:** The details MUST come from the same calculation as
    the number, so that their amounts add up to it:

    | Measure | Details |
    | --- | --- |
    | Completed tasks, completion rate, open, overdue | Each occurrence, with its task, day and state, ordered by day; the completion rate also gives its counts |
    | Tracked time, sessions, progress field | Each task that added something, with its amount, largest first |
    | Active days | Each task with its own days, and a sentence saying that a day shared by several tasks counts once |
    | Goals reached | Each active goal with its progress, saying which are not counted yet |

    The state MUST be Done, Overdue (an occurrence that overdue tasks count,
    REQ-IND-029), Still to come (a later day) or Planned (any other occurrence
    not done). The lists MUST NOT be limited to five and MUST NOT add entries up
    as “Others”. A long list MUST be built as it is scrolled. With nothing to
    list, the details MUST use the sentences of the tile.
33. **REQ-IND-033 — Further:** A task MUST open its task details, for the
    occurrence of its day when the row has one, where it is completed and edited
    as anywhere else. One goal MUST open the goal's details directly, and each
    goal of Goals reached MUST open them. A ranking entry on a tile MUST open its
    own details: a task type the same indicator narrowed to that type, a task its
    task details, and “Others” the details of the whole indicator.
34. **REQ-IND-034 — Current details:** Open details MUST update when activity
    changes or a day passes, together with the panel, and MUST keep their scroll
    position. A failed update MUST keep what is shown, say it may be outdated and
    offer to try again.

### I. One goal over time

35. **REQ-IND-035 — Goal over time and expected progress:** Over the period of One
    goal MUST give one bar for each of the last 12 periods of the goal, the
    current one included, or for each since the goal began when there are fewer.
    In a past panel the last is the period of the selected date. Amounts, targets
    and results MUST be those of the goal's details, on one scale that holds all
    of them; a completion rate MUST use 0% to 100%.

    Each period's own target, or limit, MUST be marked across its place by a line
    told apart by shape, with a legend in words; a period without one MUST NOT
    have a line. A period on a break MUST have no bar and MUST be named as a
    break; a period without a reading MUST have no bar and MUST say so; a zero
    MUST keep the mark of a recorded zero. The current period, while it is open,
    MUST be marked as in progress in words. Each period MUST give its dates,
    amount, target and result as text.

    Number and Progress of a yearly goal, and of a goal with fixed dates and an
    end date, MUST also say what was expected by now, in the words of the goal's
    details, also when announced. Nothing MUST be said when there is no expected
    progress.

## Business rules

- An indicator is a question; its answer always comes from Features 3, 8 and 9.
- Percentages use occurrences, never time or money.
- Values with different units are never added. A progress field belongs to one type
  so that its unit is one.
- Panels belong to the local profile and are not shared.
- Changing the viewed period is presentation state.
- Periods are calendar dates in the device's calendar; clock changes do not alter
  them.

## Edge cases

| Situation | Expected behavior |
| --- | --- |
| The first day of a month is compared | It is compared with the first day of the previous month. |
| 31 March is compared with February | February is used whole. |
| A session crosses midnight at the end of a period | Each portion counts in its own period. |
| A daily task's past days were never opened | They count as planned, not completed. |
| A finished task | Its past activity counts; days after it was finished are not planned. |
| An occurrence is deleted | It is neither planned nor completed. The task and its recorded activity remain, as in goals. |
| A task no longer exists in storage | Its activity no longer counts anywhere, and an indicator for it says so. |
| A field is removed from its type | The recorded values still count, and the indicator says that the field is no longer recorded. |
| Tasks of a later day are completed early | They count, and show on their day in Over the period. |
| A task changed type | Its completions and time follow its current type; its old field values stay with the old type. |
| A task gains or loses a tag | Its whole activity joins or leaves the indicators of that tag, past periods included. |
| A tag is on no task | Its indicators show 0, or that nothing was planned. |
| A goal is archived or paused | It leaves Goals reached. One goal still shows it with its state. |
| A day has nothing planned and another has nothing completed | The first has no bar and says nothing was planned; the second shows 0%. |
| A ranking has many entries | The five largest are shown and the rest are added as one "Others" entry. |
| A period indicator is in a panel viewed by another period | It keeps its own period and names it. |
| Two windows edit the same panel | The second save is refused with a reload path. |
| Midnight passes in display mode | The panel moves to the new day by itself. |
| The last panel is deleted | The templates are offered again. |

## Acceptance criteria

```text
AC-IND-001
Given no panels
When Indicators is opened
Then the templates and an empty panel are offered and nothing was saved

AC-IND-002
Given a template
When the user uses it
Then a panel with its name, period and indicators is saved and shown, also after a restart

AC-IND-003
Given a book whose current page went from 40 to 65 and then to 90 this week
When a weekly Pages read indicator for everything is shown
Then it shows 50

AC-IND-004
Given 3 completed and 2 open occurrences through today this week, and 4 planned for later days
When the weekly completion rate is shown
Then it shows 60%, 3 of 5

AC-IND-005
Given a daily task whose last three days were never opened in the application
When the completion rate including those days is shown
Then those days count as planned

AC-IND-006
Given a session from 23:50 to 00:40 across the end of a week
When weekly tracked time is shown in each week
Then the first has 10 minutes of it and the second 40

AC-IND-007
Given it is Wednesday, with 5 completions this week, and 4 through Wednesday and 9 in all of last week
When weekly completed tasks is shown
Then the comparison is 4

AC-IND-008
Given three active goals, two of them met and one in progress
When Goals reached is shown
Then it shows 2 of 3

AC-IND-009
Given no active goals, or nothing planned
When Goals reached or the completion rate is shown
Then it says so and shows no number

AC-IND-010
Given an indicator for one task type, task or goal
When that source no longer exists
Then the indicator says its source no longer exists and offers editing and removing

AC-IND-011
Given an open panel
When a task is completed or time is recorded
Then its values change without action

AC-IND-012
Given a panel being customized
When indicators are added, moved with the keyboard and removed, and the panel is saved
Then the panel shows exactly that set in that order, also after a restart

AC-IND-013
Given unsaved changes
When the user cancels
Then a confirmation is asked, and discarding leaves the saved panel as it was

AC-IND-014
Given a panel changed elsewhere or a storage failure
When the user saves
Then nothing is partly saved, the draft is kept, and trying again or reloading is offered

AC-IND-015
Given a monthly panel with one indicator fixed to the week
When the user views the panel by year
Then the others show the year, that one still shows the week and says so, and the saved default is still the month

AC-IND-016
Given a panel
When display mode is opened
Then only the panel fills the window, it keeps updating, and Escape returns to the panel

AC-IND-017
Given a database created by the previous version
When the application starts
Then all earlier data is intact and panels can be created

AC-IND-018
Given a panel with every presentation
When it is read with a screen reader
Then each indicator announces its name, value, period and comparison, and charts announce their values

AC-IND-019
Given 320 pixels with doubled text, and 840 by 600, 1280 by 720 and 1920 by 1080, in both languages and both themes
When every Indicators screen and dialog is shown
Then nothing overflows and everything is reachable

AC-IND-020
Given the same tasks and dates in a time goal and in an indicator
When both are shown
Then their values are equal

AC-IND-021
Given a goal of 30 with 1 reached in its current period
When its One goal indicator is changed from Progress to Number
Then it shows 1, with "1 of 30" as its detail, and no percentage or ring, also after a restart
And changing it back to Progress shows 3%

AC-IND-022
Given seven indicators with mixed sizes at window widths 840, 1280 and 1920
When the panel is customized
Then the indicators occupy the same rows as in the saved panel

AC-IND-023
Given seven indicators
When the last is moved to first and the panel is saved
Then this takes four actions including Customize and Save
And changing a small tile to wide takes three actions including Customize and Save

AC-IND-024
Given a tile is moved or resized
Then focus stays on that tile and its position is announced
And its controls name the indicator

AC-IND-025
Given a new or edited draft indicator
Then its real calculated value appears before the panel is saved

AC-IND-026
Given a panel with mixed tile sizes
When a tile is dragged to a new position and the panel is saved
Then the draft and saved panel MUST show the same order and rows
And the position MUST be announced

AC-IND-027
Given a drag in progress
When it is canceled or dropped outside the grid
Then the draft MUST remain unchanged and nothing MUST be saved

AC-IND-028
Given a touch gesture over a tile
When the user scrolls without a long press
Then the page MUST scroll without dragging

AC-IND-029
Given a past period
When Previous, Next or Back to now is used
Then dates change across year boundaries, Next never moves beyond now, and the dates are announced

AC-IND-030
Given a closed past period
When its values and comparison are shown
Then all planned occurrences and the whole previous period are included
And a longer unfinished indicator period uses the same point

AC-IND-031
Given a past period is shown
When activity changes, midnight passes, or the application resumes
Then activity changes update its values and the selected period remains

AC-IND-032
Given a past period and a goal
When its indicators are shown
Then the goal period and target valid on that date are used and goals starting later are excluded
And goals currently paused or archived retain their current state

AC-IND-033
Given a past period
When customizing or previewing an indicator
Then draft values show now and returning restores the past period

AC-IND-034
Given a past period
When viewing the panel or display mode
Then dates include the year when needed and wording describes the selected period
And the controls support keyboard focus and fit all supported sizes

AC-IND-035
Given a saved indicator is removed
When Undo is activated
Then its position and settings MUST be restored durably
And the offer MUST be keyboard accessible and announced

AC-IND-036
Given the panel changed or was deleted after removal
When Undo is activated
Then it MUST be refused without overwriting changes and the user MUST be told

AC-IND-037
Given a newer removal or another selected panel
When Undo is activated
Then only the newest removal MUST be undone without changing the selected panel
And focus MUST return to the restored menu if its panel is shown

AC-IND-038
Given a one-time task of last week, or of two years ago, not completed
When overdue tasks are shown
Then it counts until it is completed or deleted, or its task is finished
And postponing it to tomorrow makes it open instead

AC-IND-039
Given a weekly task missed on Monday
When overdue tasks are shown
Then it counts through Sunday, and not once the next Monday comes due

AC-IND-040
Given a daily task missed for three days
When overdue tasks are shown
Then those days add nothing

AC-IND-041
Given occurrences never opened in the application
When open or overdue tasks are shown
Then they count as planned

AC-IND-042
Given an open panel, viewing now or a past period
When a task is completed or midnight passes
Then open and overdue values describe now, with no comparison

AC-IND-043
Given open or overdue tasks as a number, a ranking or a list
When they are shown
Then the values, days and remaining count are given, and nothing to count is said calmly

AC-IND-044
Given a database of the previous version with panels
When it is upgraded, also after an upgrade that failed
Then every panel is intact

AC-IND-045
Given 2 of 4 occurrences completed on Monday and 3 of 3 on Tuesday, the current day
When the weekly completion rate is shown over the period
Then the bars show 50% and 100%
And the value shows 71%, 5 of 7

AC-IND-046
Given a day with nothing planned, a day with nothing completed and days still to come
When the completion rate over the period is read
Then the first has no bar and says nothing was planned
And the second has the mark of a recorded zero and says 0% with its counts
And the days still to come have no bar and say so

AC-IND-047
Given a completion rate over the period that follows its panel
When the panel is viewed by day
Then the indicator shows its number

AC-IND-048
Given an indicator of any measure and source, now or in a past period
When its details are opened
Then the amounts or rows add up to the number of the tile
And for active days a day shared by tasks counts once, which the details say

AC-IND-049
Given a completion rate with occurrences done, missed, never opened, of today and of a later day
When the details of an indicator that includes them are read
Then each has its day and state, and the counts of the rate are given

AC-IND-050
Given the details of an indicator
When a task is completed from them
Then the details and the panel update without losing the scroll position

AC-IND-051
Given a panel
When a tile is activated with the keyboard or a screen reader
Then it is announced as a button that opens its details, which open
And its menu still opens by itself, and closing the details returns the focus to the tile

AC-IND-052
Given a compact window and a wide one
When details are opened
Then they fill the first and are a dialog on the second

AC-IND-053
Given a ranking by type, a ranking by task, One goal and Goals reached
When an entry, the tile or a goal is activated
Then the narrowed details, the task's details or the goal's details open

AC-IND-054
Given a tile being customized or dragged, in display mode, or with a missing source
When it is activated
Then no details open

AC-IND-055
Given a weekly goal whose target went from 100 to 150
When it is shown over the period
Then each week has its own target, marked and given as text

AC-IND-056
Given a goal with a week on a break
When it is shown over the period
Then that week has no bar and is announced as a break, not as zero

AC-IND-057
Given a yearly goal, or a goal with fixed dates and an end date
When it is shown as Number or Progress
Then it says the same expected value as its details
And nothing is said when there is none

AC-IND-058
Given a goal with fixed dates
When an indicator for it is edited
Then Over the period is not offered
And choosing it while Over the period is selected changes the choice to Progress

AC-IND-059
Given One goal over the period, also in a panel viewed by day
When it is read with a screen reader or without color
Then every period gives its dates, amount, target and result as text
And the current period is named as in progress

AC-IND-060
Given no panels
When Indicators is opened
Then the templates are offered under Direction, Management, Day to day and By subject, in that order
And each shows its purpose, period and indicators, and each group's name is announced as a heading

AC-IND-061
Given New panel
When it is opened
Then it offers the same templates under the same headings as the first visit, with Overview chosen

AC-IND-062
Given the Strategy, Weekly review or Operations template
When the user uses it
Then the saved panel has the period and the indicators of REQ-IND-004, and no group

AC-IND-063
Given a panel created from the previous Operations template
When the application is updated
Then its name, period and indicators are unchanged

AC-IND-064
Given any template, in both languages and in the windows of REQ-IND-027
When it is offered and a panel is made from it
Then the panel is valid, nothing overflows and everything is reachable

AC-IND-070
Given two tasks of different types with the same tag, and a task without it
When an indicator of any measure that accepts a tag is shown for it
Then the first two are counted and the third is not

AC-IND-071
Given a task with two tags
When the indicators of each tag and of everything are shown
Then it counts in full for each tag and once in everything

AC-IND-072
Given an indicator for a tag
When the tag is renamed, left on no task, or deleted
Then the indicator follows the new name, shows that there is nothing to count,
or says that its source no longer exists

AC-IND-073
Given an open panel with an indicator for a tag, viewing now or a past period
When the tags of a task change
Then its values change without action

AC-IND-074
Given tags on tasks, a tag on no task, and a task with the name of a tag
When the sources of an indicator are chosen
Then only the tags in use are offered, together and by name, and told apart in words
And choosing one says that tasks count by the tags they have now
And without tags in use no group of tags is offered

AC-IND-075
Given a ranking of a tag
When it is shown and an entry or the tile is activated
Then it ranks by task, the entry opens the task's details and the tile the rows
behind the number
```

## Out of scope

Targets on indicators, formulas between indicators, combining tags, tags on
goals, filters by companion, values per person, sharing or exporting panels,
alternating panels, forecasts, notifications, and data from outside the
application.
