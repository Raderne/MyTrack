# Changelog

All notable changes to MyTrack are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.5.0] - 2026-12-25

### Added

- Meet Wick and the Murk on the Habits tab. Wick is a little lantern who pushes the dark back with a match, and the light ends exactly where your gap is on the way to your best. A slip blows his light out, except for one ember. Pass your best and you see what the Murk really is: a dust bunny.
- Wick on the other screens too: his light and the Murk's eyes in the habits on Today, a flame on your running gap in a habit's page, his light on You, and a scene after you log a slip.

### Changed

- With several habits, the one nearest its best gets the whole scene and the others show how far their light has come.
- After a short gap the app is kinder: no red screen, just one ember still lit and your next gap already started.
- Home-screen widgets in the app's new look: the whole widget fills up toward your best, turns rose for the first hour after a slip and bright lilac once you're past your best. Bigger numbers and a bigger hand button, and widgets you already placed change by themselves.
- The ring widget is now a clock, and "all habits" shows each habit as a block sized to fit.

### Removed

- Dr. Layla. Wick has taken over.

### Fixed

- With two widgets of the same kind, adding or changing one stopped the other from updating for up to half an hour.

## [1.4.0] - 2026-12-25

### Changed

- A new look for the whole app: every part has its own colour (lilac for habits, orange for breaks), one big number to read at a glance, larger text and more room.
- Today shows the next break and your habits as large blocks; a habit's block fills up on the way to your best.
- Habit and reminder settings, and backup, open as pages of their own from You.
- Friendlier words: "gaps" instead of intervals, and no more "pass" and "fail".
- Desk Breaks: when a timed move is over, the next one starts by itself, and the last one finishes the break.
- Desk Breaks: the get-ready countdown only comes between two timed moves, not before or after reps.

### Fixed

- A habit's page counted the moment its clock started as a slip, so it showed one too many.

## [1.3.0] - 2026-12-15

### Added

- Desk Breaks: "All" under Schedule › Moves per break, so every move in your rotation comes up in every break. Before, a break picked at most 5.

### Changed

- Desk Breaks: the full-screen reminder is now one big round Start button, with the break's length under it. The ring around it is split by move. The move list and Shuffle are gone from the reminder; the moves show once the break starts. It gives two short buzzes as it opens, when "Vibrate with reminder" is on.

### Fixed

- Reminders no longer pile up after the phone was switched off: on start-up only the latest missed reminder of each kind comes, and none for a break already missed (over 30 min). A break reminder left unanswered also clears itself after 30 min.
- Desk Breaks: "1 break a day" instead of "1 breaks a day".

## [1.2.0] - 2026-12-05

### Added

- Desk Breaks: a countdown between moves to get into position (10 s by default; Off to 30 s under Schedule › Get ready between moves). "Start now" skips it.
- Desk Breaks: beeps for the last 3 seconds of a hold or a get-ready countdown, with a longer beep at zero. They play on the media volume and can be turned off under You › Countdown beeps.

### Changed

- Faster and lighter: opening the app and changing a break setting now only reschedule the reminders that changed, instead of rebuilding all of them (that took several seconds of work on every open). The splash screen is shorter.
- Bad Habits streak widget: rose with a "… to go" line while the habit still has time left to beat its bar, back to indigo once it's beaten.

### Fixed

- Desk Breaks: the full-screen reminder now opens over the lock screen as soon as it fires, instead of staying behind it. When Android 14+ hasn't allowed full-screen notifications for MyTrack, Breaks › Today and You show an "Allow full-screen reminders" card that opens the right switch in Settings.

## [1.1.0] - 2026-11-29

### Added

- Desk Breaks: reminders to get up and move during work hours. Includes a guided break with a timer for holds, a full-screen reminder that works like an alarm (Start, Snooze 10 min, Skip), editable moves you can drag into the order every break follows, and a schedule with interval, work days, hours and a lunch pause. The default moves are push-ups, sit-ups, an ab workout, shoulder push-ups and a 1-minute horse stance.
- One app instead of separate modules. A new Today tab shows the next break, your habit clocks and today's breaks together, and the bottom bar has Today, Habits, Breaks and You. You collects both modules' stats and settings, including a new weekly chart of your breaks. Habit interval stats now open from the pass-rate card on You.
- Backup and restore: You › Backup saves everything to one file with Android's Save as… dialog, and restores it after showing what the file holds against what's on the phone. You can restore one module or both, and Undo restore brings your previous data back for 7 days. Android's own nightly Google backup now explicitly includes both databases.

## [1.0.6] - 2026-10-18

### Added

- Dr. Layla, a pixel-art doctor, on the Habits screen. She cheers when every habit has beaten its bar, gives a thumbs up when some have, and wags her finger when none have yet. Tap her to see the STOP sign.

## [1.0.4] - 2026-10-18

### Fixed

- Home-screen widgets showed "Add a habit in MyTrack" and an empty habit picker even with habits, and no notifications were sent: release builds were missing the notification icon, so setup failed before any widget data was saved.

## [1.0.3] - 2026-10-18

### Fixed

- Ring, streak and quick-log widgets added before you have any habits show "Add a habit in MyTrack" instead of sample numbers that never update.

## [1.0.2] - 2026-10-09

### Changed

- Updates download inside the app with a progress bar and open Android's installer directly, instead of going through the browser.
- Releases ship one APK per CPU architecture (under 20 MB each instead of one 50 MB file); the app downloads the one that fits the phone.

## [1.0.1] - 2026-10-09

### Fixed

- The streak and quick-log home-screen widgets can now be added instead of failing with "Couldn't add widget".
- The ring, streak and quick-log widgets always ask which habit to show when you add them; change it later from the widget's settings.

## [1.0.0] - 2026-10-08

First Android release of the bad-habit interval tracker.

### Added

- Track habits as intervals between slips: each interval must beat your best so far, or (set in Settings) the one right before it.
- Habit detail with a live clock, interval chart and history; log a slip with optional triggers and a note.
- Stats: pass rate, fails, slips this week and the last 8 intervals per habit.
- Notifications when you beat your bar, 30 minutes before you would, and an optional 9:00 daily summary.
- Four home-screen widgets: ring, streak, quick log, and all habits with tap-to-log.
- Delete a habit, export history as CSV, and reset all intervals.
- Update check against GitHub releases, with the installed version shown in Settings.
