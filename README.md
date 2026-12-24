# Topset

A native, fully offline iPhone gym tracker built with SwiftUI and SwiftData. Weights in lb. Work in progress.

**Working now:** exercise library, custom exercises, editable workout days, live logging with crash recovery, and progressive overload targets that explain themselves.

**Next:** rest timer, plate calculator, charts, PRs, history and export.

## Build

Open `Topset.xcodeproj` in Xcode 27 and run. To install on an iPhone, create `Config/Local.xcconfig` (ignored by git):

```
DEVELOPMENT_TEAM = your team ID
TOPSET_BUNDLE_ID = com.yourname.Topset
```

Debug builds accept a `-demo` launch argument, which fills an in-memory database with made-up history.

## Credits

Exercise data and photos: [free-exercise-db](https://github.com/yuhonas/free-exercise-db) (Unlicense).
