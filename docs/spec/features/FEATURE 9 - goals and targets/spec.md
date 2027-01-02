# SECTION 1: SPEC

## One-line purpose

Let users set measurable goals over their existing tasks and see, period by
period, how much they did, whether they are on pace, and what remains —
derived from activity logs recorded once, with time counted on the day it
actually happened.

## Status and sources

Approved by the user on 2026-12-04. **Revised 2026-12-04 for re-approval** after
the assumption review (totals row, first period, single timer); see
[tasks.md](tasks.md).

- Product decisions G01–G37:
  [Goals and Progress — Interview Decisions](../../../grill-me-docs/goals-and-progress-decisions.md).
  They are reviewed decisions, not assumptions. G01 was revised on 2027-01-01:
  goals MAY also use every task of one type as their source.
- Analysis: [Discovery](../../../grill-me-docs/goals-objectives-analytics-discovery.md).
- Canonical context: [Constitution](../../project/constitution.md),
  [Architecture](../../project/architecture.md),
  [Conventions](../../project/conventions.md),
  [Design reference](../../project/design-reference.md),
  [ADR 0001](../../../adr/0001-use-sqlite.md).
- Governing features: [Calendar](../FEATURE%202%20-%20calendar/spec.md),
  [Tasks](../FEATURE%203%20-%20tasks/spec.md) (including focus sessions),
  [Home](../FEATURE%204%20-%20home%20screen/spec.md),
  [People](../FEATURE%205%20-%20people%20screen/spec.md),
  [Profile](../FEATURE%206%20-%20profile%20screen/spec.md),
  [Task custom fields](../FEATURE%208%20-%20task%20custom%20fields/spec.md).

This feature has three parts, delivered in order:

1. **Storage baseline** — one consolidated schema version replaces the nine
   incremental ones (G16, G27–G29).
2. **Session time** — activity logs record when their time occurred, and
   focus sessions record their focus time as logs (G12–G15, G17–G21, G30).
3. **Goals** — goal definition, period progress, and their presentation
   (G01–G11, G22–G26, G31–G37).

### Amendments to other specifications

On completion, these statements are superseded and the owning specs MUST be
updated to point here:

| Spec | Superseded statement | Replacement |
| --- | --- | --- |
| Calendar | REQ-CAL-008 example-entry sentence; REQ-CAL-010; REQ-CAL-011 version-1 adoption; upgrade ACs | REQ-GOL-001–003 |
| Tasks | Migration appendix "0004" upgrade path; upgrade ACs under "Integration, upgrade, and presentation"; REQ-FOC-001 entry points; REQ-FOC-004 duration-timer sentence and AC-FOC-005; REQ-FOC-008 lifecycle; focus "Out of scope: … automatically recording focused time" | REQ-GOL-001–003, REQ-GOL-007, REQ-GOL-011–015, REQ-GOL-049 |
| People | AC-PEO-015 upgrade wording | Fresh-install criterion |
| Profile | Upgrade-specific failure wording | REQ-GOL-003 |
| Task custom fields | REQ-CFL-013 "session date/time" (one instant); REQ-CFL-022 start/stop timers (removed) and AC-CFL-012; durable timer state in REQ-CFL-025; AC-CFL-001 upgrade | REQ-GOL-005–010 |
| Task custom fields | REQ-CFL-027 "User-authored … units MUST NOT be auto-translated", only for a unit a goal shows whose text equals a supplied one | REQ-GOL-048 |
| Navigation (app shell) | Compact bottom bar Today · Calendar | REQ-GOL-040 |

## Users and use cases

- As a local user, I want to set a weekly time target across one or more
  tasks so that I can replace my weekly tracking spreadsheet.
- As a local user, I want annual and fixed-range goals with their own explicit
  targets so that a yearly plan is not assumed to be 52 × my weekly plan.
- As a local user, I want to see whether I am on pace and what pace remains
  so that I can adjust calmly instead of discovering the gap at year end.
- As a local user, I want to change a target without rewriting past results
  so that my history stays honest.
- As a local user, I want to mark breaks so that vacations do not count as
  missed periods.
- As a local user, I want late-night sessions and focus sessions counted on
  the days they actually happened so that daily and weekly totals are right.
- As a local user, I want my focus time saved automatically so that working
  in focus mode counts toward my goals without double entry.
- As a local user, I want a task to show which goals it feeds so that I
  understand why I am doing it.

## Requirements

### A. Storage baseline

1. **REQ-GOL-001 — Single baseline:** The persisted schema MUST be defined by
   exactly one migration and one database version, which produces every
   structure previously created by versions 1–9, plus session time data
   (REQ-GOL-005) and goal storage. This feature MUST NOT add a second
   migration (G16; G27 as revised on 2026-12-05). On 2027-01-01 the
   four migrations added since were folded in as well, so the schema is again
   one migration, `0001_initial_schema`, at version 1. Later schema changes add
   migrations after it.
2. **REQ-GOL-002 — Empty start:** A new installation MUST start with no
   example calendar entries or other sample records (G29).
3. **REQ-GOL-003 — Pre-baseline databases:** A database created by a
   version from before the current single migration, including a version-1
   database with an earlier history or none, MUST be reported as unavailable
   storage, left untouched, and never reset or deleted automatically. Removing
   it is a manual user action (G28).
4. **REQ-GOL-004 — Behavior preservation:** Apart from REQ-GOL-002, every
   existing feature MUST behave on a fresh baseline database exactly as it did
   on a fully upgraded version-9 database.

### B. Session time

5. **REQ-GOL-005 — Time segments:** An activity log that records elapsed time
   MUST store when that time occurred as one or more non-overlapping time
   segments, each with a start and an end instant, ordered by start (G17).
   When a task type has several session-level Duration fields, the first in the
   type's order is the session duration: it is checked against the segments,
   scaled across them, receives focus time, and counts toward goals. The others
   are ordinary values (revised 2026-12-05).
6. **REQ-GOL-006 — Manual entry:** Recording a session manually MUST ask for a
   start date and time and MAY accept a finish time. Without a finish, start
   plus duration form one continuous segment. With a finish, the duration
   defaults to finish − start and MAY be lowered; a duration longer than the
   span MUST be rejected with field guidance (G18, G30). Until the user picks a
   start, a new entry's start defaults to now minus the entered duration
   (revised 2026-12-05).
7. **REQ-GOL-007 — Single timer:** The focus session MUST be the only timer in
   the application. The start/stop duration timer of Task custom fields MUST
   be removed, including its controls and saved state. Time not captured by
   focus is recorded through manual entry (REQ-GOL-006).
8. **REQ-GOL-008 — Duration correction:** Changing the duration of a log that
   has segments MUST keep its segments and distribute the corrected duration
   across them in proportion to their lengths (G20).
9. **REQ-GOL-009 — No future time:** No segment MAY end after the current
   instant. A segment MUST end after it starts.
10. **REQ-GOL-010 — Logs without time:** Logs of types without a Duration field
    keep a single session instant (their start), used for ordering and period
    attribution. Editing the start of a multi-segment log MUST shift all its segments by the
    same amount, preserving gaps.

### C. Focus time as progress

11. **REQ-GOL-011 — Focus log:** A focus session on a task whose type records
    Duration MUST produce exactly one activity log for that task, whose
    segments are the periods during which a focus interval was running.
    Breaks and paused time MUST NOT be included (G12, G13). A focus log MAY
    leave required log fields empty; they are required the next time the user
    saves the log, and the time counts toward goals immediately (revised
    2026-12-05).
12. **REQ-GOL-012 — Write points:** The focus log MUST be created when the
    first focus interval stops running, and updated each time a focus interval
    stops running: pause, interval finished, skip, restart, phase change, end
    session, leaving the focus screen, or the application closing (recorded on next open from the
    saved session). No log MUST exist before any focus time has run (G21).
13. **REQ-GOL-013 — One record:** Record progress from the focus screen MUST
    edit the session's focus log, not create another (G14).
14. **REQ-GOL-014 — Tasks without Duration:** Focus MUST remain available on
    tasks whose type has no Duration field; it MUST record no log and MUST show
    advice that this focus time will not count toward goals (G15).
15. **REQ-GOL-015 — Focus log integrity:** After the session ends, the focus
    log is an ordinary log: editable and deletable like any other. Deleting it
    during an active session MUST end the link, and later focus time MUST start
    a new log.

### D. Goal definition

16. **REQ-GOL-016 — Goal:** Users MUST be able to create, edit, pause, resume,
    archive, and restore goals. A goal MUST have a title, optional description,
    one measure, a task source, a cadence, a start date, and a target. Titles
    are trimmed, nonblank, and at most 200 characters; descriptions at most
    10,000. A goal MUST be deleted only when the user explicitly asks to delete
    it and confirms; deletion never removes recorded activity. Creating or
    editing a goal with chosen tasks MUST require at least one linked task; a
    goal over a task type MUST require none. A goal that later loses all its
    tasks, by unlinking or task deletion, MUST be kept and shown as having no
    linked tasks (revised 2026-12-05).
17. **REQ-GOL-017 — Measures:** A goal MUST measure exactly one of: tracked
    time, sessions, active days, completed occurrences, or the total of one
    numeric metric whose readings can be added, completion rate, level, or
    finished tasks. A goal MUST use at least or at most, except completion
    rate and finished tasks MUST use at least. A level MUST choose latest or
    best and a unit; other measures MUST NOT choose a reading. Only metric
    and level goals MUST have a unit.
18. **REQ-GOL-018 — Linked tasks:** A goal MUST use chosen tasks or every task
    of one type. A type source MAY be used by every measure except level and
    MUST have no task links; a metric goal by type MUST choose a source field,
    and all other goals MUST NOT choose one. A task MUST NOT be linked by hand
    to a goal over a type. A level MUST use at most one chosen task and a
    metric for each link. For chosen-task goals, users MUST link tasks
    explicitly, from the goal or from the task. A task MAY feed several goals.
    A goal MUST NOT accept a task that cannot provide its measure; the picker
    MUST explain why (a new goal accepts the choice and asks for another
    measure instead, REQ-GOL-051) (e.g. a time goal needs a type with Duration)
    (G10, G03). It MUST distinguish a task with only non-additive metrics from
    one with no numeric metrics.
19. **REQ-GOL-019 — Numeric metric goals:** A numeric goal over chosen tasks
    MUST choose one metric per linked task; one over a type MUST choose one
    field of the type that can be added up. A newly linked metric MUST be
    additive. Existing links to non-additive metrics MUST remain editable and
    savable, retain their calculation and history, and show a notice in details
    and the editor that readings are added. Further such links MUST be refused.
    All chosen metrics MUST share the same unit text; units MUST NOT be
    converted (G33). Metrics without unit text MAY be chosen; a blank unit
    matches only a blank unit (revised 2026-12-05). A new goal MUST offer every
    additive metric unit the existing tasks record and, even when no task
    exists, every unit in which a new task of a type that is not hidden could
    be linked before anything is logged. Units that only exist once logged,
    such as those of exercise sets and checklists, are offered from then on.
    While no task can provide the chosen unit, the editor MUST name the task
    types whose new tasks could (revised 2026-12-27).
20. **REQ-GOL-020 — Cadence:** A goal MUST be recurring (weekly, monthly,
    quarterly, yearly) or fixed (a start date and an optional end date). Daily
    goals MUST NOT be offered (G26).
21. **REQ-GOL-021 — Calendar periods:** Weeks run Sunday through Saturday for
    goals and the Calendar alike; months, quarters, and years are calendar
    months, quarters (Jan–Mar, …), and years in the device's local calendar
    (G04). The first period of a recurring goal is the one containing its
    start date and MUST require the full target, even when the goal starts
    mid-period.
22. **REQ-GOL-022 — Targets:** Targets MUST be positive and finite. Time
    targets MUST be entered in hours and minutes; counts MUST be whole numbers.
    Completion rate targets MUST be between 1 and 100 and MAY be decimal.
23. **REQ-GOL-023 — Target revisions:** Changing a target MUST create a dated
    revision that applies from the start of the period containing the change
    date. Results of closed periods MUST NOT change because of a revision
    (G22).
24. **REQ-GOL-024 — Breaks:** Users MUST be able to add, edit, and remove
    breaks (date ranges, also retroactively). Breaks MUST be visible in goal
    history (G23, G24).
25. **REQ-GOL-025 — Lifecycle:** Stored states are active, paused, and
    archived (G35); there is no draft state. Pausing acts as an open-ended break from the pause date until
    resumed. Archived goals are hidden from the main list, read-only, and keep
    their history, which ends on the day they were archived; restoring a goal
    treats the archived time as a break (revised 2026-12-05). Results (met, exceeded, in progress, not met, break) MUST
    be calculated, never stored. Reaching a target MUST NOT change the goal's
    state or any task (G35).

### E. Measurement and attribution

26. **REQ-GOL-026 — Source of truth:** Goal progress MUST be derived from
    existing activity logs, occurrences, and goal definitions at the time it
    is shown. Activity MUST NOT be copied per goal. Creating, editing, or
    deleting a log or occurrence MUST be reflected in every affected goal.
27. **REQ-GOL-027 — Goal span:** Only activity inside the goal's span counts:
    from its start date to its end date (fixed) or through the current period
    (recurring), excluding breaks. Linking a task counts its matching history
    within that span (G11).
28. **REQ-GOL-028 — Tracked time:** The sum of Duration over each segment's
    portion that falls within the period. A segment crossing midnight or a
    period boundary contributes each portion to its own day and period (G17,
    G31).
29. **REQ-GOL-029 — Sessions:** The number of logs whose first segment (or
    session instant) starts within the period. A log counts once (G31).
30. **REQ-GOL-030 — Active days:** The number of distinct local dates in the
    period with any segment portion or session instant from a linked task
    (G31).
31. **REQ-GOL-031 — Completed occurrences:** The number of completed,
    non-deleted occurrences of linked tasks whose effective date falls in the
    period (G32).
32. **REQ-GOL-032 — Numeric metrics:** Each log's value for the chosen metric,
    as already derived by the task's own progress rules (e.g. pages read from
    successive current pages, distinct episodes), counted in the period where
    the log starts and summed (G31).
33. **REQ-GOL-033 — Overlapping activity:** Logs from different tasks that
    overlap in time each count fully.
    Overlapping logs are summed, not merged, because each is a separate
    recorded activity.

### F. Progress calculations

34. **REQ-GOL-034 — Period result:** For each period of a recurring goal the
    application MUST derive target, actual, remaining (target − actual, not
    below zero), completion percentage, and result: break (fully covered by a
    break or pause), in progress (current period), met (actual ≥ target),
    exceeded (actual > target), or not met (closed, eligible, actual < target,
    including zero) (G23, G24). A missing reading MUST yield no actual,
    remaining, percentage, variance, or closed result. At-most and completion
    rate goals MUST remain in progress until closed, unless fully covered by a
    break or pause. A closed at-most goal MUST be met at or below its target
    and otherwise not met, and MUST NOT be exceeded (REQ-GOL-060).
35. **REQ-GOL-035 — Completion percentage:** actual ÷ target × 100. It MAY
    exceed 100 % and MUST be visible when it does. It MUST NOT be shown when
    the target is missing or zero, the measure is level, or the goal is at most.
    A completion rate MUST show its own rate instead.
36. **REQ-GOL-036 — Expected progress:** For fixed goals with an end date and
    for yearly goals (revised 2026-12-05, G25):
    target × eligible days elapsed ÷ total eligible days, where eligible days
    exclude breaks and pauses; schedule variance = actual − expected (G25).
    At-most, completion rate, and level goals MUST NOT show expected progress.
37. **REQ-GOL-037 — Required pace:** Remaining ÷ remaining eligible days,
    including today, for the current period of a recurring goal and for fixed
    goals with an end date; whole-unit measures round up. Yearly goals and
    fixed goals longer than eight weeks MUST also show the pace per week. No
    pace MUST be shown once the target is met, after the end date, or for
    goals without an end date (G36). At-most, completion rate, and level goals
    MUST NOT show pace.
38. **REQ-GOL-038 — Consistency:** Met (or exceeded) closed periods ÷ eligible
    closed periods, shown with both counts ("8 of 10 weeks"). Break periods
    and the current period are excluded. With no closed eligible period, no
    rate is shown. Closed periods without a result MUST NOT count.
39. **REQ-GOL-039 — Totals row:** For each cadence, the Goals list MUST show a
    total for the active goals sharing the same measure (and unit). The total
    target is the sum of their current targets. The total actual counts each
    log, occurrence, or active day once, even when it feeds several of those
    goals, by link or by type. When any of those goals count the same task, a
    note MUST say that some goals overlap (G01). Totals MUST exclude at-most,
    completion rate, and level goals, and goals whose source no longer exists
    (REQ-GOL-056), and MUST include finished tasks.

### G. Presentation

40. **REQ-GOL-040 — Progress destination:** A Progress destination MUST be
    added. The compact bottom bar becomes Today · Calendar · Progress; the
    drawer and wide navigation list all destinations (G06).
    _(Wide windows ([FEATURE
    11](../FEATURE%2011%20-%20desktop%20layout/spec.md)): the sidebar lists
    the destinations (REQ-DSK-001).)_
41. **REQ-GOL-041 — Goals list:** Progress MUST list active and paused goals
    with their current-period result, actual vs. target, and a progress bar,
    grouped by cadence. Archived goals MUST be reachable separately. An empty
    state MUST invite creating a first goal without implying failure.
42. **REQ-GOL-042 — Goal details:** Details MUST show the current period
    (actual, target, remaining, percentage, required pace), period history
    with results and breaks, consistency, target revisions, linked tasks
    (each opening its task details), and, for fixed goals, expected progress.
    _(Wide windows ([FEATURE
    11](../FEATURE%2011%20-%20desktop%20layout/spec.md)): the details are
    shown in a pane beside the list when it fits (REQ-DSK-008 and 014).)_
43. **REQ-GOL-043 — Task contributions:** Task details MUST list the goals the
    task feeds, by link or through its type, with its contribution to each
    goal's current period, and MUST allow linking and unlinking goals over
    chosen tasks (G03). A goal that counts the task through its type MUST say
    so and MUST NOT offer unlinking.
44. **REQ-GOL-044 — Today card:** Today MUST show one compact "This week" card
    summarizing weekly goals ("3 of 7 met · 2 in progress") that opens
    Progress. It MUST be hidden when there are no active weekly goals. Goals
    behind pace MUST be presented neutrally (G37).
    _(Wide windows ([FEATURE
    11](../FEATURE%2011%20-%20desktop%20layout/spec.md)): the weekly summary
    is one of the facts above the agenda, not a card (REQ-DSK-010).)_
45. **REQ-GOL-045 — Language and tone:** Results MUST use calm wording (in
    progress, met, needs attention); "failed" and alarming colors MUST NOT be
    used. No composite or overall "life score" MUST be shown anywhere.

### H. Safety and accessibility

46. **REQ-GOL-046 — Durable, atomic changes:** Goal changes, links, revisions,
    breaks, logs, segments, and focus logs MUST survive restart; each save is
    all-or-nothing; failures keep the draft and allow retry without duplicates.
47. **REQ-GOL-047 — Concurrency:** Stale goal or log edits MUST NOT overwrite
    newer changes; the user receives a conflict message with a reload path.
48. **REQ-GOL-048 — Accessibility and language:** All new controls, results,
    numbers, and messages MUST support en-US and pt-BR, keyboard access,
    screen readers, enlarged text at 320 px width, and both themes. Charts and
    progress bars MUST have textual equivalents.
    A unit text the built-in task types supply, such as `pages`, MUST be shown
    in the application's language wherever a goal shows its unit; any other unit
    stays as the user wrote it. A goal stores only the unit's text, so a
    user-authored unit equal to a supplied one is shown the same way. Units that
    would read the same in the unit list, in the totals of one cadence, or in a
    message about another unit MUST remain distinguishable.
    Stored units and how they match (REQ-GOL-019) MUST NOT change (revised
    2026-12-27).


### I. Focus entry (single timer)

49. **REQ-GOL-049 — Focus from any task:** Focus MUST be startable from the
    details of any unfinished task, with or without an occurrence: from a card
    it is linked to that occurrence; from task details opened elsewhere (for
    example from a goal) it is linked to the task only. A session linked to an
    occurrence MUST end when that occurrence is completed or deleted; a
    task-only session ends only when the user ends it or the task is finished.
    Intervals stay fixed at 25/5/15 minutes; skipping a break starts the next
    focus interval, so long sessions are possible.

### J. Completion rate

50. **REQ-GOL-050 — Completion rate:** A completion rate goal MUST count
    planned and completed occurrences using REQ-IND-011 over the elapsed
    period through today, starting no earlier than the goal start and ending
    on the archive date when archived. Closed periods MUST use their whole
    span. Occurrences on break dates MUST be excluded from both counts. The
    actual MUST be completed divided by planned times 100; nothing planned
    MUST yield no reading. Cards, rows, history, details, and One goal MUST
    show the rate, both counts, and the target, or a sentence when nothing is
    planned, except that a fully broken history period MUST show its break.
    A task's contribution MUST show its own rate and counts, or the same
    sentence. Closed eligible periods MUST be met at or above the target.

### K. Starting a goal from tasks

51. **REQ-GOL-051 — Task-first creation:** A new goal editor MUST present, in
    order, the tasks, suggestions, measure with unit, repetition, target and
    title. With chosen tasks it MUST offer only the measures and units all of
    them can provide; with none it MUST offer every measure the editor creates
    and no suggestion. Each measure MUST have a one-line explanation. A chosen
    task MUST NOT be dropped, and a measure or unit the chosen tasks cannot
    share MUST NOT be replaced: the editor MUST show it as unchosen, ask for
    another, and accept it again once the tasks allow it. Only the measure a new
    goal opens with, while the user has neither chosen one nor typed a target,
    MUST give way to the first suggestion of a first task that cannot provide
    it. When the chosen tasks do not share a measure that one of them provides,
    the editor MUST name the measures they have in common and why each other
    one is missing. Editing a goal MUST keep its measure fixed and the fields
    the editor cannot create.
52. **REQ-GOL-052 — Suggestions:** A suggestion MUST fill the measure, unit,
    metric of each task and a weekly repetition, and MUST leave the target to
    the user; a target typed for another measure MUST be cleared. No suggestion
    may lead to a refused task. Built-in book and comic tasks MUST suggest
    pages or issues, time and active days; gym and calisthenics sessions, active
    days and repetitions; study and work time and active days; series episodes
    and time; cleaning and general completed occurrences and active days.
    Custom types MUST suggest their own additive numbers, time when they have
    Duration, and completed occurrences. With several tasks, a number MUST be
    suggested only when each of them has such a number of its own in the unit.
    Every other combination MAY still be chosen by hand.
53. **REQ-GOL-053 — Summary and title:** Once a new goal has tasks, a measure
    and a target, the editor MUST sum it up in one sentence with the target,
    unit, repetition and number of tasks, and MUST show the title that a blank
    title field will be given. A typed title MUST NOT be overwritten.
54. **REQ-GOL-054 — More options:** Description, start date and breaks MUST be
    under More options, closed for a new goal, open when editing a goal with a
    description or breaks, and open while it holds an error. Its state MUST be
    announced. A fixed goal MUST keep its end date beside the repetition. In
    Portuguese, goal breaks MUST be called "Folgas".

### L. Goals over a task type

55. **REQ-GOL-055 — Counted tasks:** A goal over a task type MUST count every
    task whose current type is that type, including finished tasks and tasks
    created later, within the span of REQ-GOL-027. A numeric goal MUST add only
    the values of its field recorded under that type, also those of a task
    that has another type now (REQ-IND-008). A goal and an indicator of the
    same type, measure and week MUST show the same value.
56. **REQ-GOL-056 — Missing source:** The type MUST exist; a hidden type still
    does. Without it the goal MUST have no reading, MUST say that the task
    type no longer exists, MUST keep its definition, and MUST stay out of
    totals and consistency. The same MUST apply, saying that the field no
    longer exists, to a numeric goal whose field neither the type nor a
    recorded log can add up. A field removed from its type MUST keep counting
    its recorded values, and the goal MUST say it is no longer recorded.
    Neither MUST make other goals unavailable.
57. **REQ-GOL-057 — Choosing the source:** A new goal MUST offer, above the
    tasks, a choice between chosen tasks and every task of a type. The second
    MUST replace the task list with a choice among the types that are not
    hidden, and MUST say that tasks created later count too. Measures and
    suggestions MUST then come from the type: time only with Duration, never
    level, and a number chosen by field, named with its unit. Switching
    between the two MUST keep what was chosen in each until saving, and only
    the one in view MUST be saved. The summary MUST name the type instead of
    the number of tasks; the suggested title MUST NOT change. Editing a goal
    MUST show its source and field without changing them.
58. **REQ-GOL-058 — Showing the source:** Goal cards and details MUST name the
    type where linked tasks are told, and details MUST list the tasks that
    contributed within the goal's span, which a finished tasks goal MUST replace
    with the list of REQ-GOL-068. Saving a task, changing its type, or changing
    a type MUST refresh the goals shown.

### M. Goals that stay within a limit

59. **REQ-GOL-059 — Limit measures:** A new goal of tracked time, sessions,
    active days, completed occurrences, or a numeric total MUST offer, under
    its target, a choice of at least or at most, with at least chosen at
    first. Other measures MUST NOT offer it, and choosing one of them MUST
    return to at least. The choice MUST apply over chosen tasks and over every
    task of a type. The target MUST still be positive. Editing a goal MUST
    show its direction without changing it. Level goals offer the same choice
   (REQ-GOL-064).
60. **REQ-GOL-060 — Limit results:** An at-most goal MUST be in progress while
    its period is open, below, at, or above the limit. A closed eligible
    period MUST be met at or below the limit, without activity included, and
    otherwise not met. Breaks, pauses, and consistency MUST work as for other
    goals. Goals reached MUST leave an open at-most goal out of both counts and
    keep it in its list, because only closing the period can reach it.
61. **REQ-GOL-061 — Showing a limit:** Wherever a limit or its result is named
    (summary, suggested title, cards, rows, details, target history, period
    history, task details, and indicators), the application MUST say that the
    target is a limit, for example "At most 5 h a week". An open period MUST
    say how much is left, that it is at the limit, or how much is above it. No
    percentage, required pace, expected progress, celebration, or alarming
    color MUST be shown. The progress bar MUST show how much of the limit was
    used, stop when full, and have that information as its textual equivalent.
    One goal MUST show it as a bar, never as a ring.

### N. Goals that reach a level

62. **REQ-GOL-062 — Readings:** A level MUST read one number of its one task:
    a numeric field recorded in logs, whatever its summary, or the weight of an
    exercise once it was logged. A reading MUST be the recorded value, also
    where totals derive another, so that a book's current page gives the page
    reached. Readings MUST NOT be added. Only readings of the goal's span
    within the period count (REQ-GOL-027), dated by the start of their log.
63. **REQ-GOL-063 — Level results:** Latest MUST be the last reading by instant
    and then by log order. Best MUST be the highest reading for at least and the
    lowest for at most. A level MUST be met while its reading is at or beyond
    the target in its direction, also while the period is open, and MUST NOT be
    exceeded. Otherwise an open period MUST be in progress and a closed one not
    met. Without a reading there MUST be no actual and no closed result, unless
    breaks cover the whole period. Goals reached MUST count open level goals.
64. **REQ-GOL-064 — Creating a level:** A new goal MUST offer Reach a level only
    when exactly one task is chosen and it has a number to read, and never over
    a task type. With several tasks, the explanation of unshared measures MUST
    say that a level uses one task, and another task MUST NOT be linked to a
    saved level that has one. The editor MUST then offer the number, named with
    its unit, latest or best with a line explaining each, and at least or at
    most. The target MUST accept decimals, carry the unit, and follow
    REQ-GOL-022. Editing a goal MUST show these choices without changing them,
    except that a newly linked task MAY choose among its numbers in the goal's
    unit.
65. **REQ-GOL-065 — Showing a level:** Cards, rows, details, histories, and
    indicators MUST show the reading and the target with at most or at least in
    words, for example "79 kg, target 78 kg at most", and target history and
    task details MUST say the same words. A period without a reading MUST say
    "No reading in this period.", which is not zero. Durations MUST be shown in
    hours, minutes, and seconds. No percentage, progress bar, remaining amount,
    required pace, or expected progress MUST be shown. One goal MUST show a
    level as a number where it would show Progress, without a ring or bar. The
    summary and suggested title MUST name the number, the direction, the
    reading, and the repetition, for example "Weight: at most 78 kg, latest
    reading, each month".

### O. Goals that count finished tasks

66. **REQ-GOL-066 — Counted tasks:** A finished tasks goal MUST count each of
    its tasks that is still finished, once, on the day it was finished, within
    the span of REQ-GOL-027. It MUST count chosen tasks or every task of a type
    (REQ-GOL-055). Reopening a task MUST remove it from every period, and
    finishing it again MUST count it on the new day. Logged activity and
    completed occurrences MUST NOT count. Totals MUST count a task once when
    several goals count it.
67. **REQ-GOL-067 — A count like others:** Results, consistency, required pace,
    and expected progress MUST work as for other counts, in whole tasks, with
    expected progress rounded down. The goal MUST use at least. A new goal MUST
    offer Finished tasks for any task and type, MUST explain that a task counts
    when it is finished and not on each completed day, and MUST NOT suggest it.
    The summary and suggested title MUST read like "Finish 12 tasks a year", in
    the singular for one task. In Portuguese the measure MUST call these tasks
    "finalizadas", never "concluídas".
68. **REQ-GOL-068 — Finished tasks shown:** Details MUST list the tasks finished
    in the current period, each with its day, newest first, each opening its
    task details, and MUST show no list without one. For a goal over a type,
    this list MUST take the place of the contributors of REQ-GOL-058. Goal
    lists, goal details, task details, and One goal MUST be updated when a task
    is finished or reopened.

## Business rules

- **Identity:** Goals, revisions, breaks, and links use stable identifiers.
  Links reference task identity; renaming a task, type, or field MUST NOT
  change what a goal measures.
- **Single record of activity:** A session is recorded once, as a log. Goals,
  periods, and summaries only read it.
- **Time attribution:** Segment portions belong to the local date (device
  calendar) on which they occurred. Sessions, numeric values, and logs without
  time belong to the period of their start.
- **Targets are dated, sources are not:** Target revisions apply from the start
  of their period; closed periods keep their targets. Task links apply to the
  goal's whole span (G11).
- **Eligibility:** A period fully covered by breaks or pause is a break period.
  A partly covered period keeps its full target (G23).
- **Missing equals zero:** A closed eligible period without activity is not
  met with zero; only breaks make a period not applicable (G24).
- **Independence:** Goals never complete, finish, reopen, or reschedule tasks
  or occurrences. Task targets from Task custom fields remain separate (G03).
- **Units:** Values with different units are never added; time is never added
  to counts.
- **Local profile:** Goals belong to the local profile; logs on shared tasks
  count fully (G07).

## Edge cases

| Situation | Expected behavior |
| --- | --- |
| Book read on 12 days, not finished | A finished tasks goal counts nothing. |
| Task finished on 31 December | It counts in that year; one finished on a Saturday counts in that week. |
| Finished task reopened, then finished again | It leaves the old period and counts on the new day. |
| At most 78 kg, reading 78 | Met; 79 is in progress until the period closes, then not met. |
| Level of a book's current page, 40 then 90 | The page reached, 90, not 50 pages read. |
| Level period without a reading | No reading; no result once closed, and left out of consistency. |
| Limit of 5 h with 5 h 1 min in an open week | In progress, 1 min above the limit; not met once the week closes. |
| Limit period without activity | Met once it closes. |
| Fixed limit with no end date | Never closes; stays in progress. |
| Goal created on a Thursday (weekly 150 min) | First week still requires 150 min. |
| Weekly goals overlap through a shared task | Total target sums targets; total actual counts each log once; overlap note shown. |
| Focus started from a goal's task list | Session linked to the task only; it does not end on occurrence changes. |
| Session 23:50–00:40 (50 min) | 10 min on the first day, 40 on the second; if a week ends at midnight, each portion goes to its own week. |
| Focus 1 h, pause 30 min, focus 1 h | One log, 2 h, one segment per uninterrupted focus run; breaks and pauses excluded. |
| Focus interval restarted or phase changed while running | The time already focused is kept in the focus log. |
| App closed during a running focus interval | On reopening, the elapsed focus portion is written to the focus log. |
| Duration corrected from 2 h to 1 h 30 on a two-segment log | Segments kept; each scaled by 0.75. |
| Manual entry with finish before start, or duration above span | Rejected with field guidance; nothing saved. |
| Target raised on Wednesday | The whole current week uses the new target; earlier weeks keep theirs. |
| Target lowered after a missed week | That week remains not met. |
| Task linked mid-year | Its logs from the goal's start onward count; earlier logs do not. |
| Task unlinked | Its contributions disappear from every period of that goal. |
| Goal loses its last task | The goal is kept and shows that it has no linked tasks; editing it requires linking one. |
| Break covering a whole week | That week shows "break" and is excluded from consistency. |
| Break covering two days of a week | Week keeps its full target. |
| Goal paused then resumed | Paused span behaves as a break. |
| Book created after a goal over every Book task | It counts without being linked. |
| Task changes type | A goal over its old type stops counting it, except a numeric goal for the values recorded under that type. |
| Type of a goal no longer exists | No reading; the goal says so, keeps its definition, and is left out of totals. |
| Fixed goal with no end date | Progress toward target only; no expected or required pace. |
| Fixed goal past its end date | Final result shown; no pace. |
| Target met mid-period | Shown as met/exceeded; remaining 0; no pace; task unaffected. |
| Task type changed so it no longer records Duration | Past time still counts; the goal shows that the task no longer records time. |
| Numeric metric field retired or replaced | Past values count; the goal shows the metric is no longer recorded. |
| Numeric goal started before any task exists | The units of the task types are offered; the editor names the types that provide the chosen unit. Saving still requires a linked task. |
| Two tasks' logs overlap in time | Both count. |
| Leap year / DST week | Calendar dates decide periods; a 23- or 25-hour day is still one day. |
| Device time zone changes | Instants are re-read in the current zone; days may shift. No error. |
| Pre-baseline database present | Storage unavailable message; data untouched. |

## Acceptance criteria

### Storage baseline

1. **AC-GOL-001:** Given a fresh installation, when the app starts twice, then
   the baseline schema is applied once, no example entries exist, and every
   existing feature's tests pass against it.
2. **AC-GOL-002:** Given a database created before the current single
   migration, when the app starts, then storage is reported unavailable and the
   file is unchanged.

### Session time

3. **AC-GOL-003:** Given a manual session starting 23:50 with 50 minutes,
   when saved, then the first day receives 10 minutes and the next day 40.
4. **AC-GOL-004:** Given a manual session 14:00–15:00, when the duration is
   lowered to 45 minutes, then it saves; when raised to 70, then it is
   rejected and nothing is saved.
5. **AC-GOL-005:** Given task details opened from a goal (no occurrence), when
   focus runs 25 minutes and ends, then one log of 25 minutes exists for the
   task; and no start/stop timer control is offered anywhere.
6. **AC-GOL-006:** Given a log with segments of 60 and 60 minutes, when its
   duration is corrected to 90, then the segments contribute 45 and 45.

### Focus time

7. **AC-GOL-007:** Given a Study task, when focusing 60 min, pausing 30,
   focusing 60, and ending, then exactly one log exists with 120 minutes, one
   segment per uninterrupted focus run, and none for breaks or pauses (revised
   2026-12-05).
8. **AC-GOL-008:** Given a running focus interval, when the app is closed and
   reopened after it would have finished, then the log includes that interval.
9. **AC-GOL-009:** Given an active focus session with a log, when Record
   progress is saved with pages read, then the same log holds the pages and
   no second log exists.
10. **AC-GOL-010:** Given a General task, when focus starts, then advice states
    the time will not count toward goals and no log is created.

### Goals

11. **AC-GOL-011:** Given English (150 min/week) linked to one Study task,
    when 30 + 60 minutes are logged this week, then the goal shows 90 of 150
    min, 60 remaining, 60 %, in progress, and the daily pace over remaining
    days.
12. **AC-GOL-012:** Given a closed week with 0 minutes and no break, then it is
    not met with 0; given a break covering it, then it shows break and is
    excluded from consistency.
13. **AC-GOL-013:** Given a weekly target raised from 150 to 180 on Wednesday,
    then this week's target is 180 and earlier weeks still show 150.
14. **AC-GOL-014:** Given one 30-minute log on a task linked to a weekly, a
    yearly, and a general-learning goal, then each shows +30 minutes and
    exactly one log exists.
15. **AC-GOL-015:** Given seven weekly time goals with disjoint tasks totalling
    1,080 minutes, then the total row shows 1,080 target. Given weekly
    "English 150" and "Learning 300" sharing one Study task and one 60-minute
    log, then the total shows 450 target and 60 actual, with the overlap note.
16. **AC-GOL-016:** Given an 828-hour 2027 goal with two break weeks, on
    30 June, then expected progress = 828 × eligible days elapsed ÷ total
    eligible days, and required pace per day and per week are shown.
17. **AC-GOL-017:** Given 120 of 60 minutes, then 200 % and exceeded are shown;
    the linked task and its occurrences are unchanged.
18. **AC-GOL-018:** Given a numeric pages goal, when linking a task whose only
    metric is in "páginas", then the task is not offered and the reason is
    shown.
19. **AC-GOL-019:** Given a completed-occurrences goal, when Monday's
    occurrence is postponed to Tuesday and completed, then it counts for
    Tuesday.
20. **AC-GOL-020:** Given a task logged April–July and a goal spanning
    June–July, when linked, then only June–July logs count; when unlinked, then
    none count.
21. **AC-GOL-021:** Given a deleted or edited log, when Progress is reopened,
    then every affected goal reflects the change.
22. **AC-GOL-022:** Given a paused goal, when resumed two weeks later, then the
    paused weeks show break.
23. **AC-GOL-023:** Given an active weekly goal, then Today shows the "This
    week" card; given none, then the card is absent.
24. **AC-GOL-024:** Given task details for a linked task, then its goals and
    this period's contribution are listed, and linking another goal there
    updates that goal.
25. **AC-GOL-025:** Given a stale goal edit or a failed save, then no partial
    data is stored and the draft remains with retry or reload guidance.
26. **AC-GOL-026:** Given compact and wide layouts in en-US and pt-BR with
    enlarged text, keyboard, and a screen reader, then all goal screens and
    numbers are reachable and readable without overflow, including textual
    equivalents for bars.
27. **AC-GOL-027:** Given no tasks, when a new goal measures the total of a
    number, then "pages" is offered as a unit; when it is chosen, then the
    editor names Book as a type that provides it. Given a hidden type and no
    task of that type, then the units only it records are not offered.
28. **AC-GOL-028:** Given the application in pt-BR, when a numeric goal in the
    built-in "pages" is created and shown, then its unit reads "páginas" in the
    editor, cards, totals, details, task contributions, and indicators, and the
    stored unit is still "pages". Given the user's own "páginas" beside it, then
    both units can be told apart in the unit list and in the totals.

29. **AC-GOL-029:** Given latest readings of 80 and 79, when creating a numeric
    goal, then the readings cannot be selected, and pages, episodes, repetitions
    and checklist items remain available. Given a saved goal linked to those
    readings, when opening or editing it, then it shows a notice, keeps the sum
    159 and its history, and can be saved without removing the link.

30. **AC-GOL-030:** Given an invalid measure, direction, reading, source, task,
    or target combination, when it is constructed, then it MUST be rejected
    with the invalid field identified.
31. **AC-GOL-031:** Given existing goals, when the database is upgraded, then
    their links, targets, breaks, order, and results MUST be preserved. Given a
    failed upgrade, when reopened, then the database MUST remain usable.
32. **AC-GOL-032:** Given new kinds and sources, when saved and reopened, then
    their fields MUST survive. When opened and saved in the existing editor,
    then their fields MUST be preserved.
33. **AC-GOL-033:** Given a missing reading, when a period closes, then it MUST
    have no result or consistency contribution. Given an open limit or rate,
    when Goals reached is shown, then it MUST remain in progress and be
    excluded from both counts but remain listed.

34. **AC-GOL-034:** Given a completion rate goal, its elapsed planned and
    completed counts MUST match the indicator, including postponed, deleted
    and unopened occurrences; 3 of 5 MUST show 60%.
35. **AC-GOL-035:** Given an 80% target, a closed period at 80% MUST be met
    and one at 79% MUST be not met; a period with nothing planned MUST have
    no rate or closed result unless fully broken, and MUST NOT count for
    consistency.
36. **AC-GOL-036:** Given an open completion rate goal, it MUST remain in
    progress until it closes and MUST NOT show pace or expected progress.
37. **AC-GOL-037:** Given a completion rate goal, One goal MUST show its
    rate, counts and target, or a sentence when nothing is planned.
38. **AC-GOL-038:** Given a book, when it is chosen with its pages suggestion
    and a target, then a weekly goal in pages is saved with that book and, the
    title left blank, with the suggested title.
39. **AC-GOL-039:** Given any chosen tasks, then every suggestion MUST be
    accepted for every one of them.
40. **AC-GOL-040:** Given an English course and a walk, then both stay chosen,
    the measures in common are named, and the walk is said to lack Duration for
    tracked time; when the walk is removed, then tracked time is chosen again.
41. **AC-GOL-041:** Given a draft, a failed save or a task created inside the
    editor, then drafts, the discard question, retry and nested creation MUST
    work as for any goal.
42. **AC-GOL-042:** Given 320 px with enlarged text and wide windows, in both
    languages and themes, with keyboard and screen reader, then the editor MUST
    be usable without overflow.
43. **AC-GOL-043:** Given a weekly goal over every Book task, when a book is
    created and logged afterwards, then it counts without being linked, and a
    task of another type does not.
44. **AC-GOL-044:** Given a goal and an indicator of the same type, measure and
    week, for every measure, then both show the same value.
45. **AC-GOL-045:** Given activity counted by a goal over a type and by another
    goal, then the total counts it once and shows the overlap note.
46. **AC-GOL-046:** Given a goal over a type that no longer exists, then it has
    no reading, says so, keeps its definition, and the other goals are shown.
47. **AC-GOL-047:** Given a new goal, when every task of a type is chosen, then
    the type, measure and field can be saved without any task, and switching
    back restores the chosen tasks.
48. **AC-GOL-048:** Given a task counted through its type, then its details
    list the goal, say so, and offer no unlinking or linking by hand.

49. **AC-GOL-049:** Given a weekly limit of 5 h, when 3 h are logged, then the
    goal is in progress with 2 h left; when 6 h are logged, then it is in
    progress with 1 h above the limit; at exactly 5 h it is at the limit.
50. **AC-GOL-050:** Given a weekly limit of 5 h, a closed week with 5 h MUST
    be met, one with 5 h 1 min MUST be not met, and one without activity MUST
    be met.
51. **AC-GOL-051:** Given a limit and a week fully covered by a break, then
    the week shows break and does not count for consistency.
52. **AC-GOL-052:** Given a new goal, when at most is chosen for a measure that
    accepts it, then the summary and suggested title say at most and the goal
    is saved as a limit; when the measure changes to completion rate, then at
    least is chosen again.
53. **AC-GOL-053:** Given a limit goal, then cards, rows, details, target
    history, period history, task details, and One goal say it is a limit and
    show no percentage, pace, or expected progress.

54. **AC-GOL-054:** Given readings of 80 and then 79, then a latest goal shows
    79 and a best goal of at most shows 79.
55. **AC-GOL-055:** Given loads of 50 and then 45, then latest shows 45, best of
    at least shows 50, and neither shows 95.
56. **AC-GOL-056:** Given a goal of at most 78 kg, then a reading of 78 MUST be
    met and one of 79 MUST NOT.
57. **AC-GOL-057:** Given a period without readings, then it MUST show no
    reading, no zero, and no closed result.
58. **AC-GOL-058:** Given a new goal with one task that has a number, then Reach
    a level can be chosen and saved with its number, reading, direction, and a
    decimal target; with two tasks, a task without numbers, or a task type, it
    MUST NOT be offered.
59. **AC-GOL-059:** Given a level goal, then cards, rows, details, histories,
    task details, and One goal show the reading and the target without
    percentage, bar, ring, or pace.

60. **AC-GOL-060:** Given a yearly goal of 12 finished books and two books
    finished in the year, with any number of logs and completed days, then it
    MUST show 2 of 12.
61. **AC-GOL-061:** Given a task finished on 31 December, then it MUST count in
    that year; one finished on a Saturday MUST count in that week.
62. **AC-GOL-062:** Given a counted task, when it is reopened, then the count
    MUST drop; when it is finished again, then it MUST count on the new day.
63. **AC-GOL-063:** Given a task finished outside the goal's span or during a
    break, then it MUST NOT count; given two goals counting one finished task,
    then their total MUST count it once.
64. **AC-GOL-064:** Given details of a finished tasks goal, then the tasks
    finished in the current period MUST be listed newest first with their day
    and open on selection, with no list when there are none.
65. **AC-GOL-065:** Given a new goal, then Finished tasks MUST be offered for
    any task or type, without a choice of at most, with its explanation, and a
    target of 12 a year MUST suggest "Finish 12 tasks a year".

## Out of scope

Insights/analytics dashboard, forecasts, rolling averages, period comparison,
objectives, life areas, milestones, reviews, goal sources by tag,
minimum/standard/stretch targets, daily goals, export, notifications about
goals, per-participant attribution, and time-zone storage. _(The dashboard and the
comparison with a previous period are now specified in
[FEATURE 12](../FEATURE%2012%20-%20indicators/spec.md).)_

## New tasks in goal creation (#28)

A new goal MUST allow one or more tasks to be drafted using the task editor, including when no tasks exist. Use the goal start date initially. Automatically select compatible drafts and show normal compatibility guidance for other tasks. Clearly identify unsaved drafts. Only selected drafts MUST persist, atomically with the goal, its targets and links. Dismissing either form MUST leave no orphan tasks. A failed save MUST preserve drafts for retry and publish no activity changes. Existing goal editing and selecting existing tasks MUST continue to work.

Goal loading uses calm content-shaped placeholders, with one accessible loading label. Refreshing keeps existing goal content visible with a quiet thread. Determinate goal progress remains visible as progress.
