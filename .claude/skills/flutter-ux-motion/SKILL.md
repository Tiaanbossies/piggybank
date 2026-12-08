---
name: flutter-ux-motion
description: Use when adding or changing animation, haptics, press feedback, tap targets, list entrances, or optimistic UI in piggybank-app (Flutter). Maps 19 UX and motion principles to this repo's AppMotion tokens and shared/motion widgets, so new motion reuses one vocabulary.
---

# Flutter UX and motion (piggybank-app)

Use this for any change that moves, responds or confirms something on screen. The app already has a motion vocabulary. Reuse it before writing new code.

## Repo rules that apply

- Durations and curves come from `lib/core/theme/app_motion.dart` (`AppMotion`). Never hand-type a `Duration` or a `Curves.*` in a widget.
- Haptics come from `lib/core/theme/app_haptics.dart` (`AppHaptics`): `selection()` for choices, `light()` for a save that succeeded or a swipe commit, `medium()` for a delete or a goal reached. Errors and validation never buzz.
- Honour reduced motion: `context.reducedMotion` (extension in `app_motion.dart`). Use `Duration.zero` when it is true, as `dashboard_screen.dart` does.
- Do not run `dart format` on `lib/`. For Flutter commands set `TMP=F:\Templutter` and `TEMP=F:\Templutter`.
- Keep the resting frame unchanged where a golden exists. Press scales at 1.0 and haptics draw nothing, so they are golden-safe. Changing a size or padding is not: it needs a golden refresh.

## Existing building blocks

| Need | Use | File |
|---|---|---|
| Press squash and release | `PressScale` (scale 0.97, `springPress`) | `shared/motion/press_scale.dart` |
| Rows arriving after a skeleton | `StaggerIn` (first 6 rows, 30 ms apart) | `shared/motion/stagger_in.dart` |
| Row a sheet just saved | `SavedHighlight` plus `savedRowProvider` | `shared/motion/saved_highlight.dart` |
| Numbers changing | `CountUpText`, `CrossfadeDigits` | `shared/motion/count_up_text.dart` |
| Chart drawing in | `ChartReveal` (`chartDraw`, 600 ms) | `shared/motion/chart_reveal.dart` |
| Swipe that springs back or commits | `SpringSwipe` | `shared/motion/spring_swipe.dart` |
| Card expanding from its origin | `ContainerTransform` | `shared/motion/container_transform.dart` |
| Undo for a deferred delete | `deferred_delete.dart`, the Undo snackbar pattern in `pending_review_screen.dart` | `shared/widgets/` |

## The 19 principles

| # | Principle | What it means here | Flutter pattern |
|---|---|---|---|
| 1 | Exaggeration | Push a motion past its target only on rare moments. | `AppMotion.springPop` with `popOvershootCap` (6 %), mascot only. |
| 2 | Origin awareness | Animate out of the element that was tapped. | `ContainerTransform`, `SavedHighlight`, a `Hero` for the same object. |
| 3 | Staggering | Lists enter in sequence, not all at once. | `StaggerIn`, capped at `AppMotion.staggerMax` rows. |
| 4 | Squash and stretch | Give a press or a pop physical weight. | `PressScale` for presses. Keep the scale near 1.0. |
| 5 | Rubber banding | Overscroll and release should feel elastic. | Keep the platform scroll physics. Use `SpringSimulation` for custom release. |
| 6 | Doherty threshold | Answer within 400 ms, even if the server is slow. | Optimistic state first, then reconcile. `markSaved` and the Undo window do this. |
| 7 | Anticipation | A press should look heard before the action happens. | `PressScale` starts on pointer-down, not on tap. |
| 8 | Fitts's law | Targets are big and near the thumb. | 48 dp minimum (`minimumInteractiveDimension`). Check with `androidTapTargetGuideline`. |
| 9 | Slow in, slow out | Motion eases at both ends. | `AppMotion.easeOut` for entry and exit, `easeInOut` for on-screen moves. |
| 10 | Hick's law | Fewer choices at once. | Show the top chips (most-used first) and hide the rest behind a tap. |
| 11 | Follow-through | A spring settles past its target and comes back. | `AppMotion.springSettle` (ratio 0.85), `springPop` for rare moments. |
| 12 | Arcs | A moving element can travel on a curve. | Flutter has no arc tween. Drive x and y with two `CurvedAnimation`s on different curves. |
| 13 | Von Restorff | One thing on screen is the distinct action. | One `ElevatedButton` (Confirm). Other actions stay `TextButton`. |
| 14 | Timing | UI under 300 ms. Feedback 150 ms, state change 200 ms, page 250 ms, value 400 ms. | `AppMotion.feedback`, `stateChange`, `pageTransition`, `valueTransition`. Exits run at `exit()` (65 % of entry). |
| 15 | Interruptible motion | A new tap must take over from wherever the animation is. | `AnimationController.animateWith(SpringSimulation(..., controller.velocity))`, as `PressScale` does. Never restart from zero. |
| 16 | Secondary action | A second channel confirms the first: haptic, Undo, a tinted row. | `AppHaptics` plus the Undo snackbar plus `SavedHighlight`. |
| 17 | Solid drawing | One physical language everywhere. | Use the spring and curve tokens only. Do not mix `Curves.ease` into the app. |
| 18 | Frequency of use | The screens opened most often get the least decoration. | Dashboard, Quick-Add and Penny chat: 150 ms or less, no flourish. Save flourishes for first load and goal reached. |
| 19 | Peak-end rule | The end of a flow decides how it is remembered. | The save moment (`SavedHighlight` plus `AppHaptics.light()`), the goal reached (`medium()`, once), the Penny reply landing. |

## Checklist before you merge a motion change

1. Every duration and curve is an `AppMotion` token.
2. Haptic chosen from the `AppHaptics` table, and none on errors.
3. `context.reducedMotion` checked for any new implicit animation.
4. Press targets are 48 dp (`tester.getSize` in a test, or `meetsGuideline(androidTapTargetGuideline)`).
5. Any new animation can be interrupted by a second tap without a jump.
6. Goldens still pass. Run `flutter test test/goldens/` with `TMP` and `TEMP` set. A changed size or padding means a deliberate golden refresh, reviewed by eye.
7. Nothing on the high-frequency screens runs longer than 150 ms without a reason written in the PR.

## Not in scope

- Adding a new animation package. The repo already has what it needs.
- Changing the spring constants in `AppMotion` without the design-audit context in `docs/archive/animation-plans/`.
