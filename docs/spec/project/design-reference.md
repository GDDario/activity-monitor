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
- **Totals row:** a muted rounded surface above the list, one row per cadence, measure and unit, with a label, the actual and target in the headline style, and an overlap note when goals share activity.
- **Progress bar with text equivalent:** the bar is an 8px rounded linear indicator, capped at full width, hidden from assistive technology and replaced by one semantic label such as "title: 60 of 150 min, 40%". Meaning is never carried by the bar or color alone.
- **Status pills:** pill-shaped badges using the neutral, selected and medium badge colors, with words (In progress, Met, Exceeded, Needs attention, Break, Paused, Archived). No red or alarm colors.
- **Goal editor:** opens as a modal dialog that cannot be dismissed by tapping outside. It holds title, measure, cadence, dates, target, tasks, and breaks, shows incompatible tasks with the reason, and closes itself after saving. A failed save keeps the draft and offers retry or reload.
- **Goal details:** a scrolling page with the current period (amount, percentage, result, pace, expected progress for yearly and fixed goals), period history with the consistency summary, linked tasks (at least 48px tall rows that open the task), and calm actions: edit, pause or resume, archive or restore, delete after confirmation.
- **Today "This week" card:** a tappable card on Today, shown only while a weekly goal is active, giving a one-line summary of goals met and in progress and opening Progress.
- **Calm wording:** a missed period is "Needs attention", an exceeded goal is "Exceeded", empty states invite ("Set your first goal", "Create a goal whenever you are ready for the next one"), and failures are plain ("Goals are unavailable right now.") with Try again. No streak pressure or urgency.
- **Layouts:** lists and details use the full width on compact screens and remain readable at wide sizes. They are checked at 320px with doubled text, in light and dark themes, in English and Portuguese.
