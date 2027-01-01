# SECTION 1: SPEC

## One-line purpose

Provide a calm, accessible application foundation through which users can view
the existing Today dashboard and navigate to base People, Calendar, and Profile
screens.

## Users and use cases

- As an Activity Monitor user, I want the app to open at Today so that I can
  begin in my current activity context.
- As an Activity Monitor user, I want a clear, responsive interface so that I
  can use the same app on compact and wide windows.
- As an Activity Monitor user, I want to move between Today, People, Calendar,
  and Profile so that I can reach the part of the app that matches my need.

## Requirements

1. `REQ-FOUND-001`: The application MUST open at the Today destination.
2. `REQ-FOUND-002`: The application MUST provide application-wide navigation,
   localization, presentation feedback, and replaceable dependency composition.
3. `REQ-FOUND-003`: The application MUST support United States English and
   Brazilian Portuguese, including foundation-owned navigation labels, screen
   descriptions, title-area controls, and feedback. These are the only initial
   product locales.
4. `REQ-UI-001`: The application MUST use a consistent visual language for
   color, typography, spacing, surfaces, actions, and status.
5. `REQ-UI-002`: Interactive controls MUST have accessible labels, visible
   focus affordances, and status meaning that does not rely on color alone.
6. `REQ-NAV-001`: The application MUST provide reachable Today, People,
   Calendar, and Profile destinations and MUST visibly indicate the active
   primary destination.
7. `REQ-NAV-002`: Every primary destination MUST provide a common title area
   with the user's profile image or name abbreviation, a concise screen-specific
   phrase, and notifications access. Notifications are a
   non-functional entry point until a notifications feature is specified.
   Selecting the profile image, abbreviation, or neutral avatar MUST open Profile.
   Calendar is reached from bottom navigation or the drawer; the title area
   carries no calendar shortcut. Notifications access MUST either be
   visibly unavailable or display a safe unavailable message.
    _(Wide windows ([FEATURE
    11](../FEATURE%2011%20-%20desktop%20layout/spec.md)): replaced by the one
    header row of REQ-DSK-003.)_
8. `REQ-NAV-003`: The Today destination MUST retain its existing dashboard
   presentation while base routing is introduced.
9. `REQ-NAV-004`: People, Calendar, and Profile MUST initially provide a blank,
   helpful screen with a short description of its intended purpose.
10. `REQ-NAV-005`: Primary navigation and content MUST remain accessible and
    usable on compact and wide windows without clipped essential content.
11. `REQ-NAV-006`: A menu button in the title area MUST toggle a standard
    navigation drawer opening from the left. The drawer MUST include every
    current primary destination: Today, People, Calendar, and Profile.
    _(The destination list is superseded by [FEATURE 9](../FEATURE%209%20-%20goals%20and%20targets/spec.md)
    REQ-GOL-040, and Indicators is added by [FEATURE 12](../FEATURE%2012%20-%20indicators/spec.md) REQ-IND-001.)_
    _(Wide windows ([FEATURE
    11](../FEATURE%2011%20-%20desktop%20layout/spec.md)): there is no menu
    button or drawer; the sidebar of REQ-DSK-001 and 002 replaces them.)_
12. `REQ-NAV-007`: People and Profile MUST NOT appear in bottom navigation.
    Compact windows MUST retain Today and Calendar in bottom navigation.
    _(The preceding compact bottom navigation sentence is superseded by
    [FEATURE 9](../FEATURE%209%20-%20goals%20and%20targets/spec.md) REQ-GOL-040.)_
13. `REQ-NAV-008`: Selecting a drawer destination MUST close the drawer,
    display that destination, and visibly identify it as active in the drawer.
    Dismissing the drawer without selecting a destination MUST preserve the
    current destination. Menu controls and destination labels MUST support
    both application languages and accessible interaction.
    _(Wide windows ([FEATURE
    11](../FEATURE%2011%20-%20desktop%20layout/spec.md)): replaced by the
    sidebar of REQ-DSK-001 and 002.)_

[ASSUMPTION: “all the other menus” means all four existing primary destinations;
it does not introduce new screens.]

[ASSUMPTION: wide windows retain their existing navigation rail and also expose
the togglable drawer; the bottom-navigation change applies to compact windows.]
_(Wide windows ([FEATURE 11](../FEATURE%2011%20-%20desktop%20layout/spec.md)):
the rail and the drawer are replaced by the sidebar of REQ-DSK-001 and 002.)_

### Interface revision (2026-12-03)

Requested by the user from the design canvas "Activity Monitor Refresh".

- **REQ-UI-003:** Cards MUST use a white surface (or its dark counterpart), 16 px
  radius and a quiet border; inputs 12 px radius; actions are pills about 44 px
  high with at least 48 px targets, using the existing palette.
- **REQ-UI-004:** Headings, key figures and timers MUST use Newsreader and other
  text Manrope, bundled with their SIL Open Font License files so no network is
  needed. Weights MUST render distinctly.
- **REQ-UI-005:** Both languages and themes, 320 px with doubled text and wide
  layouts MUST remain free of overflow with content reachable.
- **REQ-NAV-009:** The menu button, a small phrase over a serif title,
  notifications and avatar MUST share one row when width allows.
  _(Wide windows ([FEATURE
  11](../FEATURE%2011%20-%20desktop%20layout/spec.md)): replaced by the header
  of REQ-DSK-003.)_
- **REQ-NAV-010:** The drawer MUST show the saved identity, the four
  destinations, then Task types and Finished tasks. _(The count of four
  destinations is superseded by [FEATURE 9](../FEATURE%209%20-%20goals%20and%20targets/spec.md) REQ-GOL-040.)_
  _(Wide windows ([FEATURE
  11](../FEATURE%2011%20-%20desktop%20layout/spec.md)): replaced by the
  sidebar of REQ-DSK-001 and 002.)_
- **REQ-NAV-011 (2026-12-27):** Changing screens MUST be immediate, without a
  transition animation, on every platform and at every window size, both for
  destinations and for screens opened over another one, and when going back.
  Dialogs, sheets, the drawer and popovers are not screens and keep theirs.

## Business rules

- Navigation selection is presentation state and MUST NOT contain domain
  behavior.
- User-facing messages MUST be presentation-safe and MUST NOT expose technical
  or sensitive error details.
- The existing Today dashboard is presentation-only and MUST NOT be represented
  as persisted user data.
- Persistent user data, activity mutations, focus sessions, collaborator data,
  calendar activity counts, profile changes, and notification delivery are out
  of scope for this foundation feature.

## Edge cases

- An unknown in-app location MUST render a presentation-safe fallback.
- An unsupported device locale MUST fall back to United States English.
- On narrow windows, navigation remains reachable; on wide windows, reading
  content remains bounded; increased text scale wraps metadata rather than
  clipping it.
- A profile name is required for setup and app usage. Setup and profile data
  behavior belong to a future feature; this presentation-only foundation does
  not implement or enforce them. If no usable profile image or abbreviation
  is available to the title area, it shows a neutral avatar.

## Acceptance criteria

_In the criteria below, the drawer's destination list ("containing Today,
People, Calendar, and Profile") and the compact bottom navigation contents
("only Today and Calendar appear" and "neither Today nor Calendar") are
superseded by [FEATURE 9](../FEATURE%209%20-%20goals%20and%20targets/spec.md)
REQ-GOL-040._

```text
Given the application starts with no requested location
When it is built
Then Today is displayed through the application router with localization and a presentation-feedback host

Given the application is open on a compact or wide window
When the user selects Today, People, Calendar, or Profile
Then the selected destination is displayed and primary navigation identifies it as active

Given a primary destination is displayed on a compact or wide window
When the user selects the menu button
Then a navigation drawer opens from the left containing Today, People, Calendar, and Profile

Given the left navigation drawer is open
When the user selects any primary destination
Then the drawer closes, the selected destination opens, and reopening the drawer identifies that destination as active

Given the left navigation drawer is open
When the user dismisses it without choosing a destination
Then the current destination is preserved

Given the application is displayed on a compact window
When the user views bottom navigation
Then only Today and Calendar appear, and People and Profile remain reachable from the drawer

Given People or Profile is displayed on a compact window
When the user views bottom navigation
Then neither Today nor Calendar is incorrectly indicated as the active destination

Given any primary destination is displayed
When the user views its title area
Then they see a profile image, abbreviation, or neutral avatar, a screen-specific phrase, and notifications access

Given a primary destination title area is displayed
When the user selects the profile image, abbreviation, or neutral avatar
Then Profile is displayed

Given base routing is introduced
When the user opens Today
Then the existing dashboard presentation remains visible

Given the user opens People, Calendar, or Profile
When no feature-owned data behavior has been implemented
Then the destination shows a short description of its intended purpose

Given the device uses Brazilian Portuguese
When a foundation destination or its controls are displayed
Then foundation-owned labels, descriptions, and feedback are in Brazilian Portuguese

Given the device locale is unsupported
When the application starts
Then foundation-owned text falls back to United States English

Given a primary destination title area is displayed
When the user selects Notifications
Then Notifications is visibly unavailable or displays a safe unavailable message, respectively

Given any screen is displayed
When the user opens another screen or goes back
Then the new screen replaces it at once, without a transition animation

Given an unknown location is requested
When the router resolves it
Then a presentation-safe fallback is displayed

Given a compact or wide window with increased text scale
When a primary destination is displayed
Then essential content and navigation remain accessible without clipping
```

## Loading feedback
Slow operations MUST show localized, single-region feedback after 300 ms for at least 500 ms while mounted. Fast results MUST render immediately. Known layouts use fading skeletons, refreshes retain content with a 4px thread, panels use inline status, and saves use a stable label with a 16px ring. Startup uses a centered 40px ring. Reduced motion MUST disable loops and use a stationary 30% arc. Determinate measurements retain their values. Work that must finish before a surface opens, such as loading the task editor, task tracking, task types, an activity log or finished tasks, or starting a focus session, MUST show the same timed inline status over the current screen and MUST block repeated activation while it is shown.
