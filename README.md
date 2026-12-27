# Topset

**Beat last time.**

## Walkthrough (voice: elevenlabs.io)

https://github.com/user-attachments/assets/dc21999e-02e4-4225-9daa-a0fab088d480

Topset is an iPhone app for logging gym workouts. It works offline, logs a set in one tap, and tells you what to lift next and why.

I love tracking my lifts, and I wanted an app that tells me what to go for next and why. Logging a set takes one tap so it stays out of the way between sets, and all my data stays on my phone. It isn't on the App Store.

## Screenshots

Everything below is **demo data**, made up for these pictures. None of it is a real training log.

| Today | Live workout | Resting |
|:---:|:---:|:---:|
| <img src="docs/screenshots/today.png" width="240" alt="Today screen with the next workout and a Start button. Demo data."> | <img src="docs/screenshots/workout.png" width="240" alt="Smith machine incline press with a target, the reason for it and three sets to log. Demo data."> | <img src="docs/screenshots/resting.png" width="240" alt="Rest countdown under a logged set. Demo data."> |

| Strength | Weekly sets | History |
|:---:|:---:|:---:|
| <img src="docs/screenshots/strength.png" width="240" alt="Estimated 1RM chart for bench press with a Stuck flag. Demo data."> | <img src="docs/screenshots/weekly-sets.png" width="240" alt="Bar chart of weekly sets per muscle. Demo data."> | <img src="docs/screenshots/history.png" width="240" alt="Past workouts grouped by week. Demo data."> |

## Features

- **Logging:** weights and reps are filled in from your target, so a set takes one tap. Last session's numbers are in the same row. Drop sets, sets to failure, warm-ups and effort (reps left in the tank) are optional.
- **Targets:** every exercise gets a weight, reps and a one-line reason.
- **Loose templates:** add, swap, reorder or remove exercises mid-workout, and choose whether to save the change to the template.
- **Rest timer:** starts by itself and shows on the Lock Screen. It ends with a vibration, or with a system alarm if you turn that on.
- **Plates:** shows what to load on each side, with your own bar and machine weights.
- **Exercises:** about 900 built in, plus your own. Weighted, dumbbell (per hand), bodyweight, assisted and timed exercises each follow their own rules.
- **Progress:** estimated 1RM charts, PRs, a Stuck flag, and weekly sets per muscle.
- **Your data:** edit or delete any past set, export a CSV for spreadsheets, and back up or restore everything as JSON. There is no account and no server.

## How the overload logic works

The method is double progression. You pick a rep range and a weight step for each exercise.

1. Keep the weight and add reps until every set reaches the top of the range.
2. Add weight, go back to the bottom of the range, and repeat.

A few rules adjust that:

| What happened | What Topset does |
|---|---|
| Every set at the top, with 3 or more reps left | Adds two steps, but only if your estimated 1RM says you'd stay in the range |
| Every set at the top, but all to failure | Repeats the weight once, then adds |
| Best set below the range, two sessions in a row | Drops the weight, by up to about 20% |
| 3 sessions at one weight with no more reps | Flags it as stuck and offers a deload (about 10%) or a new rep range |
| First time doing an exercise | Suggests nothing. Targets start the session after |

Effort is optional. Without it, plain double progression applies.

### Worked example

Bench press, 3 sets, range 5–8 reps, 5 lb step.

| You did | Next target | The reason the app shows |
|---|---|---|
| 185 lb × 8, 7, 6 | 185 lb × 8, 7, 7 | Last time: 8, 7, 6 at 185 lb. Get one more rep on set 3. When all sets reach 8 reps, the weight goes up. |
| 185 lb × 8, 8, 8 | 190 lb × 5, 5, 5 | All 3 sets hit 8 reps at 185 lb, so add 5 lb and start again at 5 reps. |
| 185 lb × 8, 8, 8 with 3 reps left | 195 lb × 5, 5, 5 | All 3 sets hit 8 reps at 185 lb with 3 or more left. Your estimated 1RM of 234 lb predicts about 6 reps at 195 lb, so take a double jump. |

The sum behind the last row uses the Epley formula, weight × (1 + reps ÷ 30):

- 185 × (1 + 8 ÷ 30) = 234 lb estimated 1RM
- Turned around for 195 lb: 30 × (234 ÷ 195 − 1) ≈ 6 reps, which is inside 5–8, so the double jump is allowed

This table is also a test (`ReadmeExampleTests`), so it can't fall out of step with the code.

The engine is one file, [`OverloadEngine.swift`](Topset/Domain/OverloadEngine.swift). It takes past sessions in and gives a target back, and it knows nothing about the database, the screen or the clock.

## Tech

- Swift 6, SwiftUI, SwiftData and Swift Charts, for iOS 18 and later. No third-party code.
- ActivityKit for the Lock Screen countdown, AlarmKit for the optional alarm (iOS 26.1 and later), and Core Haptics.

| Folder | What's in it |
|---|---|
| `Topset/Domain` | The rules: overload, 1RM, PRs, weekly sets, plates. Plain functions, no database or UI |
| `Topset/Models` | What gets stored |
| `Topset/Workout` | The live workout. Every change goes through `WorkoutFlow`, which saves it to disk straight away |
| `Topset/Rest` | The rest timer and its alerts |
| `Topset/Progress`, `Topset/History` | Charts, PRs, and past workouts |
| `Topset/Backup` | JSON backup and restore, and the CSV |
| `Topset/Design`, `Shared` | Colours, type, buttons, and what the app shares with the Lock Screen |

Some choices worth knowing:

- **Nothing on the Progress tab is stored.** It's worked out from the finished sets each time, so editing a set can't leave an old number behind.
- **The rest timer saves the time the rest ends, not a running count.** It stays right if the app is closed, because iOS holds the alert and draws the countdown.
- **The rest alert plays a silent sound file.** iOS has no vibrate-only option for apps, but it vibrates whenever an alert has a sound.

## Tests

185 tests, run with ⌘U in Xcode or:

```bash
xcodebuild test -project Topset.xcodeproj -scheme Topset -destination 'platform=iOS Simulator,name=iPhone 17'
```

- **The engine** has 43, covering each rule, its edge cases and each kind of exercise.
- **The workout flow** is tested against a real database, including closing it mid-workout and opening it again.
- **Data safety:** the tests open databases recorded by every earlier version and compare every stored value. They fail if a model changes without a new recording. The rules for changing a model are at the top of [`Persistence.swift`](Topset/App/Persistence.swift).
- **The rest timer** gets its clock passed in, so tests can jump ahead to the end of a rest.

All test data is made up.

## Setup

You need a Mac with Xcode 27.

**In the simulator:** open `Topset.xcodeproj`, pick an iPhone and press Run. To see it with demo data, add `-demo` under Product > Scheme > Edit Scheme > Run > Arguments. Demo data stays in memory and isn't part of release builds.

**On your iPhone, with a free Apple ID:**

1. Add your Apple ID in Xcode > Settings > Apple Accounts.
2. Create `Config/Local.xcconfig`. Git ignores this file.

   ```
   DEVELOPMENT_TEAM = your team ID
   TOPSET_BUNDLE_ID = com.yourname.Topset
   ```

3. Plug in your iPhone and turn on Settings > Privacy & Security > Developer Mode.
4. Pick your iPhone in Xcode and press Run.
5. The first time, trust yourself in Settings > General > VPN & Device Management.

A free Apple ID signs the app for 7 days. After that it won't open until you run it from Xcode again. Your workouts stay on the phone as long as you don't delete the app.

## Credits

The exercise names and instructions come from [free-exercise-db](https://github.com/yuhonas/free-exercise-db) by yuhonas and contributors, released under the Unlicense.

Its photos aren't included here because they aren't free to share. Without them, the app shows each exercise's initials.
