# Goals and Progress — Interview Decisions

Grilling of [the discovery analysis](goals-objectives-analytics-discovery.md),
started 2026-12-04. Answers below are the user's reviewed decisions. Open
items are not decisions.

## Round 1

| ID | Decision |
| --- | --- |
| G01 | Feature 9 "Goals and targets" scope accepted: goals with tracked time, sessions, active days, completed occurrences, or numeric field total; explicitly linked tasks; weekly/monthly/quarterly/yearly and fixed periods; target revisions; breaks; pause/archive; Goals list with weekly total row; goal details with history and required pace; task "Contributes to". Insights, forecasts, objectives, life areas, milestones, reviews, and type/tag sources come later. |
| G02 | Planned time is the sum of applicable goal targets, never scheduled time windows. |
| G03 | Feature 8's per-task target, finish date, and pace stay as they are, separate from goals. A goal may reference it. Linking a task to a goal expands the goal with that task. |
| G06 | Compact bottom bar becomes Today · Calendar · Progress (People and Profile are already only in the drawer and wide rail). |
| G07 | Goals belong to the local profile; all logs on shared tasks count fully. |
| G09 | Focus (Pomodoro) time MUST count toward goals. How it is recorded is open (round 2). |
| G10 | General tasks keep no duration field; the goal task picker explains that time goals need a type with Duration. |

## Round 2

| ID | Decision |
| --- | --- |
| G04 | Weeks are always Sunday–Saturday, for the Calendar and goals alike. No preference. |
| G05 | A session that crosses midnight (or a period boundary) MUST count each part on the day it happened. Logs need persisted time data to support this; details open (round 3). |
| G08 | No minimum/standard/stretch target levels now; one target per goal. Deferred to advanced planning. |
| G11 | Linking a task counts its logs retroactively, but only inside the goal's own date span and periods (task logged April–July, goal June–July → only June–July counts). |
| G12 | Focus time is saved as a regular activity log (Duration) on the task. |
| G13 | One log per focus session; only focus time counts (1 h focus + 30 min pause + 1 h focus = 2 h). |
| G14 | Record progress during focus edits the same focus log. Stopping focus or leaving the screen MUST leave the focus time already stored in the log. |
| G15 | Focus still works on tasks without Duration; it saves no log and shows advice that it will not count toward goals. |

## Round 3

| ID | Decision |
| --- | --- |
| G16 | All database migrations are consolidated into a single migration file that also contains the new log time data. Details open (round 4). |
| G17 | Logs store a list of time segments (start, end). Each segment's minutes count on the day/period in which they occurred: a 50-minute session 23:50–00:40 gives 10 minutes to the first day and 40 to the second. |
| G18 | Manual entry asks for the start date/time and an optional finish time. |
| G19 | There are no pre-existing logs to preserve; no legacy-log rule is needed. |
| G20 | Correcting a timed duration keeps the segments and spreads the corrected total across them proportionally. |
| G21 | The focus log is created or updated whenever a focus interval stops running (pause, finish, skip, end, leaving the screen, app closing — written on reopen). No log before the first focus minute runs. |
| G22 | A target revision applies from the start of the period containing it; closed periods never change. |
| G23 | Breaks: a recurring-goal period fully covered by a break is shown as a break and excluded from consistency; a partly covered period keeps its full target unless the user excludes it; break days are removed from fixed/annual expected pace. |
| G24 | A closed, non-break period without logs is "not met" with 0; breaks (addable retroactively, visibly) are the only way to mark a period not applicable. The current period is always "in progress". |
| G25 | Expected progress for fixed/annual goals is linear over eligible (non-break) days. |
| G26 | No daily goals in Feature 9. |

## Round 4

| ID | Decision |
| --- | --- |
| G27 | Migration consolidation is a separate preliminary change: one baseline migration (including log time segments), upgrade tests replaced by fresh-schema tests, and upgrade acceptance criteria removed from the Tasks, People, Profile, and Custom fields specs. ~~Goals adds its own migrations on top.~~ Revised 2026-12-05: there is only one migration and one database version; goal tables are part of the baseline. |
| G28 | Databases already at version 9 are removed manually (uninstall/clear data); no automatic reset code. |
| G29 | The baseline does not seed example calendar entries; a new install starts empty. |
| G30 | Manual entry with start and finish: duration defaults to finish − start and may be lowered (spread proportionally per G20); a duration longer than the span is rejected. Without a finish, start + duration form one continuous segment. |
| G31 | Measure attribution: tracked time splits by day; a session counts once in the period where it started; a day is active if any minute or log falls on it; numeric values count in the period where the session started. |
| G32 | Completed occurrences count on their effective date. |
| G33 | Numeric goals pick one metric per linked task; all must share the same unit text; units are never converted. |
| G34 | Linking a task satisfies G03 for Feature 9; no "task target progress" measure yet. |
| G35 | Stored goal states: active, paused (an open-ended break until resumed), archived (read-only, hidden, history kept). Met/exceeded/in progress/not met/break are always calculated. Reaching a target never changes the goal's state or its tasks. |
| G36 | Fixed goals without an end date show only progress toward the target, with no expected or required pace. |
| G37 | Today gets one calm "This week" goals card that opens Progress; goals behind are shown neutrally. |

## Not interviewed (carry into the spec as assumptions)

The user ended the interview after round 4. These remain open and MUST appear
as `[ASSUMPTION: ...]` items in the Feature 9 spec:

1. Totals row: shown only for goals sharing the same period with no linked
   task in common; otherwise hidden with a note (prevents double counting).
2. Required pace: remaining target divided by remaining eligible days, for
   the current period of a recurring goal and for fixed goals with an end date
   (annual goals also show it per week). No pace once the target is met, after
   the end date, or for goals without an end date (G36).
3. Completion percentage may exceed 100 %; it is not shown when a target is
   zero or missing.
4. Type- and tag-based goal sources are deferred to Objectives (Feature 11).
