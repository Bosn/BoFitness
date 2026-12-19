# BoFit 0.5.1 — Current product specification

BoFit is an offline iPhone strength log. The user records individual sets and the intervals spent preparing, lifting and resting. An optional Apple Watch companion controls the current strength exercise. No account or network service is required.

## Apple Watch

Start the workout and choose each exercise on iPhone. Open BoFit on the paired watch to see the exercise, phase, set number, elapsed time, load and reps. Use the primary button to start, complete, start the next set or close the last set. Rest starts at completion and ends only on the next action. Finish workout requires confirmation and opens the usual summary on iPhone. An unfinished lift is skipped.

Tap a load or rep value and turn the Digital Crown or use the step buttons. Confirm once to save. Each step changes the load by 0.5 kg in either display unit or the count by one, with at least one repetition. The watch follows the phone language and unit. Each new working weight record on the active watch triggers the shared fireworks, a success haptic and optional spoken weight. With Reduce Motion the trophy remains visible without particles.

Offer optional Apple Health recording when the watch opens an active workout. Ask before starting because watchOS runs a single workout session. Record indoor traditional strength across sets and rests until finish, with live heart rate and active calories when available. A synced discard discards the open builder. Sensor readings stay out of BoFit files and messages. Logging remains usable without permission. Keep seconds in the phase clock even when watchOS limits the refresh rate. A live session supports Always On within system and device limits. See [watch recording and acceptance](specs/0.5.1.md).

The phone keeps the authoritative log. Both devices derive elapsed time from phase timestamps. After the initial sync the watch can operate on the current exercise offline, queue changes locally and retry on reconnect. Conflicting phone changes take precedence and the watch explains when it discards outdated input. See the [companion specification](specs/0.5.0.md) for acceptance and persistence details.

## Before and after a workout

On the muscle selection screen, provide an optional single choice of tired, a little tired, normal or feeling great, and an optional multiline note. Start the clock only when Start workout is tapped.

When no muscles have been chosen, suggest a combination and give its reason. Consider finished workouts that started within the last 42 calendar days, today included, and group them by their set of muscles, ignoring order. The candidates are the groups with at least two workouts; if there is none, every group is a candidate. With no workout in the window there is no suggestion. Suggest the candidate whose most recent workout is the oldest, breaking a tie by the muscles' identifiers, and list its muscles in the order of that group's most recent workout. Show the suggestion as the selected combination, say when it was last trained and that it has rested the longest of the recent combinations. Starting the workout with no explicit choice uses the suggestion. Any explicit choice replaces it. For an explicit choice, show when that combination was last trained across all finished workouts, or that it has not been trained yet. Give the date relative to today by calendar day, followed by the calendar date.

Show the seven days of the calendar week that contains today, starting on the first weekday of the device's calendar. Mark each day on which a finished workout started, mark today, and state the number of workouts this week. Do not mark a day without a workout as missed.

Stop the clock as soon as Finish workout is tapped. On the completion screen, show workout totals and an optional multi-select reflection (felt strong, steady performance, off day, exhausted, too easy). Recovery workout is an independent optional selection. Offer a multiline personal summary. Start both forms empty, accept notes alone, persist typing locally, and allow later edits from history without changing the duration. Export stable choice identifiers and the exact original text.

For each exercise in a finished workout, compare its best completed working set with the best completed working set of the same exercise in every finished workout that started earlier. The best set of a group is the heaviest, then the one with more repetitions, then the later one; if no set in the group has a weight, it is the set with the most repetitions. The workout's best set is a new personal best when an earlier best exists and the new set is heavier, equally heavy with more repetitions, or records a nonnegative load when the earlier best has no recorded weight. Between two sets without weight, more repetitions is a new best. An exercise performed for the first time is not marked. Show each new best with its exercise, weight and repetitions, and the set it beat with that set's date, on the completion screen and in the workout's details.

## Workout flow

- Offer chest and triceps, back and biceps, legs, shoulders and custom muscle combinations. Prioritize recent combinations, drawn from the workouts in the library. Choosing an exercise and setting up equipment counts as preparation.
- Search a bundled catalog by Chinese or English name, equipment label, alias or partial input. Prioritize previously completed movements matching today's muscles. Allow custom exercises. Use one identity across translations.
- Start each exercise with four planned sets. Reps offer 6, 8, 10, 12, 14, 16, 18 and custom positive integers. Accept signed decimal kg or lb for any exercise. Record assistance as a negative load, such as −47 kg for an assisted pull-up. Dumbbells use weight per dumbbell, barbells include the bar, machines use display weight, and bodyweight exercises can omit load. Offer Normal, Easy, Hard, Very easy and Very hard difficulty. A new set starts at Normal.
- Settings and both weight editors share a device preference for kg (default) or lb. Switching converts the visible draft without changing its underlying load or committing a correction. Use the selected unit for references, quick adjustments, frequent loads, sets, records, charts, accessibility and the weekly widget. Store, compare, copy and transfer kilograms at full precision using 1 lb = 0.45359237 kg. Unit changes never revise workouts.
- The weight editor opens with fixed steps of −1, −0.5, +0.5 and +1 before the larger −5, −2.5, +2.5 and +5 steps in the selected unit. Steps apply to the field, use zero for an empty working load and can cross zero. Tap the field or the sign button for the decimal keyboard.
- Show up to five distinct numeric loads from completed sets of this exercise, ordered by frequency, most recent use, then weight. Include completed sets from the current workout. Tapping a frequently used weight saves it and closes the editor. For a catalog exercise without history, randomly choose one editable, labeled reference from a bundled AI-assisted list. Custom exercises without reference values start blank. Prefill a new exercise entry with the load and repetitions of the first completed set of that movement in the most recent finished workout that contains a result. Use that first set even when it was a warm-up. If the exercise has results only in the current workout, use the most recent completed result there. Planned sets after the working set follow its weight and repetitions, and the next set starts from the actual result of the previous one. A change to the working set never alters a completed set. Use 12 repetitions when there is no earlier result.
- Start first set begins exertion. Only Complete set ends exertion and starts rest. Opening or changing the working set's weight, repetitions or difficulty never changes the phase or any timestamp, whether the set is planned, lifting or resting. Start next set accepts the result, ends rest and starts lifting.
- Under the set position, show one segment per set and a hint for the current phase. A finished lifting interval fills its segment as soon as rest starts. Planned segments stay pale. The lifting segment pulses between two intermediate fills, or uses a steady fill with Reduce Motion. Announce the completed count and the lifting set through accessibility.
- Correct the weight or repetitions of any completed set: in the set plan and the finished exercises of the workout in progress, and in the details of a finished workout. A correction changes only that result. It never changes a phase, a timestamp, the timing or another set, and a weight can be cleared only for a bodyweight exercise. A correction to a finished workout saves on Done as a new revision, updates statistics, bests and the widget, and keeps the workout's place in the export ledger, as a reflection edit does.
- Allow adding and skipping sets, finishing an exercise early, moving to the next exercise and repeating a movement as a separate entry. Count only completed sets. Show elapsed rest, without a target, in the app and a local Lock Screen Live Activity if enabled. Persist timestamps and drafts through interruptions.
- The workout's toolbar offers Discard workout in an overflow menu. After confirmation, nothing of the workout in progress is saved, the pre-workout form is empty, the Live Activity ends and no record appears in history. A discard does not change the export ledger.
- The first two slots each have a Warm-up set switch while planned or lifting. Keep warm-up results and their timing in the training log, totals and exports. Use working sets for performance references, personal bests, trends and weekly widget weight records.
- In each working-set card, show the most recent finished workout with working results and the all-time results from finished workouts. For both scopes, show the heaviest working set, using reps to break load ties, and the highest-rep working set, using load to break rep ties. Use recency after both metrics and show the actual pair and completion time. Merge the two labels when one set holds both. When a scope has no recorded load, show its highest-rep set.
- When Complete set starts rest, compare against every earlier numeric working result for this movement, including earlier completed sets in this workout. The first numeric result establishes the baseline. Every strict increase above the maximum starts a fresh full-screen firework animation and ember notice. With Reduce Motion, show the notice and announce the record without fireworks. Reevaluate actual weight entered during rest. Wait for the phone weight editor to close before presenting or announcing the result. Show at most one celebration per set on each device, including when returning during that same rest. History corrections never trigger it.

## Development signing reminder

On launch and on return from the background, check the installed development profiles. If the earliest known expiry is within 48 hours, display the local expiry date and time and explain how to renew by reinstalling through Xcode. A build without a readable development profile continues normally.

## Responsive layout and analysis

Support portrait and both landscape orientations on iPhone 16 Pro Max and later Pro Max generations, and on iPhone Duo's outer and unfolded inner displays. Build with iOS 27.1 SDK or later. Use available dimensions, preserve timers, focus, input, selected session and range across rotation and folding. In short landscape layouts keep the input and keyboard dismissal reachable.

Pin the green action for the current training step to the bottom safe area, outside the scroll viewport. Keep it in reach while scrolling, rotating, folding and editing a note, including above the keyboard. During a workout, place Finish workout beside the green action in the same bar.

Stack active controls, history and sets in narrow workout layouts and use adjacent panes when wide. Stack Insights totals, trend and detail when narrow. In a wide layout put workout detail alongside a larger trend pane. Let form choices wrap, make notes scrollable and put completed totals beside reflection when space permits.

The analysis tab is named Insights in English. Its default range is 30 days, with 7 and 90 days available. Show workout count, completed sets and elapsed time. Draw a bar for each calendar day of the range with the completed sets of the workouts that started on that day, and state the number of days with at least one workout. Show exertion, rest and preparation as a divided bar and sets by primary muscle as meters. Exercise trends show the heaviest working set per workout with reps and difficulty. With two or more points, state the change from the first to the last point of the range in the selected weight unit or reps, with the date of the first point. List the six most recent points and offer the rest on request. Selecting a session reveals its sets, timing, both reflections and its personal bests.

## Local data and settings

Persist session and exercise identities, muscles, sets, weight conventions, timestamps with time-zone information, durations in seconds and both reflections. Full JSON contains every finished session at its latest revision. Incremental JSON contains finished sessions never successfully exported. Save export eligibility only after a successful save. Later revisions to exported workouts appear in full exports. Validate the entire import before mutation, restore definitions, deduplicate by ID, apply newer revisions, mark imported records exported, and default absent reflection fields to empty.

History groups workouts by the month in which they started, newest first. Delete a workout by swiping its row to the left or from the overflow menu of an open workout. The confirmation names what is removed and, when the workout was never exported, says so. Deleting removes the workout, its sets, timing and reflections from the local library and cannot be undone. It also removes the workout from the export ledger and ends a pending post-workout reflection for it. Keep exercise definitions. The library must load after the next launch. A deleted workout is absent from every later export, and importing a file that contains it adds it again and marks it exported. Muscle combinations offered on Train come from the remaining workouts.

In the exercise picker, delete a custom exercise by swiping it to the left. Offer this only while no workout, finished or in progress, uses the exercise. Bundled exercises cannot be deleted.

Localize UI, charts, form choices and accessibility in Simplified Chinese, English, Korean and Japanese. Follow the system with a manual override and Simplified Chinese fallback. Provide system (default), light and dark appearance. Settings includes an About section that shows the app version and states that BoFit works offline and explains the watch sync and optional Apple Health recording. Maintain English repository instructions, current and historical specs and generated change records using the BoLearn conventions.

## Date-range export and model upgrades

Settings offers full, incremental and inclusive date-range JSON export. Select the start and end day, preview the number of matching finished workouts, and save. The date-range filter uses workout start time, including both calendar days in the device time zone shown on the form. The file records both dates and that zone. Previously exported workouts are eligible. Only a successful save advances the ledger for the specific workouts in the file.

The local library and public archive have independent format versions and document types. The current local library and archive are both format version 2. Use optional fields with defaults for compatible additions. Breaking changes advance the relevant version and pass through a small explicit migration during load. Before replacing an older local file, validate the migrated structure and retain a byte-for-byte backup of the old file. Unsupported newer versions stop loading without replacing local data. Unknown optional keys can be read by the current version; any future field requiring lossless round-trip in older clients needs a format-version change.

## Acceptance

1. Preserve the pre-workout selection, multiple post-workout selections, independent recovery choice and a two-line note in history and JSON. Also accept text alone and two skipped forms.
2. Exclude time spent reflecting before and after training. Recover drafts when reopening the app during reflection.
3. Start lifting at 19:00, edit the weight at 19:00:30, tap Complete set at 19:01, edit again at 19:02 and advance at 19:03. Record 60 seconds of lifting and 120 seconds of rest. Completing two of four planned sets yields two results.
4. Exercise portrait and both landscapes on Pro Max and both Duo displays. Rotate with a keyboard open, unfold while typing, fold during rest, and retain chart range and detail selection.
5. Export A, edit its reflection, then finish B. The next increment contains only B. A full export contains updated A and B. Cancel and retry an export, then import twice without duplication.
6. Select one local day and a range crossing a month or daylight-saving boundary. Include workouts from each end day, exclude the following midnight, and preview the same count as the file contains. Cancel a range export and verify the ledger is unchanged. Load v1 data with missing reflection fields, verify its migration backup, and reject future versions without rewriting them.
7. With no history, Train shows no suggestion and Start workout is unavailable until muscles are chosen. After two chest and triceps workouts and two back and biceps workouts on different days, the combination trained longer ago is suggested with its date, and one tap starts it.
8. A single leg workout within the window is not suggested while two other combinations each have two workouts. With only that one workout in the window, it is suggested.
9. The current week marks each day with a finished workout and today, and states the number of workouts this week. A day without a workout is not marked as missed.
10. During a set, apply +1 kg and +0.5 kg to 60 kg to reach 61.5 kg, then apply −1 kg and −0.5 kg to return to 60 kg. A −1 kg step from 0.5 kg gives −0.5 kg. Select a frequently used weight and verify the set keeps lifting.
11. Start a workout by mistake, discard it and confirm. Train returns to the ready state, history is unchanged and the count of workouts ready for incremental export is unchanged.
12. Finish a workout whose bench press is heavier than in every earlier workout. The completion screen and the details show it as a new best with the earlier set and its date. An exercise done for the first time is not marked.
13. Over a range with workouts on several days, Insights draws a bar for each day, states the number of training days, and states the change of an exercise trend from its first point with that point's date.
14. Delete an exported workout from history by swiping. It disappears from history, Insights and full export, the incremental count does not change, and the app loads its library after a relaunch. Import the earlier export file: the workout returns and is marked exported.
15. Delete a workout that is waiting for its post-workout reflection. Train returns to the ready state.
16. A custom exercise used by a workout offers no delete action. After that workout is deleted, the exercise can be deleted and no longer appears in search.
17. In all four interface languages and both appearances, no label is truncated on iPhone 17 Pro Max in portrait, and every control keeps a 44-point target at the largest standard text size.
18. Set the first set to 45 kg × 12 and complete it. The next set starts at 45 kg × 12, and the later planned sets show the same values.
19. Correct a completed set to 8 repetitions while the next set rests: the rest clock keeps running and the working set keeps its values. Correct a set of a finished workout in History: the details, bests and Insights show the new value and the workout's duration is unchanged.
20. On both Duo displays in portrait and both landscapes, scroll Train, an active workout and its summary. Start workout, the current set action, Finish workout and summary Done remain reachable without scrolling back. Type into a workout note and reach the pinned action above the keyboard.

21. Enter 100 lb, confirm and reopen in kg. The display shows 45.36 kg. Switch back to lb and verify 100 lb and a saved value of 45.359237 kg. Reload and check that the same preference applies to the chart and previous sets.
22. With a 55 kg working maximum, complete 60, 65 and 65 kg. Verify a new full-screen burst for each increase and none for the tie. The next action remains tappable throughout.

## Interface family

Follow BoFit's own [interface design contract](DESIGN.md), which adapts the BoLearn 0.4 tokens and components to iPhone touch, Dynamic Type and responsive layouts. Build screens from its shared components and take every color, type style, radius and spacing value from its tokens. Workout, Insights, history, settings and Lock Screen presentations use consistent semantic tokens. Rest starts only from Complete set. Preserve iPhone touch target sizes and responsive system navigation.

## Chinese input acceptance

The native iPhone Simplified Chinese Pinyin keyboard must support marked text and candidate selection in the workout notes and exercise search. Users can search by the Chinese exercise name, record multiline notes with Chinese punctuation, English labels and numbers, and recover the exact submitted text from local history and exported JSON.

## Weekly Home Screen widget

Offer small and medium widgets for the current Monday-to-Sunday week in the device time zone. Display completed workout count, total elapsed time and trained days. Show the most recent new weight maximum when the exercise already had a numeric reference from an earlier finished workout. Tapping the widget opens Insights on its matching This week range. Full requirements and acceptance scenarios are in the [0.3.0 specification](specs/0.3.0.md).

The exercise catalog includes separate wide-grip and close-grip fixed EZ-bar curls, with total bar weight and independent histories.

## Copy a finished workout

The completion summary and workout details offer one-tap clipboard JSON for the selected finished session, including current reflections, recorded measurements, timings and ordered set states and warm-up flags. Copying leaves the file export ledger intact. See the [clipboard specification](specs/0.3.2.md).

See the [0.4.0 specification](specs/0.4.0.md) for the workout and development-signing acceptance scenarios and data compatibility.
