# Topset

A native, fully offline iPhone gym tracker built with SwiftUI and SwiftData. Weights in lb. Work in progress.

**Working now:** exercise library, custom exercises, editable workout days, live logging with crash recovery, set types, pinned notes, progressive overload targets that explain themselves, plates per side with your own starting weights, a rest timer with an optional alarm, workout history with editing and PRs, and JSON backup and restore.

**Next:** charts, weekly sets per muscle and CSV export.

## Build

Open `Topset.xcodeproj` in Xcode 27 and run. To install on an iPhone, create `Config/Local.xcconfig` (ignored by git):

```
DEVELOPMENT_TEAM = your team ID
TOPSET_BUNDLE_ID = com.yourname.Topset
```

Debug builds accept a `-demo` launch argument, which fills an in-memory database with made-up history.

## Plates

Barbells start at 45 lb and Smith machines at 35. Any exercise can have its own starting weight, set from its ••• menu. Sets are stored as totals and plates are worked out from them, so changing a starting weight never changes a past workout.

## Rest timer

Logging a set starts the rest set for that exercise (change it from the exercise's ••• menu). The app saves the time the rest ends, not a running count, so it stays right if the app is closed. iOS holds the alert and draws the Lock Screen countdown, so both work when the app isn't running. No push server or paid developer account is needed.

The alert only vibrates. iOS has no such option for apps, but it does vibrate for any alert with a sound, so Topset's sound is a silent file. One alert is one short buzz of a fixed strength, so Topset sends two, and two more 8 seconds later unless you open the app first. With the app open it plays a haptic pattern instead. Settings lists the phone settings that can stop the vibration.

A Focus can hold back that alert. On iOS 26.1 and later, Settings has "Ring like an alarm", off by default: the rest then ends with a system alarm (AlarmKit), which makes noise, gets through a Focus and silent mode, and works with a free account. Time Sensitive notifications would also get through, but Apple reserves them for paid accounts.

## Changing the data model

Saved workouts must survive every update. The rules are at the top of `Topset/App/Persistence.swift`, and the tests enforce them: `MigrationTests` opens databases recorded from every earlier version and compares every stored value, and it fails if a model changes without a new recording. The app also copies the database before opening it with a changed model.

## Credits

Exercise data and photos: [free-exercise-db](https://github.com/yuhonas/free-exercise-db) (Unlicense).
