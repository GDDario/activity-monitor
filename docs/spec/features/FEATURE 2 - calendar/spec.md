# SECTION 1: SPEC

## One-line purpose
Let users explore their scheduled activities by date, cadence, and participant.

## Users and use cases
- As a user, I want to navigate and select dates so that I can inspect my schedule.
- As a user, I want to filter entries so that I can focus on relevant commitments.

## Requirements
1. REQ-CAL-001: The calendar MUST initially open on the current local date, identify the selected date, offer Today, and show a seven-column month grid including adjacent dates. Once opened, selected date, mode and filters remain in-session across destination navigation and profile preference changes under FEATURE 6 REQ-PRO-010.
2. REQ-CAL-002: Month and week modes MUST preserve selection when switched; week mode MUST show the seven days containing selection. Previous and next MUST move by the active interval, keeping the day of month where possible and otherwise clamping it.
3. REQ-CAL-003: Selecting a date MUST select that date, including dates in an adjacent month. Weeks MUST begin Sunday in en-US and pt-BR.
4. REQ-CAL-004: The grid MUST indicate matching solo/habit, collaborative, and recurring entries with legible indicators and a localized, readable legend. Solo and collaborative indicators MUST use equally sized filled circular bullets in their respective colors; cadence MUST use a separate recurring icon. Indicators on the selected date MUST be slightly larger and separated from the date marker. Dates MUST expose the corresponding category names to assistive technology.
5. REQ-CAL-005: The calendar MUST offer All Tasks, Daily Habits, Weekly, One-Time, and available participant filters. One cadence and at most one participant may be selected; cadence and participant criteria combine with AND; All Tasks resets cadence and selecting an active participant clears it.
6. REQ-CAL-006: The calendar MUST show matching entries for the selected day in cards with their available title, cadence and participant names, and an informative empty or unavailable state; the unavailable state MUST offer a retry, and loading MUST wait for a short concurrent write instead of failing; counts MUST be derived from matching data. Task creation, task details and task actions are out of scope.
   _(Wide windows ([FEATURE
   11](../FEATURE%2011%20-%20desktop%20layout/spec.md)): day cells show titles
   and the selected day is listed in a pane beside the grid (REQ-DSK-012).)_
7. REQ-CAL-007: Date labels and controls MUST support en-US and pt-BR, accessible names and selected states, keyboard focus, compact and wide layouts, and increased text size. All seven date columns MUST fit without scrolling (#27). Keep at least 48 logical pixels of height. Date targets MUST be at least 48 wide where seven fit, and at least 44 at 320 pixels. Other controls retain 48 by 48 targets.
8. REQ-CAL-008: Entries and participant filters MUST come from durable local data when available; counts MUST reflect stored data. Initial example entries MUST be clearly identifiable as examples. _(The preceding example-entry sentence is superseded by [FEATURE 9](../FEATURE%209%20-%20goals%20and%20targets/spec.md) REQ-GOL-001–003.)_ Only explicitly stored occurrences are displayed; recurrence expansion and collaboration synchronization belong to later features.
9. REQ-CAL-009: Application startup MUST initialize local storage and apply pending schema migrations without requiring calendar navigation. A storage failure MUST NOT be treated as an empty calendar, and MUST NOT erase existing data.
10. REQ-CAL-010: A one-time initial seeder MUST create clearly labeled example calendar entries in the current local month, including an entry today, multiple cadences, and collaborative entries. Running the application again MUST NOT duplicate or regenerate these examples. _(Superseded by [FEATURE 9](../FEATURE%209%20-%20goals%20and%20targets/spec.md) REQ-GOL-001–003.)_
11. REQ-CAL-011: Migration history MUST record each applied migration and its batch. A migration and its injected seeder MUST run once together, and a failure MUST leave neither partial changes nor a successful history entry. Existing version-1 databases MUST retain their records while adopting migration history. _(The preceding version-1 adoption sentence is superseded by [FEATURE 9](../FEATURE%209%20-%20goals%20and%20targets/spec.md) REQ-GOL-001–003.)_
12. REQ-CAL-012: The selected-day agenda MUST show separate pending and done counts for entries matching the selected date, cadence and participant filters. Existing entries MUST be treated as pending when completion status is introduced. Counts MUST NOT be shown when storage is unavailable.

REQ-CAL-013 (revised 2026-12-03): Month/Week MUST sit directly under the title.
The floating action is the only create control. Collaborative markers MUST differ
from solo markers by shape as well as color.
_(Wide windows ([FEATURE 11](../FEATURE%2011%20-%20desktop%20layout/spec.md)):
Month/Week sits in the header with the period controls (REQ-DSK-012) and New
task is a labeled button there, not a floating action (REQ-DSK-003).)_

## Business rules
- A calendar entry belongs to one local date and one cadence: daily, weekly, or one-time. Recurring means daily or weekly.
- An entry is collaborative when it has participants; otherwise it is solo. Participant filtering matches assigned participants.
- Filtering applies to both indicators and selected-day entries. Empty data and unavailable storage are distinct.
- Each stored occurrence is pending or done. Completion actions remain out of scope.

## Edge cases
- Navigation across month/year boundaries, leap days and short months clamps the selected day where needed.
- Weeks can span months and years; adjacent dates are selectable.
- No matching entries shows an empty state; data failure shows an unavailable state without technical details.

## Acceptance criteria
Given the calendar first opens in a session, when it renders, then today is selected and the current month is shown. Returning within that session preserves the selected date, mode and filters under FEATURE 6 REQ-PRO-010.

Given a selected date, when the mode changes, then that date remains selected and visible.

Given January 31, when navigating to February, then the final February date is selected, including February 29 in leap years.

Given matching entries, when cadence and participant filters are selected, then only entries satisfying both are shown and represented in the grid.

Given no matching entries or unavailable data, when the calendar renders, then it displays the corresponding localized state without fabricated counts.

Given a fresh installation, when the application starts, then its local database is created and the current schema is applied before calendar data is read.

Given a database with an existing supported schema, when the application starts again, then pending migrations are applied without losing existing data.

Given a migration fails or the database schema is newer than supported, when the application starts, then existing data is preserved and calendar data is reported unavailable.

Given a new or existing version-1 database, when the initial seeder migration runs, then example entries for the current local month and migration history are stored without replacing existing records. _(Superseded by [FEATURE 9](../FEATURE%209%20-%20goals%20and%20targets/spec.md) REQ-GOL-001–003.)_

Given the seeder migration has completed, when the app starts again or the month changes, then the existing examples remain unchanged and no new examples are inserted. _(Superseded by [FEATURE 9](../FEATURE%209%20-%20goals%20and%20targets/spec.md) REQ-GOL-001–003.)_

Given either supported locale and a compact or wide viewport with enlarged text, when using the calendar, then essential labels, focus, selections and controls remain accessible.

Given pending and done entries on different dates and with different cadences or participants, when a date and filters are selected, then the pending and done counts include only matching entries on the selected date.

Given an existing entry without completion status, when the schema is upgraded, then the entry is preserved and counted as pending. _(Superseded by [FEATURE 9](../FEATURE%209%20-%20goals%20and%20targets/spec.md) REQ-GOL-001–003.)_

## Loading (#26)

The calendar MUST display localized progress above the grid using the shared loading delay and minimum display time and keep navigation available. Selecting days or weeks covered by the loaded range MUST reuse data. Moving outside coverage and explicit refreshes MUST request current data. Filtered indicators MUST reflect the same snapshot as the agenda without scanning the entire dataset for each date. Late results MUST NOT overwrite newer loads.
