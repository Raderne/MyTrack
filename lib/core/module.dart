import 'package:flutter/widgets.dart';

import 'theme.dart';
import 'widgets.dart';

/// Where a module's piece of the Today feed sits: [now] pieces (something to act on) come first, then [main].
enum TodayRank { now, main }

/// One self-contained feature of the app (Bad Habits, Desk Breaks, …). The shell builds one app from these pieces:
/// a bottom-bar tab per module, plus a Today feed and a You page made of every module's blocks. A module never
/// knows about another one.
class Module {
  const Module({
    required this.name,
    required this.tab,
    required this.icon,
    required this.iconOn,
    required this.tone,
    required this.store,
    required this.init,
    required this.sync,
    required this.page,
    required this.open,
    this.today,
    this.stats,
    this.settings,
    this.backup,
  });

  /// [name] is how backups call it ("Bad habits"); [tab] labels its bottom-bar tab ("Habits").
  final String name, tab;
  final IconData icon, iconOn;

  /// Its colour everywhere: its tab, its blocks on Today and You.
  final Tone tone;

  /// Rebuilds the shell's screens when the module's data changes.
  final Listenable store;

  /// Loads the module's data. Runs behind the splash.
  final Future<void> Function() init;

  /// Reschedules the module's notifications; called once the notification plugin is ready.
  final void Function() sync;

  /// The module's tab: a [BlockPage], no Scaffold or bottom bar of its own.
  final Widget Function(BuildContext context) page;

  /// Handles a `mytrack://…` deep link if it's this module's; returns whether it did. The shell then shows its tab.
  final bool Function(BuildContext context, Uri uri) open;

  /// Its blocks on the Today feed and, for its stats, on You.
  final List<(TodayRank, Block)> Function(BuildContext context)? today;
  final List<Block> Function(BuildContext context)? stats;

  /// Its row on You ("Habit settings") and the page that row opens.
  final (String, WidgetBuilder)? settings;

  /// How the module's data goes into a backup file and comes back (core/backup.dart). Null: not backed up.
  final BackupHooks? backup;
}

/// One module's part of a backup file: a JSON map under `modules.<key>`, carrying its own `version`.
class BackupHooks {
  const BackupHooks({
    required this.key,
    required this.save,
    required this.check,
    required this.restore,
    required this.describe,
  });

  /// The section's name in the file. Never change it, or old backups stop restoring.
  final String key;

  /// Everything the module stores, as JSON-ready values.
  final Future<Map<String, Object?>> Function() save;

  /// Throws if [restore] couldn't take this section; runs on every section before anything is written.
  final void Function(Map<String, Object?> section) check;

  /// Replaces all of the module's data with a section [check] passed.
  final Future<void> Function(Map<String, Object?> section) restore;

  /// "3 habits · 142 slips"
  final String Function(Map<String, Object?> section) describe;
}

/// Brings [m]'s tab to the front. The shell sets it; a module's Today piece uses it to link to its tab.
void Function(Module m) showModule = (_) {};
