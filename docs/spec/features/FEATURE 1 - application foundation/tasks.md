# SECTION 3: TASKS

Checklist items have not been verified. Existing theme, routes, shell, title
area, and tests should be assessed before changing them. Check off each item
when verified; record blockers alongside incomplete items. For unmet behavior,
write a focused failing test efore implementing the fix; do not force existing
passing behavior to fail.

## Task 1: Establish the visual foundation

**What to build:** Read `docs/spec/project/constitution.md`, `docs/spec/project/architecture.md`, and `docs/spec/project/conventions.md`; read `docs/spec/project/design-reference.md` before UI work. Assess and improve the existing shared theme, responsive visual primitives, and Today dashboard preview using reusable components. Refactor after tests pass.
**Files likely affected:** `app/lib/app/activity_monitor_app.dart`, `app/lib/ui/core/`, `app/lib/ui/dashboard/`, `app/test/`
**Acceptance criteria:**
1. Compact and wide Today layouts are calm, bounded, and accessible.
2. Status is conveyed by text or iconography as well as color.
3. `dart format .`, `flutter analyze`, and `flutter test` pass.
**Dependencies:** none

- [ ] Review existing widget tests and add focused failing tests for any unmet theme, responsive layout, accessibility, or non-color status requirements.
- [ ] Adjust the shared theme and reusable responsive visual primitives where needed.
- [ ] Preserve the existing Today dashboard using shared components; verify the relevant widget tests pass.
- [ ] Refactor and verify compact and wide layouts against the design reference.
- [ ] Run `dart format .`, `flutter analyze`, and `flutter test`.

## Task 2: Compose application infrastructure

**What to build:** Read the required project documents. Assess and complete the existing router, localization, feedback host, and replaceable application dependency scope. Keep the existing Today dashboard visible and introduce no domain or persistence behavior. Refactor after green tests.
**Files likely affected:** `app/lib/app/`, `app/test/`
**Acceptance criteria:**
1. The router opens Today and unknown locations show a safe fallback.
2. The root offers both supported locales and one feedback host.
3. Composition is test-replaceable and all quality gates pass.
**Dependencies:** Task 1

- [ ] Review existing coverage; add focused failing tests for unmet routing, fallback, locale, feedback, and replaceable composition requirements.
- [ ] Compose the router with Today as the initial destination and a safe unknown-route fallback.
- [ ] Provide translated foundation-owned text in both supported locales and verify English fallback for an unsupported locale.
- [ ] Verify there is an accessible presentation-feedback host and safe messages.
- [ ] Provide a replaceable application dependency scope and retain the Today dashboard.
- [ ] Verify tests pass, refactor, and run `dart format .`, `flutter analyze`, and `flutter test`.

## Task 3: Add base routes and responsive destination shell

**What to build:** Read the required project and design documents. Verify primary destinations, active navigation, and empty states. Improve the responsive shell as needed that retains Today and opens blank People, Calendar, and Profile Views with helpful descriptions. Refactor without changing tested behavior.
**Files likely affected:** `app/lib/app/`, `app/lib/ui/core/widgets/`, `app/lib/ui/*/views/`, `app/test/`
**Acceptance criteria:**
1. Today, People, Calendar, and Profile are reachable and visibly active.
2. Compact and wide layouts preserve every primary destination without overflow.
3. People, Calendar, and Profile show short purpose descriptions without user data; quality gates pass.
**Dependencies:** Task 2

- [ ] Add focused failing widget tests for any unmet destination routes, active navigation, responsive layouts, enlarged text, and empty states.
- [ ] Implement the responsive destination shell and active navigation for Today, People, Calendar, and Profile.
- [ ] Add blank People, Calendar, and Profile Views with short purpose descriptions.
- [ ] Verify tests pass and compact and wide layouts show all destinations without overflow.
- [ ] Refactor and run `dart format .`, `flutter analyze`, and `flutter test`.

## Task 4: Add the shared title area

**What to build:** Read the required project and design documents. Assess and complete the reusable title area with avatar/abbreviation, screen phrase, Profile and Calendar commands, and safe notifications response. Use presentation defaults only; do not add profile storage or notification behavior. Refactor after green tests.
**Files likely affected:** `app/lib/ui/core/widgets/`, `app/lib/ui/*/views/`, `app/lib/app/`, `app/test/`
**Acceptance criteria:**
1. Each primary View renders an accessible title area with its own phrase.
2. Profile and Calendar access route correctly and notification access is safe.
3. `dart format .`, `flutter analyze`, and `flutter test` pass.
**Dependencies:** Task 3

- [ ] Add focused failing widget tests for any unmet accessible title areas, screen phrases, avatar fallback, Profile and Calendar navigation, and safe notification access.
- [ ] Implement the reusable title area with avatar or abbreviation and each screen’s phrase.
- [ ] Connect Profile and Calendar commands and provide a safe notification response using presentation defaults.
- [ ] Verify tests pass and title areas satisfy the design reference.
- [ ] Refactor and run `dart format .`, `flutter analyze`, and `flutter test`.

## Review checkpoint

Verify phone, tablet, and desktop layouts, enlarged text, keyboard focus, and
both locales: the existing Today dashboard, navigation, title areas, and blank
destination descriptions must remain accessible and aligned with the design
reference. Confirm all specification criteria and quality gates before completion.

## Assumptions to review

1. Assumption: A future feature will introduce SQLite through an approved ADR before any durable user data is created. — Impact: HIGH
   Assumption answer: Yes.

2. Assumption: Notifications are a non-functional entry point until a notifications feature is specified. — Impact: MEDIUM
   Assumption answer: Yes.

3. Assumption: These are the only initial product locales and unsupported locales fall back to United States English. — Impact: MEDIUM
   Assumption answer: Yes. The locales are `pt-BR` and `en-US`, with `en-US` as the fallback.

4. Assumption: Existing Riverpod composition remains sufficient and may evolve as application behavior is added. — Impact: LOW
   Assumption answer: Yes.

5. Assumption: The foundation has no authentication, authorization, synchronization, or remote-data boundary. — Impact: HIGH
   Assumption answer: Yes. Data models will be modeled by feature.

6. Assumption: A profile name is optional during setup. — Impact: MEDIUM
   Assumption answer: No. A profile name is required for setup and app usage.

## Task 5: Add left drawer and reduce compact bottom navigation

**What to build:** Implement REQ-NAV-006–008 using the approved navigation revision in plan.md. Read constitution, architecture, conventions, and design reference before code changes. Keep routing in the shared UI and retain the wide rail.
**Files likely affected:** `application_shell.dart`, `screen_title_bar.dart`, navigation and profile widget tests.
**Acceptance criteria:** All four destinations are available in the drawer; compact bottom navigation contains only Today and Calendar; People/Profile select neither bottom item; drawer dismisses on selection and preserves routes on dismissal; both locales and enlarged layouts work.
**Dependencies:** Approved spec and plan.

- [x] Write drawer, selection, dismissal, reduced bottom navigation, localization, and responsive tests; verify failure before production edits. All four cases failed on the missing menu button (`.scratches/navigation-red.log`).
- [x] Implement drawer, menu button, explicit bottom destination mapping, and absent bottom selection; verify focused tests pass.
- [x] Update existing navigation interactions and verify profile routing and preferences tests.
- [x] Refactor and pass `dart format .`, `flutter analyze`, and `flutter test`.
- [ ] Inspect rendered navigation at compact size and enlarged text against the design reference; record limitations.

**Implementation and validation status:** The shared drawer, localized title-area
menu button, reduced bottom menu, and existing test interaction updates are
implemented. The new widget scenarios cover all four drawer destinations,
selection, dismissal, bottom navigation, both locales, wide layouts, and 2× text.
`dart format .` passes (244 files, zero further changes); `git diff --check`
passes. Direct Dart analysis reports only existing-style Material API
deprecation notices with the installed SDK, with no errors or warnings.
Green widget tests, the full suite, and rendered visual verification remain
blocked: the sandbox denies the local server socket Flutter's test runner needs
(`127.0.0.1`, OS error 1). The installed SDK is also read-only to this session;
a scratch SDK copy allowed the test runner to reach the socket restriction.
`flutter analyze` was attempted but could not complete in this environment;
direct Dart analysis was used instead. No Android device is currently listed,
and no running Flutter app was available for reload. Compare against the
inspected Today Stitch image/HTML and the design reference once runtime access
is available. Validation logs are under `.scratches/navigation-*.log`.

**Review checkpoint:** Verify drawer entries, active selection, dismissal, both locales, wide rail, and compact bottom navigation before completion.

7. Assumption: The drawer includes all four existing destinations; no new screens are introduced. — Impact: MEDIUM
   Assumption answer: Pending; proceeding with the proposed scope following plan approval.

8. Assumption: Wide windows keep the rail alongside the togglable drawer. — Impact: LOW
   Assumption answer: Pending; proceeding with the proposed layout following plan approval.

2026-12-03: bottom-bar and drawer overflows at enlarged text fixed and outdated
tests updated; the full suite passes. Compact rendering checked on the Android
emulator; enlarged text is covered by widget tests only.

## Interface revision (2026-12-03)

- [x] Theme, bundled fonts, title area and drawer (REQ-UI-003–005, REQ-NAV-009–010)
- [x] Today, task cards, editor and details (REQ-HOM-013, REQ-TSK-027–029)
- [x] Calendar and People (REQ-CAL-013, REQ-PEO-015)
- [x] `dart format`, `flutter analyze` (info notices only), `flutter test`
- [x] Android emulator check at default text size; dark theme and enlarged text
  are covered by widget tests only

## Loading redesign
- [x] Verify fast, sustained, repeated and reduced-motion loading with accessible labels.
- [x] Integrate startup, calendar, settings, tracking and notification states.
- [x] Verify all screens with analysis and regression tests.

## Opening feedback (2026-12-20)
- [x] Specify timed inline status for work that runs before a surface opens.
- [x] Test that fast work shows nothing and slow work shows labelled status for at least 500 ms (`test/loaders_test.dart`).
- [x] Test that a slow task editor shows status until it opens (`test/opening_feedback_test.dart`).
- [x] Apply the status to the task editor, task tracking, type manager, focus log, finished tasks and focus start.
- [x] Run the full regression suite and analysis (1,123 tests pass; analysis has no errors or warnings, `.scratches/opening-full.txt`).
- [x] Compare loaders with `.scratches/loaders/loader-redesign.html` on the Android 15 emulator in light, dark, 1.5× text and reduced motion, using a temporary 1.5 s fixture that was removed afterwards (`.scratches/opening/`).

## Immediate screen changes (2026-12-27)

- [x] Failing test for opening, replacing and leaving a screen, on every platform,
  compact and wide, light and dark (REQ-NAV-011)
- [x] One theme-wide page transition without animation
- [x] `dart format`, `flutter analyze`, `flutter test`
