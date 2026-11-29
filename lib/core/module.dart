import 'package:flutter/widgets.dart';

/// Where a module's piece of the Today feed sits: [now] pieces (something to act on) come first, then [main].
enum TodayRank { now, main }

/// One self-contained feature of the app (Bad Habits, Desk Breaks, …). The shell builds one app from these pieces:
/// a bottom-bar tab per module, plus a Today feed and a You page made of every module's sections. A module never
/// knows about another one.
class Module {
  const Module({
    required this.name,
    required this.tab,
    required this.icon,
    required this.iconOn,
    required this.store,
    required this.init,
    required this.sync,
    required this.page,
    required this.open,
    this.today,
    this.stats,
    this.settings,
  });

  /// [name] heads its sections on You ("Bad habits"); [tab] labels its bottom-bar tab ("Habits").
  final String name, tab;
  final IconData icon, iconOn;

  /// Rebuilds the shell's screens when the module's data changes.
  final Listenable store;

  /// Loads the module's data. Runs behind the splash.
  final Future<void> Function() init;

  /// Reschedules the module's notifications; called once the notification plugin is ready.
  final void Function() sync;

  /// The module's tab: a scrolling page, no Scaffold or bottom bar of its own.
  final Widget Function(BuildContext context) page;

  /// Handles a `mytrack://…` deep link if it's this module's; returns whether it did. The shell then shows its tab.
  final bool Function(BuildContext context, Uri uri) open;

  /// Its pieces of the Today feed, its stats and its settings on You (each a list of page children).
  final List<(TodayRank, Widget)> Function(BuildContext context)? today;
  final List<Widget> Function(BuildContext context)? stats, settings;
}

/// Brings [m]'s tab to the front. The shell sets it; a module's Today piece uses it to link to its tab.
void Function(Module m) showModule = (_) {};
