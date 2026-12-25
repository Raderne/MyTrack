# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

MyTrack is a set of self-tracking modules in one app. Flutter + SQLite (`sqflite`), **Android only**.

- **Bad Habits** (`lib/habits/`, done, **FROZEN**): interval tracker — every gap between slips must be longer than the bar before it, or it's a fail. Design source: `bad-habits-tracking-app/project/Bad Habits.dc.html` (not in the repo).
- **Desk Breaks** (`lib/breaks/`): timed reminders to stand up and stretch for people who sit at a desk. Design: claude.ai artifact "MyTrack Desk Breaks" (https://claude.ai/artifact/8vGw1LFdTXcRuhSGpLGTR6).
- Module 3: details to come.

## Frozen modules — read before editing

`lib/habits/`, `test/habits/`, `android/.../Widgets.kt` (+ its `res/layout/widget_*.xml`, `res/xml/widget_*_info.xml`) and `tool/widget_previews.py` are the finished Bad Habits module. **Do not edit them** unless the user explicitly asks for a change to Bad Habits in that request; `.claude/settings.json` denies Claude edits there, so such a change means the user lifts that rule first. Baseline: git tag `habits-v1` (`git diff habits-v1 -- lib/habits` shows any drift).

New work goes in a new `lib/<module>/` folder plus one line in `modules` (`main.dart`). If a new module seems to need a change inside a frozen one, the shared piece belongs in `lib/core/` instead — stop and ask rather than reaching in.

## Commands

```bash
flutter run
flutter analyze                                  # CI runs this; must be clean
flutter test                                     # CI runs this
flutter test test/habits/logic_test.dart         # one file
flutter test --plain-name "screens render"       # one test by name
cd android && ./gradlew :app:testDebugUnitTest   # Kotlin widget tests (WidgetsTest.kt)
```

## Architecture

No state-management package. One app, not separate modules to switch between (design: claude.ai artifact "MyTrack Unified Home", option A). `lib/main.dart` is the shell: `main()`, `Shell` (splash → `AppShell`), `Splash`/`AppMark`, the `modules` list, and `AppShell` — one bottom bar: **Today** (every module's `today` pieces, `TodayRank.now` ones first), **a tab per module** (its `page`), **You** (every module's `stats`, then a row to each `settings` page, Backup and restore, App updates). `tab` is the shown tab. `openUri` offers each `mytrack://…` deep link to every module's `open` until one takes it, then shows that module's tab. `AppShell` rebuilds on every module's `store`, so whatever is on screen stays live.

### `lib/core/` — shared by all modules

- `module.dart` — the `Module` contract: `name`/`tab`/`icon`/`iconOn`, `store` (a Listenable), `init`, `sync`, `page`, `open`, its colour `tone`, optional `today`/`stats` pieces (lists of `Block`s) and a `settings` row (label + page); plus `showModule`, which the shell sets so a Today piece can link to its tab. The shell knows modules only through it.
- The look is **Blocks, dark only** (design: claude.ai artifact https://claude.ai/artifact/NyNEKmHuZPtEBqYnuDHtLs, bottom row): each module is one flat colour, screens are full-width blocks with rounded tops stacked on each other, one big number per block, no text under 13px.
- `theme.dart` — neutral tokens, a `Tone` per module (`lilac` = habits, `orange` = breaks) and `Toned`, which hands a tone to the shared buttons and switches below it; `ts` text styles. The font is Archivo through google_fonts: `main()` starts the downloads (one family per weight) and `ts` names those families, so a new weight must be added in both.
- `widgets.dart` — `Block`/`Block.sheet` stacked by `BlockPage` (set `stretch: false` when the last block holds a list; `drawn: true` when the child paints the `pct` fill itself), `Big`, `grid`, `lined`, `LinkRow`, `ToggleRow`, `Primary`, `Pill`, `Segmented`, `Toggle`, `RoundButton`, `Card2`, `Bar`, `Input`, `confirm`, `pageTitle`, `topBar`, `sectionHead`, `page`; `format.dart` (`dayLabel`, `shortDate`, `pad2`, `plural`), `ph.dart` (Phosphor codepoints; fonts in `assets/fonts`).
- `system.dart` — the one notification plugin, `initSystem` (notification + home-widget deep links), `systemReady`, and per-module notification id ranges (`habitIds`, `breakIds`, …), `showOverLock`, `beep`, and the full-screen permission (`fullScreenOk`, `askFullScreen`). A module touches only its own range, so its resync never wipes another module's reminders. New modules add a range here. **`syncRange(range, want)`** is the way to resync: it schedules only what's new or changed and cancels only what's no longer wanted, because flutter_local_notifications rewrites its whole saved list on every single cancel/schedule (rebuilding 150 reminders from scratch was ~5 s of CPU). It builds each payload (link + `#when.tag`) and picks exact or inexact alarms. It needs stable ids per reminder, and asks MainActivity (`mytrack/alarms`) which alarms really exist, since a force stop wipes them while the plugin's list remains.
- `update.dart` — self-updater: checks GitHub `Raderne/MyTrack` latest release and offers its `.apk` (no Play Store); `showUpdate` dialog.
- `backup.dart` — backup files: one JSON envelope (`app`, `format`, `exportedAt`, `appVersion`, `modules.<key>`), each module owning its section through `Module.backup` (`BackupHooks`: `save`, `check`, `restore`, `describe`; sections carry their own `version`). `readBackup` checks every section before anything is written (`BackupError` explains refusals). `applyRestore` sets all current data aside in `undo.json` for 7 days (`undoRestore`). State (`lastBackup`, `undoUntil`) lives in `backup_state.json` next to the databases. Also the `BackupPage` opened from You, the save sheet, `RestorePage`, `RefusedPage`. Android Auto Backup is explicit in `res/xml/backup_rules*.xml` (databases + shared prefs).

### `lib/habits/` — Bad Habits (frozen)

Entry point `habits.dart` (`habitsModule`). Data flows one way:

- `logic.dart` — pure interval rules, no Flutter imports. `Habit.slips` is a list of epoch ms where **the first entry is when the clock started and every later entry is a slip**. `HabitView(habit, now, best:)` derives intervals, bars, outcomes, streak, target. `best` = beat the longest interval so far; otherwise beat the previous one (the `beatBest` pref).
- `store.dart` — global `store` singleton (`ChangeNotifier`) over SQLite file `mytrack.db` (`habits`, `slips`, `prefs` tables; slips cascade on habit delete). Other modules use their own database file, never this one. Every mutation re-reads everything via `_load()`, then calls `sync()`. A 1-second timer updates `now` and notifies, so all clocks redraw. `init(path:, tick: false)` is the test hook.
- `system.dart` — the module's outside effects. `syncSystem` pushes a JSON snapshot to the home widgets on every change and hands every wanted notification to `syncRange` (`habitIds` range); `Store.sync` never runs two at once. Notifications no-op until `systemReady`.
- `tabs.dart` — `Home` (the Habits tab: the habit nearest its bar gets the `Fight`, the others a `habitBlock`; it spots a new slip or a passed bar between rebuilds and plays it once), `habitBlock` (a habit without the fight: its light and who's in the dark; all of them on Today, through `habitsToday`), `passRate` (on You; opens the pushed `Stats` page), `HabitSettings` (opened from You). `icons.dart` holds the icon map (`iconOf`). `screens.dart` holds Detail, slip logging, Result, AddHabit.
- `wick.dart` — Wick and the Murk (design: claude.ai artifact "MyTrack habit fighters", https://claude.ai/artifact/TmZwTf4nH2v5dnUivpPhoh). `assets/wick.json` holds every figure's shapes and keyframes, exported from that canvas; a small player here draws them, so no animation package. `Fight` is one habit's scene (`Look`: first gap, slipped, on the way, past) plus the two one-off `Turn`s (slip, best), `LightPainter` the scalloped fill whose edge is the exact share of the bar, `Drawn` figures on their own (peeking eyes, the empty tab, the flame in Detail, the two `Result` scenes). Nothing moves while `store.ticking` is false (tests) or when the phone has animations off.
- `habits.dart` — handles `mytrack://open?id=N` / `mytrack://log?id=N` from habit notifications and widgets.

### `lib/breaks/` — Desk Breaks

Entry point `breaks.dart` (`breaksModule`); same one-way shape as habits.

- `logic.dart` — pure. `Sched.slotsOn(day)`: a break every `every` min **after** work starts and again after lunch (9:00 start → first break 9:50), never inside lunch or after work. `movesFor(moves, day, i, n)` walks the in-rotation moves deterministically and returns each break's picks in the user's order, so a reminder and its break screen agree without storing picks. `DayView` gives today's slots (done/skipped/missed after 30 min/next/later), tallies and streak (work days with ≥1 break).
- `store.dart` — `desk` singleton over its own `breaks.db` (`moves` ordered by `pos`, the user's drag order; `breaks` keyed by slot time; int `prefs`). Seeds the 5 default moves on create; v2 added `pos`.
- `system.dart` — `planBreaks` (pure) lists the next 8 days of unlogged, unpaused slots (+5 min follow-ups, a pending snooze), capped at 150, each with a stable `breakId` (minute × kind); `syncBreaks` hands them to `syncRange`. `Desk.sync` waits 400 ms after the last change and never runs two at once. Absolute UTC times, so no tz setup. Opening the app rolls the window forward.
- `tabs.dart` — `BreaksPage` (the Breaks tab; `breaksView` picks Today / Moves / Schedule), `_NextBreak`, `breaksToday`, `breaksStats` (week chart), `BreakSettings` (opened from You: reminder toggles; *when* reminders come stays in Schedule). `screens.dart` (BreakRun, Reminder, MoveEdit), `icons.dart` (`areaIcon`).
- Links: `mytrack://break?at=<slot ms>[&action=start|snooze|done]` (`initSystem` appends `action` for notification buttons). No action → the full-screen `Reminder`, which calls `showOverLock` (MainActivity `mytrack/lock` channel) only while it's open.

### Dart ↔ Kotlin duplication

`android/app/src/main/kotlin/com/mytrack/mytrack/Widgets.kt` renders four home-screen widgets (Ring, which now draws a clock; Streak, Quick, List) from the JSON written by `widgetState()` in `habits/system.dart`, and refreshes itself each minute. It **re-implements the interval/status/format logic from `habits/logic.dart`** and hardcodes colors and icon codepoints (the Blocks look). Changing rules, copy, the JSON shape, colors, or widget class names must be mirrored on both sides (`_widgets` list in `habits/system.dart` names the providers). Never rename the widget classes: Android drops widgets users already placed. `Look` is a habit's state (first gap, slipped within the hour, on the way, past the bar) and decides the colours; sizes that depend on the widget's height come from its options (`rows`, `SHORT`).

Widget-picker preview PNGs are regenerated with `tool/widget_previews.py` (see its header; needs Chrome and a connection for the fonts).

## Tests

Tests mirror `lib/`: `test/app_test.dart` (shell), `test/core/`, `test/habits/`, `test/breaks/` (logic, plus every screen on a temp `breaks.db`).

- `habits/logic_test.dart` / `core/update_test.dart` — pure logic.
- `habits/screens_test.dart` — sets `store.habits` in memory (no DB) and pumps every screen at 360×760 to catch layout overflows.
- `habits/wick_test.dart` — the fight in every state, and what plays after a slip or a new best; sets `store.ticking` itself.
- `habits/live_update_test.dart` — real store on a temp SQLite file via `sqflite_common_ffi`; DB IO must run inside `t.runAsync`.

## Releases

Pushing a `v*.*.*` tag on `develop` triggers `.github/workflows/release.yml`: checks the tag matches `pubspec.yaml` `version:`, runs analyze + tests, builds a release-signed APK (rejects debug-signed) and publishes it with notes extracted from `CHANGELOG.md` by `scripts/changelog-section.mjs`. Per release: move `[Unreleased]` notes under `## [X.Y.Z] - date`, bump `version: X.Y.Z+N` (`+N` must always increase). Signing setup is in `README.md`.

## Conventions

Code is deliberately minimal and terse; deliberate shortcuts are marked with `// ponytail:` comments naming the ceiling. Match that style.
