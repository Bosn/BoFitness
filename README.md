# BoFit

**English** · [简体中文](README-CN.md)

BoFit is an offline strength training log for iPhone. It remembers what you lifted last time and measures how much of each workout you spend preparing, lifting and resting. Your iPhone stores the log. The optional Apple Watch companion keeps the current exercise and pending edits. No account is required.

## A workout in BoFit

<p>
  <a href="docs/screenshots/train.png"><img src="docs/screenshots/train.png" width="200" alt="Train suggests legs and shows when they were last trained"></a>
  <a href="docs/screenshots/rest.png"><img src="docs/screenshots/rest.png" width="200" alt="The rest timer runs beside the completed set's weight and reps"></a>
  <a href="docs/screenshots/insights.png"><img src="docs/screenshots/insights.png" width="200" alt="Insights shows workout totals, training days and a machine leg curl weight trend"></a>
  <a href="docs/screenshots/history.png"><img src="docs/screenshots/history.png" width="200" alt="Workout history groups sessions by month with the muscles trained and the results of each workout"></a>
</p>

These iPhone simulator screenshots use fictional workouts. Select an image to view it at full size.

- **Choose today's muscles.** See which of your recent muscle combinations has had the longest break, along with its last workout date. Pick another combination or add a note about how you feel before starting.
- **Log one set at a time.** BoFit starts a returning exercise with the weight and reps from the first recorded set of its previous workout. Compare the previous workout and all-time bests while you log each set. Mark either of the first two sets as a warm-up. Tap **Complete set** to fill its progress segment and start rest. A new working weight record gets a brief firework burst. You can correct a weight or rep count later and keep the original timing. The Lock Screen can show elapsed rest between sets.
- **See what changed.** History keeps the individual sets, session notes and personal bests. Insights breaks down preparation, lifting and rest, charts activity over 7, 30 or 90 days, and shows how the heaviest set of each exercise changed across workouts.
- **Take your records with you.** Copy one finished workout as JSON, export your full history, or select new workouts or a date range. Full exports include corrections and the latest notes. Import a backup to restore your log.

## Install from source

On a Mac with Xcode 27.1 or later, clone BoFit and open its Xcode project.

```sh
git clone https://github.com/Bosn/BoFitness.git BoFit
cd BoFit
open BoFit.xcodeproj
```

**Try it in the simulator**

1. In the Xcode toolbar, select the **BoFit** scheme, then choose an iPhone simulator as the destination. The supported layouts cover iPhone 16 Pro Max and later Pro Max models, plus both iPhone Duo displays.
2. Press **⌘R** to build and launch the app. On the **Train** tab, choose a muscle group and tap **Start workout**.

**Install on your own iPhone**

1. In **Xcode → Settings → Apple Accounts**, add your Apple Account. In the project navigator, select the blue **BoFit** project. Under **Signing & Capabilities**, enable **Automatically manage signing** and select your team for the **BoFit**, **BoFitActivity** and **BoFitWatch** targets.
2. Connect and unlock your iPhone, trust the Mac if prompted, and choose the iPhone as the run destination. If prompted for Developer Mode, enable it in **Settings → Privacy & Security → Developer Mode** on the iPhone, restart, unlock and confirm.
3. Press **⌘R** in Xcode to install and launch BoFit. The installation guide covers signing identifiers, Personal Team renewal and updating an existing installation. [Personal iPhone installation guide](docs/INSTALL_ON_IPHONE.md)

**Use Apple Watch**

Open BoFit on your paired watch after starting a workout and choosing an exercise on iPhone. Complete a set to start rest, then start the next set directly on the watch. Tap weight or reps, turn the Digital Crown and confirm. Each weight step is 0.5 kg. Scroll down to finish the workout or disable spoken records. Pending edits sync on reconnection. Conflicting phone edits take precedence.

For heart rate and active calories, end any workout in Apple's Workout app first. Choose **Start recording** on the watch in BoFit and allow Health access. BoFit keeps recording through rests and exercise changes and saves the strength workout to Apple Health on finish. If the phone is offline, finish on the watch. **Skip** keeps the set controls available. The clock displays seconds. Wrist-down updates depend on Always On and watchOS.

The interface supports English, Simplified Chinese, Japanese and Korean. Choose the language, appearance and weight unit in **Settings**. Switch between kg and lb in the weight editor at any time. Exports always use kg.

To put your current training week on the Home Screen, open BoFit once, touch and hold the Home Screen, choose **Edit → Add Widget**, and search for **BoFit**. The small and medium **Weekly training** widgets show workouts, time and training days since Monday. Tap the widget to open that week in Insights.

## Development

Run the following checks on a Mac with Xcode and an iPhone simulator.

```sh
swift test
python3 scripts/check_localizations.py
python3 scripts/changelog.py --check
./scripts/ci/build.sh .build/build.log
./scripts/ci/ui-tests.sh .build/shots
```

To exercise the watch controls, select the **BoFitWatch** scheme, choose a watch simulator and press **⌘U**. The tests run against a fictional bench press session and attach screenshots in all four languages.

The UI tests generate the fictional screenshot tour in `.build/shots/tour/`. Set `BOFIT_SIMULATOR_UDID` to select a QA simulator. On a simulator with the Simplified Chinese Pinyin software keyboard enabled, set `BOFIT_TEST_PINYIN=1` to include native key and candidate selection. Regenerate the String Catalogs after editing translations with `python3 scripts/check_localizations.py --write`.

CI runs on pull requests and pushes to `main`, `work/<topic>` and `release/<version>`. Each run retains its screenshot artifact for seven days. [Product specification](docs/PRODUCT_SPEC.md) · [Specification archive](docs/specs/README.md) · [Contributing](AGENTS.md) · [Changelog](CHANGELOG.md)

## License

[Apache License 2.0](LICENSE)
