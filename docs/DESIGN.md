# BoFit interface design

This document is the design contract for the BoFit interface from version 0.2.0. Change it in the same commit as any change to the tokens, shared components or screen structure it describes. Product behavior lives in the [product specification](PRODUCT_SPEC.md).

BoFit belongs to the BoLearn interface family. It takes its tokens, component names and button styles from the BoLearn 0.4 design contract and adapts them to an iPhone held in one hand: touch targets, Dynamic Type, compact margins and a pinned action.

## Character

BoFit is a quiet training log, not a coach and not a scoreboard. It is read at arm's length between sets and operated with one thumb. Three rules follow.

1. **One next step.** Every workout phase has a single primary action. It is the only filled jade button on the screen (`boPrimary`) and it is pinned to the bottom edge, where a thumb already is. Editing, skipping and ending are secondary or quiet controls.
2. **The clock and the working set come first.** The current phase, its clock and the set being worked are the largest things on the screen. Numbers are set in one numeral face so they read at a glance. History and analysis recede while a set is running.
3. **Show the evidence.** A suggestion, a best or a trend always cites the real set behind it: weight, repetitions and date. Color and shape support the words and never replace them.

## Tokens

All colors, type, radii and spacing come from `Theme` in `Shared/BoFitPalette.swift`, which the app, Home Screen widget and Live Activity share. Views do not write color literals, point sizes or corner radii of their own.

### Color

Values are sRGB, light then dark. Every color adapts to the appearance automatically.

| Token | Light | Dark | Use |
| --- | --- | --- | --- |
| `canvas` | `#F5F3EE` | `#121413` | Page background |
| `surface` | `#FFFFFF` | `#1B1E1C` | Cards, sheets, list rows |
| `sunken` | `#ECE9E1` | `#0C0E0D` | Input wells and segmented tracks |
| `track` | `#1B1D1B` at 11% | `#FFFFFF` at 11% | The unfilled part of a bar or meter |
| `hairline` | `#1B1D1B` at 10% | `#FFFFFF` at 10% | One-pixel borders and dividers |
| `ink` | `#1B1D1B` | `#ECEEE9` | Primary text |
| `inkSecondary` | `#5C625C` | `#A3A9A2` | Supporting text, the preparation phase |
| `inkTertiary` | `#8A908A` | `#717771` | Metadata, placeholders, disabled |
| `jade` | `#147566` | `#5EC7AD` | Primary action, selection, completed progress, the lifting phase |
| `liftingProgressLight` | `#9BC5B8` | `#316457` | Lifting segment's lighter fill |
| `liftingProgressDark` | `#559B88` | `#478F7C` | Lifting segment's stronger fill |
| `onAccent` | `#FFFFFF` | `#0B1A16` | Text and icons on a jade fill |
| `rest` | `#6A5ACD` | `#A99DF2` | The rest phase and rest time, and nothing else |
| `ember` | `#AB4D1F` | `#F2A361` | A new personal best, and nothing else |
| `success` | `#2F9460` | `#5CCB8F` | A completed set |
| `caution` | `#B5790F` | `#E5B454` | A note that needs attention before an action |
| `danger` | `#C2432E` | `#F0806B` | Deleting and discarding |

A soft fill is the same color at 14% opacity. The three workout phases keep one color each everywhere they appear, in the app, the charts and the Live Activity: lifting is jade, rest is `rest`, preparation is `inkSecondary`. Status never relies on color alone: every colored state also carries an icon or a word.

### Type

Every style is tied to a Dynamic Type text style and scales with it. Sizes are at the default setting.

| Style | Size | Weight | Face | Scales with | Use |
| --- | --- | --- | --- | --- | --- |
| Display | 34 | Bold | Display | Large Title | Page titles |
| Title 1 | 26 | Semibold | Display | Title 1 | The exercise, the workout and the suggested muscles |
| Title 2 | 20 | Semibold | System | Title 3 | Section titles |
| Title 3 | 17 | Semibold | System | Headline | Card titles and row titles |
| Body | 17 | Regular | System | Body | Notes, text fields and list rows |
| Callout | 15 | Regular | System | Subheadline | Interface text and button labels |
| Footnote | 13 | Regular | System | Footnote | Secondary lines and hints |
| Caption | 12 | Regular | System | Caption 1 | Metadata |
| Eyebrow | 11 | Semibold | System, tracked | Caption 2 | Labels above a title or a value |

The display face is a serif: New York for Latin text, Songti SC for Chinese and Hiragino Mincho ProN for Japanese. Korean titles use the system face in the same weights. Exercise names and notes are the lifter's own content and keep the face of the interface language.

**Numerals.** Clocks, weights, repetitions and totals are the content of this app, so they have a face of their own: New York with monospaced digits, in every interface language. `Numeral` draws them in four roles.

| Role | Size | Scales with | Use |
| --- | --- | --- | --- |
| Clock | 56 | Large Title | The phase clock |
| Hero | 40 | Large Title | The elapsed time of a finished workout |
| Stat | 28 | Title 1 | A total in a statistic group |
| Value | 24 | Title 2 | The weight and repetitions of the working set |

The selected unit, kg or lb, follows its number in the system face at Callout size. A number inside a sentence or a row keeps its text style and takes monospaced digits. Clocks never animate their digits.

### Shape, depth and space

- Radii: card 16, well 12, control 10, chip 8. Pills are capsules. The pinned action uses the well radius.
- A card is a `surface` fill with a `hairline` border. In the light appearance it also casts a soft two-layer shadow. In the dark appearance the border alone separates it. A tinted card adds a 14% wash of its tint and a border of the tint at 28%.
- Spacing follows a 4-point grid: 4, 8, 12, 16, 24, 32, 48. Cards are padded by 16. Sections are 24 apart and cards within a section 12 apart.
- Pages use a 16-point margin on a compact width and 32 points from 700 points wide. Content is at most 1080 points wide, and a single reading column at most 760.
- Every control has a touch target of at least 44 by 44 points. The pinned action is 52 points tall.
- Motion is short and functional: 0.2 seconds ease-out for state changes and a gentle spring for progress. The lifting tint changes every 0.95 seconds while lifting. With Reduce Motion, changes are immediate, the lifting tint is steady and the weight-record notice omits the burst.

## Components

Shared components live in `App/Design/`. Reach for these before writing a new control.

| Component | Purpose |
| --- | --- |
| `PageScaffold` | Display title, optional subtitle and trailing actions over scrolling content at the page width. Pin the screen's primary action in a separate bar at the bottom safe area, including above the keyboard. Pass `PageLayout` to the content for two-column and short-window decisions |
| `PrimaryAction` | The full-width filled button a screen gives to `PageScaffold` as its pinned action |
| `.card()`, `Card` | The standard surface, with optional tint. `Card` is a full-width column of content on that surface |
| `SectionTitle`, `CardTitle`, `Eyebrow` | Headings inside a page and a card, and the small tracked label above a title or a value |
| `Pill` | A short status or attribute with an optional symbol, soft or filled |
| `IconBadge` | A symbol on a tinted rounded square |
| `Numeral` | A clock, weight, count or total in the numeral face |
| `StatGroup` | Two to four labeled numerals with full-width labels and values, stacked when a row does not fit |
| `MeterBar`, `SplitBar` | A linear measure on a track, and one bar divided into labeled parts |
| `SetMeter` | An 8-point segment for each set. Jade fills the segment from the start of rest. A lifting segment changes between two jade tints, planned sets retain the pale track, and skipped sets use a dashed outline |
| `WeightRecordCelebration` | A three-second non-interactive overlay above the tab view. Nine staggered bursts fill a safe-area-spanning canvas behind the ember trophy notice. Scale their reach to the shorter screen dimension and use the 3-point spark stroke. Restart on each record. Keep the notice and accessibility announcement with Reduce Motion |
| `WeekStrip` | The seven days of the current week, marking training days and today |
| `SegmentedChoice` | A short row of exclusive choices in a sunken track. Abbreviations can provide a longer localized accessibility name |
| `.inputWell()` | The sunken, bordered surface behind a value that can be edited |
| `Chip` | A selectable choice with an optional symbol |
| `FlowLayout`, `Columns` | Chips that wrap, and one or two columns depending on the width |
| `EmptyState` | What this place is for and the one action that fills it |
| `Hairline` | A one-pixel divider between rows |
| Button styles `boPrimary`, `boSecondary`, `boGhost`, `boChip(selected:)`, `boWell` | Filled jade, bordered neutral, text-only, a selectable chip, and the press behavior of an input well. `boPrimaryLarge` and `boSecondaryLarge` are the 52-point forms |

A selected chip shows a checkmark as well as its color. A chip and an input well can report the moment they are pressed, before the touch is released; no workout control uses this to change the phase.

Training views in `App/Training/WorkoutCards.swift` add `SetCorrectionMenu`, `RecordedSetLine`, `CorrectionMark` and `.setCorrectionSheet(_:)`. A completed set's row is the label of a menu that offers Correct weight and Correct reps; the row carries a small `inkSecondary` pencil so the correction is discoverable without color. The menu opens the same weight or repetitions editor as the working set, titled Correct weight or Correct reps, which saves when Done or a choice is tapped.

## Structure

The app has four destinations in the system tab bar, or the side rail on the outer display of iPhone Duo.

| Destination | Question it answers |
| --- | --- |
| Train | What do I train now, and what is the next thing to do? |
| Insights | How regularly am I training, and is each lift moving? |
| History | What exactly did I do, and when? |
| Settings | How does BoFit look, and where are my records? |

**Train** has three states.

- *Ready.* A tinted card names the muscles for today and gives the reason in a sentence: when they were last trained, or that they have rested longest. Below it are the muscle combinations as chips, the optional pre-workout reflection, and the current week. The pinned action starts the workout.
- *Workout.* A phase card tinted in the phase color shows the phase by name and symbol and its clock in the Clock role, with the workout time beside it. The set card follows: the exercise, the position in the set plan as words and as a `SetMeter`, one line that says what to do in this phase, and the weight and repetitions as two input wells. The set card also has a warm-up switch on the first two slots while they are planned or lifting, five difficulty chips and paired Previous workout and All-time best references. Stack the references at accessibility sizes. The set plan and finished exercises follow. Completed rows of the set plan and each completed set under a finished exercise open their corrections. The green pinned action advances the phase. Finish workout sits beside it as a bordered secondary action. Discard workout sits in the overflow menu.
- *Summary.* The elapsed time in the Hero role, the totals as a `StatGroup` and the time as a `SplitBar`, any new personal bests with the set they beat, and the optional post-workout reflection. A secondary copy button follows the totals and confirms a successful copy in place. The pinned action closes the summary.

**Insights** starts with a `SegmentedChoice` for the range. It then shows the totals, the completed sets of each day as bars, the heaviest set of one exercise over time with its change stated in words, the time by phase, and the sets by muscle group. Selecting a point or a row reveals that workout.

**History** lists workouts by month, newest first. A row shows the day, the muscles, the sets and the duration. A workout opens to its totals, time by phase, reflections and every completed set; each set opens its corrections. The secondary copy button follows the totals.

**Settings** is a system form on the canvas with language, appearance and weight unit pickers, workout files and an About section.

From 680 points wide, at a text size below the accessibility sizes, a screen lays its inputs and supporting evidence out in two columns. In a short two-column window the compact phase card sits beside the set card. Below 520 points of available height the pinned bar reduces its vertical padding and retains the regular touch targets.

## Interaction

- Editing a set never changes the workout's phase. Only the pinned Complete set action ends lifting and starts rest; the weight, repetitions and difficulty of the working set can be changed in any phase.
- Selections show a checkmark or an explicit selected state. A phase carries its name and symbol alongside its color. Comparison results show real weight, repetitions and completion date and time. Both in-progress and recorded warm-ups carry a text label.
- Deleting a workout is a trailing swipe on its row in History, and an item in the overflow menu of an open workout. Deleting and discarding ask for confirmation in a dialog that names what will be lost, and they cannot be undone. Destructive controls are `danger` and carry a symbol.
- Forms keep the system keyboard and date pickers, with a visible way to finish editing. The pinned bar reserves space below the scroll viewport, and the keyboard can move that bar up with the safe area. Visible form controls remain independently tappable.
- Both weight editors place a kg/lb segmented choice next to the load convention, stacking them when needed. Use the 112-point unit control width in a row and the available width when stacked. Keep the selected unit beside the number.
- The weight editor shows the four fine steps first, then the larger steps and chips for frequently used weights when available. Open the decimal keyboard on demand from the field or sign control.
- Every control keeps its VoiceOver name and identifier when its appearance changes. A meter or a chart states its value in words. Weekday indicators expose their day and training status as static text.
- At larger Dynamic Type sizes, keep the navigation title readable by moving a long secondary action into the list or using a short localized verb with the full accessibility label. Verify both appearances, all four interface languages, and rotation or folding during editing.

## Writing

- Name things by what the lifter does: "Train", "History", "Start next set". Avoid system words such as "dashboard" where a plainer one exists.
- A suggestion is a sentence with its reason: "Last trained 5 days ago. It has rested the longest of your recent combinations."
- Buttons are verbs in sentence case. Errors say what happened and what to do next. A confirmation says what will be lost.
- A count is written as a label and a number, such as "Workouts this week: 3", so that it reads correctly for one and for many in every language.
- Every string ships in English, Simplified Chinese, Japanese and Korean, written naturally in each language.

## Icon

The home-screen icon is a hand-authored 1024-unit SVG dumbbell, tilted 30 degrees, with an ivory silhouette on the jade ground. Its five rounded shapes form one mark. The Icon Composer document in App/AppIcon.icon leaves the system mask and appearance treatments to iOS. Preview the default, dark and tinted renditions at home-screen size when changing the artwork. [Apple app icon guidance](https://developer.apple.com/design/human-interface-guidelines/app-icons)

## Home Screen widget

Lead with the week's workout count and elapsed time. Use jade checks for trained days in a seven-column Monday-to-Sunday strip, and distinguish today by type and an underline. Reserve ember and the trophy mark for a genuine new maximum. The medium layout adds the date interval and full record comparison. Use the system widget background and native tinted or monochrome rendering, and provide spoken dates, durations and weight values. Hide the record row when there is no earlier maximum to beat.

For full-color widgets with a visible container, resolve the ink and background tokens in the same appearance before WidgetKit extracts its background layer. When the system owns the rendering treatment, use its color scheme so the labels retain contrast.

The load editor places a sign control beside the numeric weight well so the decimal keyboard can enter negative loads. Its existing step controls can cross zero.

## Apple Watch

Use the shared dark palette, rounded monospaced clock and watch type styles from Theme.Wrist. A single scrolling screen leads with the exercise name, the warm-up indicator when applicable, phase, set position and elapsed clock. Rest uses violet and lifting uses jade. Pair color with text. At heights below Theme.Wrist.compactHeight, put the position beside the name and the clock beside the phase to keep the action visible on small watches.

Place two equal load and rep buttons above the jade primary capsule. Use the shared minimum touch target. A sheet shows the value, Crown increment, step controls and a single confirmation. Keep the destructive finish control below the primary action with a separate confirmation. Show sync status when offline or pending. Place the spoken-record preference after the workout controls.

Use a system confirmation for optional Health recording, with a warning about other workouts. Keep the primary action in place. Add a heart next to the phase during recording and show available heart rate and active energy below the primary action in jade monospaced label text. Use that area for the Health button when idle. Present failures in the caution color. Show elapsed seconds at every refresh, including in Always On. The Crown editor labels a 0.5 kg increment.

Both apps use RecordFireworks from App/Design. Each new set identity starts a fresh, noninteractive window-sized canvas. The watch centers an ember trophy and localized load in a surface well. Reduce Motion removes the sparks. Use the existing dumbbell icon with the circular watch mask.
