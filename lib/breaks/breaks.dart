// Desk Breaks module. The rest of the app reaches it only through [breaksModule].
import 'package:flutter/widgets.dart';

import '../core/module.dart';
import '../core/ph.dart';
import 'logic.dart';
import 'screens.dart';
import 'store.dart';
import 'tabs.dart';

final breaksModule = Module(
  name: 'Desk breaks',
  icon: Ph.personSimple,
  init: desk.init,
  sync: desk.sync,
  home: () => const DeskTabs(),
  status: () {
    if (desk.paused) return 'Paused until tomorrow';
    final n = desk.today.next;
    if (n == null) return 'No more breaks today';
    final m = ((n.at.millisecondsSinceEpoch - desk.now) / minute).ceil();
    return m <= 0 ? 'Break time now' : 'Next break in $m min';
  },
  open: (context, u) {
    // mytrack://break?at=<slot ms>[&action=start|snooze|done] — from break reminders and their buttons.
    final at = int.tryParse(u.queryParameters['at'] ?? '');
    if (u.host != 'break' || at == null) return false;
    final moves = desk.slotAt(at)?.$2 ?? movesFor(desk.moves, DateTime.now(), 0, desk.sched.perBreak);
    Navigator.of(context).popUntil((r) => r.isFirst);
    switch (u.queryParameters['action']) {
      case 'start':
        startBreak(context, at, moves);
      case 'snooze':
        snoozeBreak(context, at);
      case 'done':
        desk.logBreak(at, done: true, secs: moves.fold(0, (n, m) => n + m.secs));
      default:
        openReminder(context, at, moves);
    }
    return true;
  },
);
