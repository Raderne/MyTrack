import 'package:flutter/widgets.dart';

/// One self-contained feature of the app (Bad Habits, Desk Breaks, …). The shell only talks to a module
/// through this, so a finished module never has to change when another one is added.
class Module {
  const Module({
    required this.name,
    required this.init,
    required this.sync,
    required this.home,
    required this.open,
    this.icon,
    this.status,
  });
  final String name;

  /// Loads the module's data. Runs behind the splash.
  final Future<void> Function() init;

  /// Reschedules the module's notifications; called once the notification plugin is ready.
  final void Function() sync;

  /// The module's root screen, including its own bottom navigation.
  final Widget Function() home;

  /// Handles a `mytrack://…` deep link if it's this module's; returns whether it did.
  final bool Function(BuildContext context, Uri uri) open;

  /// Shown in the module switcher; [status] is a one-line summary under the name.
  final IconData? icon;
  final String Function()? status;
}

/// Opens the module switcher. The shell sets this; a module calls it from its own header.
void Function(BuildContext context) openSwitcher = (_) {};
