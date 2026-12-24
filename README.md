# Topset

A native, fully offline iPhone gym tracker built with SwiftUI and SwiftData. Weights in lb. Work in progress.

**Working now:** exercise library, custom exercises, editable workout days, live logging with crash recovery, set types, pinned notes, progressive overload targets that explain themselves, and JSON backup and restore.

**Next:** rest timer, plate calculator, charts, PRs, history and CSV export.

## Build

Open `Topset.xcodeproj` in Xcode 27 and run. To install on an iPhone, create `Config/Local.xcconfig` (ignored by git):

```
DEVELOPMENT_TEAM = your team ID
TOPSET_BUNDLE_ID = com.yourname.Topset
```

Debug builds accept a `-demo` launch argument, which fills an in-memory database with made-up history.

## Changing the data model

Saved workouts must survive every update. The rules are at the top of `Topset/App/Persistence.swift`, and the tests enforce them: `MigrationTests` opens databases recorded from every earlier version and compares every stored value, and it fails if a model changes without a new recording. The app also copies the database before opening it with a changed model.

## Credits

Exercise data and photos: [free-exercise-db](https://github.com/yuhonas/free-exercise-db) (Unlicense).
