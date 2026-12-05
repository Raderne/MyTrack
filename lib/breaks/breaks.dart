// Desk Breaks module. The rest of the app reaches it only through [breaksModule].
import 'package:flutter/widgets.dart';

import '../core/module.dart';
import '../core/ph.dart';
import '../core/system.dart';
import 'logic.dart';
import 'screens.dart';
import 'store.dart';
import 'tabs.dart';

final Module breaksModule = Module(
  name: 'Desk breaks',
  tab: 'Breaks',
  icon: Ph.personSimple,
  iconOn: PhFill.personSimple,
  store: Listenable.merge([desk, breaksView, fullScreenOk]),
  init: desk.init,
  sync: desk.sync,
  // ignore: prefer_const_constructors
  page: (_) => BreaksPage(),
  today: (context) => breaksToday(context, () {
    breaksView.value = 0;
    showModule(breaksModule);
  }),
  stats: breaksStats,
  settings: breaksSettings,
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
