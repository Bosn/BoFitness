# Changelog

## 0.5.1

- Adjust weight by 0.5 kg per Digital Crown step or tap on Apple Watch, in either display unit.
- Choose to record an indoor strength workout in Apple Health from the watch. Keep BoFit visible during rests and exercise changes, show available heart rate and active calories, and display elapsed time with seconds.
- Celebrate a new working maximum when the actual weight is entered during rest. Show a missed record on returning to the same rest. Keep ties and warm-ups quiet.

[Release specification](docs/specs/0.5.1.md)

## 0.5.0

- Control an active exercise on Apple Watch. Follow rest time, complete sets, start the next set and finish the workout. Adjust load by 0.1 kg or reps by one with the Digital Crown.
- Keep working during a temporary disconnection. The watch saves pending actions with their timestamps. The iPhone resolves conflicts and stores the final log.
- Celebrate successive weight records on the watch with fireworks, a success haptic and optional spoken weight.

[Release specification](docs/specs/0.5.0.md)

## 0.4.1

- Switch between kilograms and pounds in Settings or the weight editor. Training, History, Insights and the weekly widget use the same unit. Files and clipboard data keep kilograms.
- Each successive working weight record starts fresh full-screen fireworks. The trophy and announcement remain available with Reduce Motion.

[Release specification](docs/specs/0.4.1.md)

## 0.4.0

- Show previous-workout and all-time working-set references with the actual loads, reps and completion dates.
- Start a returning exercise from the first result in its previous workout. Use 12 reps for a movement without results.
- Fill a completed set's progress segment as soon as rest starts. Pulse the lifting segment between two jade tints.
- Mark either of the first two sets as a warm-up and keep those results out of performance comparisons.
- Offer five difficulty choices and celebrate a new working weight record when the set is completed.
- Show a development-signing reminder when opening the app within 48 hours of the embedded profile's expiration.

[Release specification](docs/specs/0.4.0.md)

## 0.3.5

- Keep the green training action floating through scrolling, rotation, folding and note editing. Keep Finish workout beside the current phase action.
- Add fixed ±1 kg and ±0.5 kg weight steps. Show the quick controls and frequently used loads before opening the keyboard.

[Release specification](docs/specs/0.3.5.md)

## 0.3.4

- The next set starts from the previous set's actual weight and repetitions, and the later planned sets follow the working set instead of reverting to 10 repetitions.
- Editing a set never starts rest or changes the workout's phase. Only Complete set starts rest.
- Correct the weight or repetitions of any completed set in the workout in progress, its finished exercises, or a finished workout in History.

[Release specification](docs/specs/0.3.4.md)

## 0.3.3

- Accept signed decimal weight throughout workout recording, clipboard and file transfer, and statistics. A sign control makes assisted loads accessible on the numeric keyboard.
- Add wide-grip and close-grip fixed EZ-bar curls as separate exercises with total bar weight.

[Release specification](docs/specs/0.3.3.md)

## 0.3.2

Added one-tap JSON copying for a finished workout on its summary and details screens, including ordered sets, completion states, measured times and the latest reflections.

[Release specification](docs/specs/0.3.2.md)

## 0.3.1

Corrected the weekly Home Screen widget's foreground and background contrast when BoFit and the Home Screen use different appearances.

[Release specification](docs/specs/0.3.1.md)

## 0.3.0

- Added a small and medium Weekly training Home Screen widget with completed workouts, total training time and Monday-to-Sunday training days.
- Show genuine new weight records using earlier completed sets. The medium widget includes the previous and new load.
- Added a matching This week range in Insights, a list of all record-setting movements, and direct navigation from the widget.
- Share a compact local statistics snapshot with WidgetKit and schedule day and week changes. The workout library and export formats remain at version 2.

[Release specification](docs/specs/0.3.0.md)

## 0.2.0

- Redesigned every screen on BoFit's own design contract, with one set of colors, type and spacing in both appearances and all four languages.
- Train suggests the muscle combination that has rested the longest among those you trained recently and says when you last trained it.
- Train shows the current week with the days you trained and the number of workouts so far.
- Each screen's main action stays pinned at the bottom edge, in reach of your thumb while the content scrolls.
- A line under the current set tells you what a tap does at that moment.
- The weight editor has −5, −2.5, +2.5 and +5 kg steps beside the field.
- You can discard a workout started by mistake, and nothing of it is saved.
- After a workout, a new personal best is shown with the earlier set it beat and that set's date.
- Dashboard is now named Insights in English, draws a bar for each training day and states how much an exercise trend has changed.
- History groups workouts by month.
- You can delete a workout by swiping its row in History, and the confirmation says when it was never exported.
- You can delete a custom exercise that no workout uses.
- Settings has an About section with the app version and a note that your workouts stay on the iPhone until you export them.
- Continuous integration checks the records, runs the tests, builds the app and captures interface screenshots for each change pushed to the main, work and release branches.
- The local library and export file formats are unchanged and need no migration.
- Corrected the pinned workout action's touch area on compact screens and restored completion times on previous-set references.
- Corrected singular repetition and set counts, chronology for overlapping imported workouts, receipts after concurrent deletion, and calendar-day boundaries in zones that skip midnight.
- Extended local device acceptance and kept exported test attachments addressable through their manifests.
- Kept fractional kg values intact in weight steps and trend changes, and made large-text workout and picker titles readable.
- Prevented a swipe on a protected exercise from adding it to the workout, and clarified weekly status indicators for assistive technologies.
- Kept metric headings such as Completed sets visible on the closed Duo by measuring their full widths before choosing a layout.

[Release specification](docs/specs/0.2.0.md)

## 0.1.0

- Added native strength workout recording, a bilingual offline exercise search, set and rest timing, and Lock Screen Live Activities.
- Added optional before- and after-workout reflections, workout history and exercise trends.
- Added local persistence, full, incremental and inclusive date-range JSON export, validated import, four interface languages and system, light or dark appearance.
- Added adaptive portrait and landscape layouts for Pro Max and iPhone Duo.
- Added versioned library and export envelopes, legacy decoding and a local backup before schema upgrades.
- Reduced local draft-save work by storing compact timing boundaries. JSON exports include computed durations for analysis.
- Aligned workout, analysis, history and settings screens with the BoLearn 0.4 interface family, including adaptive jade controls, serif page titles and bordered cards.
- Added acceptance coverage for Chinese exercise lookup, Pinyin input and exact mixed-script workout note round trips.
- Kept the current set inputs, elapsed timer and next action within reach in short Pro Max landscape windows.
- Added a hand-authored SVG dumbbell home-screen icon and direct personal iPhone installation instructions.
- Preserved Pinyin composition during workout draft saves and prevented short Chinese choices from truncating when the Duo layout wraps.

[Release specification](docs/specs/0.1.0.md)

## 0.1

Approved the offline strength log design, workout and rest boundaries, optional reflections, export semantics and responsive iPhone layouts.

[Release specification](docs/specs/0.1.md)
