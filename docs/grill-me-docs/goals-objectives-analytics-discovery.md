# Goals, Objectives, Analytics, and Personal Performance — Discovery

Status: **Draft analysis, 2026-12-04.** No product decisions in this document
are approved. It is the input for a grilling session, then for
`/spec-writer`. Nothing here authorizes implementation.

Base examined: the work of `feature/1-navigation-and-shared-agent-skills`
(focus sessions, migration 0009, interface redesign), since merged to `main`
as `1c339fc` (PR #24).

---

## 1. Assessment of the current implementation

The vision fits the product. Most of the hard groundwork already exists, but
it is **task-scoped**: every measurement, summary, and target is computed for
one task at a time. There is no cross-task query, no period concept, and no
goal entity.

| Area | What exists (verified in code) | Fit |
| --- | --- | --- |
| Activity logs | `task_activity_logs(id, task_id, occurrence_id?, recorded_at, revision, payload JSON)`; payload embeds the log's full `TaskType` snapshot and values (`tracking_codec.dart`). Create/edit/delete with revision checks. | Good source of truth. Historical interpretation is already immutable. |
| Duration | Field kind `duration`, built-in field id `duration`, unit `seconds`, stored as a **double** in the payload. Single app-wide timer; stop → draft → explicit save. | Usable. Seconds as double, not integer. |
| Session time | One instant `recorded_at` (UTC). Defaults to **when the log editor opened** (≈ session end for timer flows); user may backdate. **No start time is stored.** | Limits boundary allocation (see §7). |
| Occurrences | `task_occurrences` with `scheduled_date`, `effective_date`, `completed`, `completed_at_utc`, soft delete. Materialized lazily (`ensureOccurrences`); `task_schedule_history` keeps effective-dated rules. | Supports completion-count goals. |
| Log ↔ occurrence link | Column exists, but the UI **never sets it for new logs** (`log_editor_model.dart` passes `original?.occurrenceId`). | Cannot be relied on. |
| Per-task metrics | `tracking_metrics.dart`: total/latest/average/highest, book page deltas from baselines, distinct episodes/units, workout reps and max weight, checklist counts. Pure, tested. | Reuse directly as the per-source measurement engine. |
| Per-task target | `TrackingSetup.mainMetric`, `target`, `finishDate`; `trackingProgress` + `suggestedDailyPace` (CF16). | **Overlaps with Goals** (see §7, D3). |
| Task lifecycle | Finish/reopen via `TrackingSetup.closures` (JSON in `tasks.tracking_setup`). No task deletion is exposed; logs `ON DELETE CASCADE` from tasks. | "Books finished" is derivable from closures. |
| Type identity | Stable built-in UUIDs; built-in field ids are semantic (`duration`, `currentPage`). Built-in behavior is selected partly by `icon == 'book'` etc. | Good identities; icon-based dispatch is fragile. |
| Focus sessions | Singleton `focus_session`; no history. Spec: "automatically recording focused time" out of scope. | Pomodoro time is invisible to analytics. |
| Week start | Calendar hard-codes Sunday-first (`weekday % 7`). No preference in `LocalProfile`. | Needs a decision before weekly goals. |
| Time zone | Dates are local `LocalDate`; log instants are UTC, bucketed by the device's current zone. No zone stored. | Acceptable; must be documented. |
| Navigation | `AppDestination`: Today, People, Calendar, Profile (bottom bar / rail). Drawer: Task types, Finished tasks. **There is no Tasks list screen.** | Room for one more destination at most. |
| Charts | `MetricChart` (CustomPaint, Semantics label). No chart dependency. | Extend; no new dependency needed for MVP. |
| Localization | Hand-written per-feature string classes (`TrackingStrings.of(context)`), en-US + pt-BR. | Follow the same pattern. |
| Persistence | One SQLite file; each repository has its own database service/worker; migrations 0001–0009. | New tables via migration 0010+. |

### Spec/implementation divergences found

1. REQ-CFL-013 says logs "may optionally reference the occurrence"; the
   implementation never populates that link for new logs.
2. Built-in tracking semantics are dispatched by icon name, not type id.
3. Duration is a floating-point second count, while the brief prefers integer
   units. Fine to keep; aggregate and round at the boundary.
4. Feature 8 lists "cross-task dashboards" as out of scope — consistent; this
   initiative is the follow-up.

---

## 2. Reuse map

| Need | Reuse | Change needed |
| --- | --- | --- |
| Recorded activity | `ActivityLog`, `task_activity_logs` | Add a range query across tasks; index on `recorded_at`. |
| Per-source measurement | `trackingMetrics`, `MetricSummary`, `orderedTrackingLogs` | Filter by period; expose per-log contributions instead of whole-history only. |
| Required pace | `suggestedDailyPace` | Generalize to "eligible periods/days remaining". |
| Completion counts | `task_occurrences.completed`, `completed_at_utc` | Read-only range query. |
| Finished outcomes | `TrackingSetup.closures` | Read finish dates per task. |
| Dates/ranges | `LocalDate`, `LocalDateRange` | Add `GoalPeriod` (week/month/quarter/year boundaries). |
| Identity | UUIDv7 generator, revision columns, conflict pattern | Same for goals. |
| UI | `ActivityCard`, `SectionHeader`, `ScreenTitleBar`, `ApplicationShell`, Home rhythm ring, `MetricChart`, tracking forms | Add Goals/Progress views; task detail "Contributes to" section. |
| Composition | Riverpod providers in `app/dependencies/` | New `goal_dependencies.dart`. |

---

## 3. Gap analysis (genuinely missing)

1. **Goal entity** with measure, sources, period, target revisions, breaks,
   lifecycle — none exists.
2. **Period engine**: calendar week/month/quarter/year boundaries with a week
   start, eligible-period computation, breaks.
3. **Cross-task read model**: logs and completions by date range across tasks.
4. **Goal progress calculations**: per-period actual vs. target, met/exceeded,
   expected progress, required pace, consistency, simple forecast.
5. **Analytics view**: period selector, KPIs, goal performance table, time
   allocation.
6. **Navigation slot** for goals/analytics.
7. Later: objectives, life areas, milestones, reviews, target levels.

Not gaps (already covered, do not rebuild): logging, timers, custom fields,
numeric summaries, book/episode semantics, per-task charts, finish/reopen.

---

## 4. Proposed domain model

```text
Task (existing) ──< ActivityLog (existing, carries TaskType snapshot)
  │                     ▲
  └──< Occurrence        │ read-only derivation, never copied
         (existing)      │
                    GoalSource (task id | task type id) ──> Goal
                                                          │
                     GoalTargetRevision (effective from) ─┤
                     GoalBreak (from, until)             ─┤
                     Milestone (later)                   ─┤
LifeArea (later) <── Objective (later) >── ObjectiveGoal ─┘
Review (later) ── snapshot of computed summaries + reflections
```

### Goal (Phase 1)

| Attribute | Notes |
| --- | --- |
| `GoalId` | UUIDv7. |
| Title, description | Same bounds as task title/notes. |
| `GoalMeasure` | Sealed set, see below. |
| Sources | Explicit task ids, or a task type id. Dynamic tag filters deferred. |
| Cadence | `recurring(week \| month \| quarter \| year)` or `fixed(start, end?)`. Daily goals: see D7. |
| Start date | First eligible period starts on or after it. |
| Target revisions | `(effectiveFrom: period start, value)`; at least one. |
| Breaks | Date ranges where the goal does not apply. |
| Lifecycle (stored) | `active`, `paused`, `archived`; plus explicit `achieved` for milestone/fixed goals. |
| Revision | Optimistic concurrency, as elsewhere. |

### GoalMeasure (the distinctions the brief demands)

| Measure | Definition | Source data |
| --- | --- | --- |
| `trackedTime` | Sum of `duration`-kind log values | Logs |
| `sessions` | Count of logs | Logs |
| `activeDays` | Distinct local dates with ≥1 log | Logs |
| `completedOccurrences` | Completed, non-deleted occurrences whose effective date is in the period | Occurrences |
| `fieldMetric(fieldId, aggregation)` | A numeric/derived metric from `trackingMetrics` (pages read, distinct episodes, reps, custom number) with total/latest/highest/average | Logs |
| `finishedTasks` | Tasks whose finish closure starts in the period (e.g. "12 books") | Task lifecycle |
| `milestone` | Explicitly marked done with a date | Goal itself |

"Manual measurement" (an assessment score) is modeled as a task with a custom
number field and `latest` aggregation — **no parallel logging system**.

### Computed (never stored) values

`PeriodResult(period, target?, actual, state: upcoming | inProgress | met |
exceeded | notMet | excluded)`, `GoalProgress` (current period, history,
expected-to-date, required pace, forecast, consistency). Pure domain functions,
like `tracking_metrics.dart`.

### Later entities

- **LifeArea**: id, name, order, archived. User-created; optional seed list.
- **Objective**: id, title, description, life area?, start, target date,
  status, completion note; links to goals and milestones. Progress =
  linked-goal summaries, **never** an averaged score.
- **Milestone**: id, owner (goal or objective), title, due?, achievedOn?.
- **Review**: id, period, created at, a frozen snapshot of computed summaries,
  and reflection answers. Never mutates goals.
- Goal **purpose** (`effort` / `outcome`) as a single attribute — covers
  leading/lagging without new vocabulary.

---

## 5. Navigation and UX proposal

Current: Today · Calendar · People · Profile (+ drawer). Nine destinations is
not viable on mobile.

**Proposal:** add one destination, **Progress**, and move Profile out of the
bottom bar (it is already reachable from the avatar in the title bar and the
drawer identity).

```text
Bottom bar: Today · Calendar · Progress · People
Progress:   [Goals] [Insights]   (Objectives and Reviews become tabs/sections later)
Drawer:     identity · destinations · Task types · Finished tasks · Life areas (later) · Profile
```

Contextual access:

- Task details: a "Contributes to" card listing goals and this period's share.
- Goal details: contributing tasks, period history, required pace, logs list
  that opens each task's history.
- Today: one compact "This week" card (goals met / in progress), no red states.
- Insights rows open the goal or task they summarize.

Tone: "in progress", "met", "ahead", "needs attention" — never "failed".

---

## 6. Incremental roadmap

Feature numbers continue from FEATURE 8 (the interface-redesign spec was removed before merge).

| # | Feature | Scope | Depends on |
| --- | --- | --- | --- |
| 9 | **Goals and targets** (MVP) | Goal CRUD; measures `trackedTime`, `sessions`, `activeDays`, `completedOccurrences`, `fieldMetric(total)`; explicit task sources; weekly/monthly/quarterly/yearly and fixed goals; target revisions; breaks; pause/archive; Goals list with the weekly "spreadsheet" table and total row; goal detail with period history and required pace; task detail "Contributes to"; week-start preference; Progress destination. | Week start decision |
| 10 | **Insights** | Period selector (all §6.1 ranges), KPIs (actual time, sessions, goals met, capped fulfillment, consistency), goal performance table, time allocation by task, planned-vs-actual and cumulative charts with text equivalents, period comparison, simple forecast. | 9 |
| 11 | **Objectives and life areas** | Objectives, life areas, milestones, goal purpose (effort/outcome), `finishedTasks` and `milestone` measures, type-based sources. | 9 |
| 12 | **Periodic reviews** | Review prompts, frozen summaries, history. | 10, 11 |
| 13 | **Advanced planning** | Target levels, rolling averages, tag filters, capacity hints, export, richer forecasting. | 10 |

The **smallest useful slice** that replaces the spreadsheet is Feature 9
alone: seven weekly time goals with a total row and an annual 828 h goal with
expected progress and required pace.

---

## 7. Risks, edge cases, and decisions to resolve

### Decisions (to grill before any spec)

| ID | Question | Recommendation |
| --- | --- | --- |
| D1 | What does "Planned Time" mean? Schedules give a duration only for timed occurrences; most tasks are untimed. | Planned time = **applicable goal targets**, not schedules. Time windows are not plans of effort. |
| D2 | How are overlapping goals totalled (weekly English + general learning)? | Actual totals are always the **deduplicated union of logs**. A total row is shown only for goals with disjoint sources and the same period; otherwise it is hidden with a note. |
| D3 | Feature 8's per-task target/finish date vs. Goals. | Keep it as the task's "progress toward a finite thing" (book pages). Goals do not replace or migrate it; a later goal may reference a task's main metric. |
| D4 | Which day starts the week? | Add a Profile preference (Sunday/Monday), default from locale; Calendar follows it. |
| D5 | What instant represents a session? Only `recorded_at` exists, defaulting to save time. | A session belongs entirely to the local date of `recorded_at`. No splitting across midnight or periods. Optionally store the timer start later (new data, not inferred). |
| D6 | Should focus intervals count as tracked time? | Not automatically (current spec excludes it). Offer "Record progress" prefilled with completed focus minutes — still one explicit log. |
| D7 | Daily goals? | Support as a recurring period, but present them on Today only; consistency for daily goals uses active days. |
| D8 | Mid-period target change. | A revision takes effect from the **start of the period containing its effective date** (the current period re-evaluates; past periods never). Lowering a target cannot change closed periods. |
| D9 | Breaks: whole periods or partial? | Recurring goals: a period fully covered is `excluded`; a partially covered period keeps its target unless the user chooses to exclude it. Fixed goals: breaks remove eligible days from expected progress. |
| D10 | Expected progress shape for annual/fixed goals. | Linear over eligible days (breaks removed). Not uniform-daily per weekday. Alternative curves deferred. |
| D11 | Forecast rule. | Run-rate over elapsed eligible days; hidden until ≥ 14 eligible days or ≥ 2 closed periods; always labeled as an estimate. |
| D12 | Missing data vs. zero. | The app cannot distinguish them; an eligible closed period with no logs is `notMet` with actual 0. Breaks are the explicit way to say "not applicable", including retroactively, and are visible. |
| D13 | General tasks have no duration field (REQ-CFL-001). Time goals cannot measure them. | Keep REQ-CFL-001; goal source picker explains that a task needs a type with Duration. |
| D14 | "Complete 12 books": new book tasks are created after the goal. | Type-based sources (`Book` type id), evaluated with the **log's type snapshot / task's type at finish**, so history is stable. Defer tag filters because tags are not snapshotted. |
| D15 | Shared tasks. | Goals belong to the local profile; logs on shared tasks count fully (CF18: no per-participant attribution). |
| D16 | Draft status, target levels, universal score. | Drop Draft. Defer target levels to F13. Never add a composite life score. |
| D17 | Navigation. | Progress destination replacing Profile in the bottom bar (see §5). |

### Technical risks and edge cases

- **Time zone travel**: logs are re-bucketed by the current zone; occurrences
  keep wall dates. Document; do not store zones in the MVP.
- **DST and leap years**: period boundaries are `LocalDate` arithmetic, never
  fixed-length durations; tests for Feb 29 and DST weeks.
- **Backdated, edited, deleted logs**: progress is derived on read, so changes
  apply immediately; closed periods may change (they reflect data, not targets).
- **Type change on a task**: `trackedTime` survives (any duration-kind field in
  each log snapshot); `fieldMetric` goals bound to a field id stop receiving
  new values → the goal shows "source field no longer recorded".
- **Task finished/reopened**: tasks stay valid sources; history remains.
- **Task deletion** is not exposed today; if introduced, logs cascade away and
  goal history would silently shrink — must be specified then.
- **Performance**: every log payload embeds the type JSON; scanning a year of
  logs decodes all of them. Fine at personal scale; add a `recorded_at` index
  and consider `json_extract` for duration sums only if measured slow.
- **Repository boundaries**: repositories must not depend on each other. Use a
  read-only `ProgressRepository` over a `ProgressDatabase` service that queries
  logs, occurrences, and goals together, plus a `GoalRepository` for writes.
- **Zero/absent targets**: completion percentage is undefined, never 0 % or ∞.
- **Over-achievement**: individual percentages may exceed 100 %; aggregate
  fulfillment uses `sum(min(actual, target)) / sum(target)` for same-unit goals
  only; mixed units are never summed — show "goals met: n of m".

---

## 8. MVP recommendation

Feature 9 as described in §6, with these explicit boundaries:

- In: time, sessions, active days, completed occurrences, numeric field total;
  explicit task sources; week/month/quarter/year and fixed periods; target
  revisions; breaks; pause/archive; Goals list with weekly total row; goal
  detail with history, expected progress, required pace; task "Contributes to";
  week-start preference; Progress destination with the Goals tab only.
- Out: Insights tab, forecasts, objectives, life areas, milestones, reviews,
  type/tag sources, target levels, export.

---

## 9. Specification strategy

1. **Grill** D1–D17 (grilling skill) and record answers in this file's
   successor, `goals-and-progress-decisions.md`, as Feature 8 did with its
   interview. Unanswered items stay assumptions.
2. **Feature 9 spec** (`docs/spec/features/FEATURE 9 - goals and targets/`)
   via `/spec-writer`, prefix `REQ-GOL-`. Approval gate before `plan.md`, and
   again before `tasks.md`.
3. Add a short **metric definitions** section to the F9 spec (and later F10)
   so every number has one written formula.
4. Specs for F10–F13 are written only when their predecessor is delivered.
5. Optionally create a GitHub issue per feature so branches and commits carry
   an issue number (conventions.md requires one when known). Not done yet.

## Assumptions made in this analysis

- The user is the only measured person; companions do not get goals.
- Personal scale: thousands, not millions, of logs.
- No new chart or date dependency is necessary for the MVP.
- The focus-session and redesign work is merged to `main` (PR #24, `1c339fc`).
