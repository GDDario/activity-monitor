# Design Reference: Mindful Editorial Productivity

## 1. Design Identity

**Style:** Mindful Editorial Productivity

Create calm, intentional, human-centered productivity interfaces that combine **editorial elegance, organic warmth, and functional clarity**.

The experience should feel grounded, refined, and approachable—not corporate, overly gamified, or visually overwhelming.

**Core principles:**
- **Calm Technology:** Minimize visual noise and cognitive load.
- **Editorial Craftsmanship:** Use expressive typography, thoughtful spacing, and deliberate hierarchy.
- **Intentional Productivity:** Emphasize sustainable routines, focus, and progress over urgency.
- **Human-Centered Collaboration:** Support individual and shared workflows without unnecessary complexity.

## 2. Visual Design System

### Colors
- **Primary:** Deep forest green `#2E5A44` for primary actions, emphasis, and identity.
- **Background:** Warm off-white `#F8FAF6` for soft, paper-like surfaces.
- **Surfaces:** Linen, stone, and organic neutral tones.
- **Accents:** Muted sage, terracotta peach, and warm amber for categories, priorities, and statuses.
- Avoid saturated colors, harsh contrasts, and excessive visual alerts.

### Typography
- **Display:** Editorial serif typography (Newsreader or Garamond-style) for headings, key metrics, and timers.
- **Interface:** Clean, modern sans-serif for body text, labels, metadata, navigation, and controls.
- Establish hierarchy through typography, spacing, and weight rather than excessive decoration.

### Layout and Components
- Soft, rounded containers with **8–16px border radii**.
- Pill-shaped badges and subtle categorical indicators.
- Circular progress rings and restrained data visualizations.
- Generous whitespace and consistent spacing.
- Minimal borders, subtle surface separation, and lightweight visual treatments.
- Clear grouping and progressive disclosure of information.

## 3. UX Architecture

### Information Hierarchy
Prioritize information in this order:

1. **Overview:** Daily rhythm, progress, focus, and relevant activity.
2. **Context:** Schedules, participants, categories, and priorities.
3. **Details:** Individual tasks, subtasks, habits, and actions.

Interfaces should be immediately scannable while allowing deeper exploration.

### Individual and Collaborative Workflows
Support both **solo productivity and lightweight collaboration** as first-class experiences.

- Individual workflows must remain simple and independent.
- Collaboration should be optional and unobtrusive.
- Use subtle participant avatars, ownership indicators, and contextual controls.
- Favor companion accountability over rigid enterprise-style assignment structures.

### Interaction Design
- Favor predictable, low-friction interactions.
- Use progressive disclosure to prevent unnecessary complexity.
- Provide clear feedback without excessive animations or notifications.
- Change screens at once, without a transition animation (REQ-NAV-011).
- Make primary actions obvious while keeping secondary actions visually restrained.

## 4. Content and Brand Voice

**Tone:** Calm, thoughtful, encouraging, concise, and human.

Use intentional language that reinforces sustainable productivity.

**Preferred terminology:**
- Rhythm of the Day
- Deep Rhythm
- Solo Recharge
- In Focus
- Project Stewardship

Avoid aggressive urgency, competitive gamification, and overly technical project-management language unless context requires it.

## 5. AI Implementation Guidelines

When generating or modifying interfaces:

1. Preserve the **Mindful Editorial Productivity** aesthetic consistently.
2. Favor restrained, cohesive visual compositions over decorative complexity.
3. Use forest green and warm neutrals as the dominant visual foundation.
4. Apply editorial serif typography selectively to prominent content.
5. Maintain generous spacing, soft geometry, and clear information hierarchy.
6. Present progress as meaningful feedback, not competitive pressure.
7. Keep collaborative features lightweight and optional.
8. Ensure accessible contrast, readable typography, visible focus states, and responsive layouts.
9. Reuse established design tokens and components rather than introducing inconsistent patterns.
10. Prioritize usability, clarity, and visual coherence over novelty.

## 6. Design Anti-Patterns

Avoid:
- Neon colors, excessive gradients, and heavily saturated palettes.
- Dense enterprise dashboards and visually cluttered layouts.
- Excessive shadows, borders, animations, or decorative elements.
- Aggressive notifications, gamification, and artificial urgency.
- Forcing collaboration into workflows that should remain personal.
- Sacrificing accessibility or readability for aesthetics.

## 7. Design North Star

**Build a productivity experience that feels like a thoughtfully designed journal enhanced by modern software.**

Every screen should communicate calm, clarity, purpose, and quiet sophistication while remaining functional, accessible, and efficient.

## 8. Progress and Goals (as built)

The Progress destination and goal screens apply the system above. Screenshots in `.scratches/task27/` are reference only and are not part of the documentation.

- **Goal card:** a rounded card with the goal title in the headline style, a wrapping row of status pills, the amount and percentage on one wrapping row, and a thin progress bar. Cards open the goal details. Archived goals show identity only.
- **Completion rate:** the rate is the percentage shown, beside its counts and target, such as "3 of 5 planned, target 80%" and "60%". With nothing planned, a plain sentence replaces the rate. A task's contribution uses its own counts.
- **Totals row:** a muted rounded surface above the list, one row per cadence, measure and unit, with a label, the actual and target in the headline style, and an overlap note when goals share activity.
- **Progress bar with text equivalent:** the bar is an 8px rounded linear indicator, capped at full width, hidden from assistive technology and replaced by one semantic label such as "title: 60 of 150 min, 40%". Meaning is never carried by the bar or color alone.
- **Status pills:** pill-shaped badges using the neutral, selected and medium badge colors, with words (In progress, Met, Exceeded, Needs attention, Break, Paused, Archived). No red or alarm colors.
- **Goal editor:** opens as a modal dialog that cannot be dismissed by tapping outside. Creation starts with tasks and compatible suggestions, followed by measure, repetition, target, title and a summary. Description, start date and breaks are in More options. On wide windows tasks and suggestions sit to the left of the other fields. Editing keeps the measure fixed. A failed save keeps the draft and offers retry or reload.
- **Goal details:** a scrolling page with the current period (amount, percentage, result, pace, expected progress for yearly and fixed goals), period history with the consistency summary, linked tasks (at least 48px tall rows that open the task), and calm actions: edit, pause or resume, archive or restore, delete after confirmation.
- **Today "This week" card:** a tappable card on Today, shown only while a weekly goal is active, giving a one-line summary of goals met and in progress and opening Progress.
- **Calm wording:** a missed period is "Needs attention", an exceeded goal is "Exceeded", empty states invite ("Set your first goal", "Create a goal whenever you are ready for the next one"), and failures are plain ("Goals are unavailable right now.") with Try again. No streak pressure or urgency.
- **Layouts:** lists and details use the full width on compact screens and remain readable at wide sizes. They are checked at 320px with doubled text, in light and dark themes, in English and Portuguese.

- **Loading:** nothing for the first 300 ms, then a calm shape of the content, a quiet thread over content already shown, or a labelled ring, for at least 500 ms (`ui/core/widgets/loaders.dart`). Buttons keep their size while busy. Reduced motion keeps them still.
- **Focus indicator:** on compact windows one bar above every destination shows the session, its remaining time and start or pause.

## 9. Wide Layout (as built)

Windows at least 840 logical pixels wide are arranged for a pointer and a keyboard; narrower ones keep the phone layout. The behavior is specified in `docs/spec/features/FEATURE 11 - desktop layout/`.

- **Sidebar:** 232px, always shown: the mark and name, Today, Calendar, Progress, Indicators and People, a divider, Task types and Finished tasks, the focus session while there is one, and Profile with the saved name and picture at the bottom. The active entry has a filled pill and heavier weight, not color alone.
- **Header:** one row that stays while the content scrolls: serif title (at most two lines), short phrase, secondary actions, notifications, and the main create action as a filled pill that names its shortcut where it has one. It wraps when it does not fit.
- **List with pane:** the list on the left and the selected item in a pane on the canvas color with a left border, 300 to 420px depending on the screen. The pane scrolls on its own and gives way when both do not fit at a readable width. The selected row has a tinted background and a bar at its leading edge.
- **Rows:** compact rows separated by hairlines rather than cards. A row is at least 40px high (task rows 52px, table rows 56px); icon buttons keep 48px targets.
- **Dialogs:** centered and bounded (editors 860px in two columns, the right one muted; smaller forms 520 to 560px), with actions that stay visible: Cancel and one main action. Short number fields share a row, and a few choices are a segmented control.
- **Messages:** a floating bar at most 520px wide, centered in the content area above the place of the Undo bar, never over the sidebar.
- **Text:** typed and body text use the 15px body size; the serif is kept for titles and key figures.
- **Motion:** only the sidebar mark and the first-run plant move, in short bursts with stillness between them. The mark's leaves stir for about 5 seconds and rest for about 9; the plant sways for about 4, rests 3, bends in a gust and springs back for about 4, and rests 3. Motion carries no information, is not announced, requests no frames at rest, and stops with reduced motion.

## 10. Indicators (as built)

Panels follow "management at a glance": few numbers, large, and readable from a distance. The behavior is specified in `docs/spec/features/FEATURE 12 - indicators/`.

- **Tile:** a white card with a hairline border and 16px corners: a 13px name, a serif figure of about 42px, and one line of context in words. A pill names the period when the indicator has its own.
- **Remove:** the same undo bar used for deleted tasks confirms removal, offers a keyboard-accessible Undo and explains when a changed panel prevents restoration.
- **Grid:** tiles fill rows in order, small ones in one column and wide ones in two, with at most four columns (two on compact windows). Tiles of a row share one height and an incomplete row grows, so there are no holes.
- **Customize:** Edit an existing panel full-window on the same grid and tiles,
  with name and default period above it and Add indicator last. Tile controls wrap
  at narrow widths and retain 48px targets; movement keeps focus and announces the
  position. A handle beside the title starts a mouse drag or a touch long press.
  The original tile dims, a light copy follows the pointer, and a green mark shows
  the insertion position while the page scrolls near its edges. New panel remains
  a dialog.
- **Templates:** grouped under small muted headings by the question they answer.
  On the first visit the direction, management and day-to-day cards share a row
  where they fit, the subject cards follow (two in a row rather than three, so
  none is left alone) and the empty panel closes the page. New panel lists the
  same groups as choices.
- **Comparison:** the value at the same point of the previous period, in words ("16 at this point last week"). A closed past period compares with the whole preceding period ("16 in the week before"). No arrows, no red or green, no judgment.
- **Charts:** one series in the application's green, so no legend. Bars are at most 36px wide with 4px rounded tops on a hairline. Only the largest and the current part carry a number; every part has a tooltip. A recorded zero is a thin neutral mark, and days still to come are empty. A completion rate has a fixed scale from 0% to 100%, and a part with nothing planned is empty too; its text says which of the two it is.
- **A goal over time:** one bar per period of the goal, each with its target or limit as a short dark line across it and a legend in words. A break is its word written upright in its place; "In progress" stands under the open period. Numbers, tooltips and the axis follow the other charts, with labels thinned when there is no room.
- **Ranking and progress:** labeled 8px bars with the value in text. Progress is a ring, or a bar when the tile is narrower than 240px.
- **Text equivalent:** each tile is announced with its name, value, period and comparison, and a chart as one image with all its values.
- **Past periods:** the dates sit between Previous and Next; Back to now appears while viewing the past. Dates announce changes, controls keep keyboard focus and wrap at narrow widths. Customization and previews use current values.
- **Display mode:** the panel alone, with larger figures, the selected period and dates and the time of the last update. Nothing can be edited there.
- **Calm wording:** "Nothing planned in this period.", "No active goals yet." and a plain sentence for a source that no longer exists, instead of zeros or errors.
- **Details:** the whole tile is the button, with a green border on keyboard
  focus and the usual hover tint; ranking entries are buttons of their own, at
  least 48px high. The details fill compact windows and are a 560px dialog on
  wide ones: name, period, value and then rows separated by hairlines, built as
  they scroll. States are words, never color.
- **Tags:** the editor lists tags last among the sources, under a heading, and
  every entry, automatic name and message says that it is a tag.
- **Open and overdue:** tiles say "Now" in past panels as well as current ones.
  Empty values use "Nothing left in this period." or "Nothing is late." Lists
  show dates and the number beyond the first five, without alarm colors.
- **Large text on small screens:** below 360px wide, dialog titles grow at most 1.7 times so that long words stay whole; the rest of the text follows the system size.

## 11. Task type selector

The task editor chooses a type from a tree. The behavior is specified in `docs/spec/features/FEATURE 8 - task custom fields/` (REQ-CFL-029 and 030).

- **Closed field:** the same height, border and label as the other fields, with the type's icon, its name, the heading in muted text ("Gym · Exercise"), and a chevron that turns when open.
- **Panel:** a surface as wide as the field, 12px corners, a hairline border and a light shadow, directly under the field or above it when there is no room below. It is at most 360px tall and scrolls inside.
- **Heading row:** a chevron and the heading in muted, medium-weight text. It expands and collapses, and never looks selected.
- **Type row:** icon and name, at least 48px tall on compact windows and 40px on wide ones. Types under a heading are indented beside a hairline guide. Long names wrap.
- **Current type:** tinted background, heavier weight and a check at the end.
- **Create task type:** after a hairline, a plus icon and the label in the primary color, always visible at the bottom of the panel.
- **Back:** the system Back closes only the panel.
- **More below:** while the types do not all fit, the scrollbar thumb stays visible, on every platform.
- **Large text on small screens:** below 360px wide, the closed field and the panel grow at most 1.7 times so that words stay whole.
- **Motion:** none; rows appear and disappear at once.
