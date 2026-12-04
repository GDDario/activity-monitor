# SECTION 2: PLAN

## Navigation revision: left drawer and reduced bottom menu

This revision implements `REQ-NAV-006` through `REQ-NAV-008` and takes
precedence over the original foundation plan below for navigation. Existing
feature-owned screens, profile data, and notifications retain their current
behavior; the historical foundation's preview restrictions do not redefine
those later features.

### Architecture and data impact

No architectural changes. Read the constitution, architecture, conventions,
and design reference listed below before implementation. Keep navigation in
the shared UI widgets; no ViewModel, Use Case, Repository, Service, schema
change, or dependency is needed for this presentation state.

### Implementation

- Add a Material navigation drawer to `ApplicationShell` using the existing
  `AppDestination` definitions and localized labels. Include Today, People,
  Calendar, and Profile, with a visible indication of the current destination.
- Add an accessible hamburger menu button at the start of `ScreenTitleBar`.
  Use the enclosing Scaffold to open its drawer, with English and Brazilian
  Portuguese labels. Preserve avatar, heading, calendar, and notification
  controls, adapting their layout where needed at narrow widths or enlarged
  text sizes.
- Close the drawer before navigating through the existing router. Selecting
  the current destination closes the drawer without changing the screen;
  standard drawer dismissal preserves the route.
- Restrict compact bottom navigation to Today and Calendar. Map those items
  explicitly to their destinations rather than using enum indexes. On People
  and Profile, show neither bottom item as selected. Use a bottom-navigation
  widget supporting an absent selection and the existing theme tokens.
- Retain the current wide-layout breakpoint, constrained content, and rail;
  expose the same drawer through its title-area menu button on wide windows.

[ASSUMPTION: “all the other menus” means all four existing primary destinations;
it does not introduce new screens. User clarification remains pending.]

[ASSUMPTION: wide windows retain their existing navigation rail and also expose
the togglable drawer; the bottom-navigation change applies to compact windows.
User clarification remains pending.]

### Verification

Follow Red-Green-Refactor: first write and run failing widget tests for drawer
opening, every destination, active selection, dismissal, and the reduced bottom
menu, then implement the minimum passing behavior and refactor. Cover the
People/Profile state with no falsely selected bottom destination, English and
Portuguese labels, compact and wide layouts, and enlarged text. Update existing
tests that navigate through the removed bottom entries to use the drawer or
existing profile avatar, according to the interaction they verify.

Run `dart format .`, `flutter analyze`, and `flutter test`. Render the revised
UI and inspect a screenshot at compact size and enlarged text, comparing with
the project's design reference. Discover a running Flutter app and reload it
when available; use `--print-dtd` for any agent-assisted launch. No new domain
or persistence tests are necessary. Record any unavailable visual checks.

### Security and performance

The drawer uses existing local route metadata and must not trigger data loading
until the user navigates. Preserve existing setup routing and profile access
rules. No new external input, secrets, telemetry, or remote access is introduced.

## Architecture impact

Before implementation, read `docs/spec/project/constitution.md`,
`docs/spec/project/architecture.md`, and `docs/spec/project/conventions.md`.
Read `docs/spec/project/design-reference.md` before UI work. No applicable ADR
exists. This Feature 1 specification is the source of truth; implementation
MUST satisfy it or the specification MUST be updated first.

The application composition boundary under `app/lib/app/` owns router,
localization, feedback host, and dependency construction. Retain the existing `ApplicationShell` and destination Views, improving them
as needed to satisfy the specification and route to Today, People, Calendar,
and Profile. Preserve the current Today dashboard. Put shared
theme, navigation, title-area, and empty-state widgets in `app/lib/ui/core/`;
put base destination Views in their respective `app/lib/ui/` directories.

No ViewModel, Use Case, Repository, Service, data model, persistence, or schema
migration is needed for this presentation-only foundation. Future data-backed work follows the architecture’s dependency boundaries and
unidirectional data flow; optional layers may be skipped as permitted there.
A future feature will introduce SQLite through an approved ADR before durable
user data is created. Data models will be defined by the features that need them.

## Data model changes

No domain models, persistent data, migrations, or entity identifiers are added.
The existing Today preview remains presentation-only.

## Application contracts

- Router resolves `/` to Today, resolves People, Calendar, and Profile to their
  base Views, and uses a safe fallback for unknown locations.
- Application feedback host provides one accessible, presentation-safe location
  for transient messages.
- Localization provides United States English and Brazilian Portuguese resources
  for foundation-owned text, with United States English as the fallback.
- Title-area calendar access routes to Calendar; notification access is visibly
  unavailable or produces a safe unavailable message until a notification
  feature defines its behavior; profile image or abbreviation access routes to
  Profile.

## Patterns to follow

- Use `ActivityMonitorApp`, `appRouterProvider`, `ActivityTheme`,
  `ActivityCard`, and `SectionHeader` as existing patterns.
- Use `ThemeData` and `ColorScheme` for design tokens, `LayoutBuilder` for
  compact/wide layout selection, constrained wide content, and reusable shared
  widgets under `ui/core/`.
- Apply the Mindful Editorial Productivity reference: warm neutral surfaces,
  forest-green emphasis, calm editorial hierarchy, soft geometry, visible focus
  states, and restrained feedback.
- Existing Riverpod composition is sufficient and may evolve as application
  behavior is added.

## Testing strategy

First inspect existing code and tests and verify the current baseline. For each
unmet behavior, follow Red-Green-Refactor: add a focused failing behavior test,
implement the minimum passing code, then refactor without observable change.
Do not require an existing, already passing behavior to fail artificially. Widget-test the
theme, accessible labels, routed screens, active navigation, title area,
compact/wide behavior, enlarged text, empty-state descriptions, both app
locales and fallback, notification feedback, and unknown-route fallback. Check
keyboard focus and visual alignment manually where widget tests are insufficient.
No repository, service, migration, or domain tests are required because this
feature owns no data behavior.

Before completion, run `dart format .`, `flutter analyze`, and `flutter test`.
All existing tests, acceptance criteria, and documentation MUST remain aligned.

## Security and performance constraints

Do not include real profile images, personal details, remote resources, secrets,
or telemetry in the preview or empty Views. User-facing failure messages MUST
not expose technical details. Keep responsive layouts bounded and avoid
unnecessary data loading. The foundation has no authentication, authorization,
synchronization, or remote-data boundary.

## Interface revision (2026-12-03)

Presentation only: theme and fonts, shared title area and drawer, then each
screen. View models, use cases and storage are reused.
