// Bad Habits module — FROZEN (see CLAUDE.md). The rest of the app reaches it only through [habitsModule].
import 'package:flutter/widgets.dart';

import '../core/module.dart';
import '../core/ph.dart';
import '../core/theme.dart';
import 'screens.dart';
import 'store.dart';
import 'tabs.dart';

final Module habitsModule = Module(
  name: 'Bad habits',
  tab: 'Habits',
  icon: Ph.listChecks,
  iconOn: PhFill.listChecks,
  tone: lilac,
  store: store,
  init: store.init,
  sync: store.sync,
  // Not const: a const page is the same instance every time, so Flutter would skip rebuilding it on store changes.
  // ignore: prefer_const_constructors
  page: (_) => Home(),
  today: (context) => [for (final b in habitsToday(context)) (TodayRank.main, b)],
  stats: (context) => [passRate(onTap: () => openStats(context))],
  settings: ('Habit settings', (_) => const HabitSettings()),
  backup: BackupHooks(
    key: 'habits',
    save: store.toBackup,
    check: Store.checkBackup,
    restore: store.fromBackup,
    describe: Store.describeBackup,
  ),
  open: (context, u) {
    // mytrack://open?id=N, mytrack://log?id=N — from habit notifications and the home-screen widgets.
    final id = int.tryParse(u.queryParameters['id'] ?? '');
    if (!{'open', 'log'}.contains(u.host) || id == null || store.view(id) == null) return false;
    Navigator.of(context).popUntil((r) => r.isFirst);
    openDetail(context, id);
    if (u.host == 'log') logSlip(context, id);
    return true;
  },
);
