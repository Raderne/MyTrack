// Desk Breaks module. The rest of the app reaches it only through [breaksModule].
import 'package:flutter/widgets.dart';

import '../core/module.dart';
import '../core/ph.dart';
import '../core/system.dart';
import '../core/theme.dart';
import 'logic.dart';
import 'screens.dart';
import 'store.dart';
import 'tabs.dart';

final Module breaksModule = Module(
  name: 'Desk breaks',
  tab: 'Breaks',
  icon: Ph.personSimple,
  iconOn: PhFill.personSimple,
  tone: orange,
  store: Listenable.merge([desk, breaksView, fullScreenOk]),
  init: desk.init,
  sync: desk.sync,
  // ignore: prefer_const_constructors
  page: (_) => BreaksPage(),
  today: (_) => [(TodayRank.now, breaksToday(() => _show(0)))],
  stats: (_) => [breaksStats()],
  settings: (
    'Break reminders',
    (context) => BreakSettings(
      onSchedule: () {
        Navigator.pop(context);
        _show(2);
      },
    ),
  ),
  backup: BackupHooks(
    key: 'breaks',
    save: desk.toBackup,
    check: Desk.checkBackup,
    restore: desk.fromBackup,
    describe: Desk.describeBackup,
  ),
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

/// Opens the Breaks tab on [view]: 0 Today, 1 Moves, 2 Schedule.
void _show(int view) {
  breaksView.value = view;
  showModule(breaksModule);
}
