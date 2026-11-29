// Bad Habits module — FROZEN (see CLAUDE.md). The rest of the app reaches it only through [habitsModule].
import 'package:flutter/widgets.dart';

import '../core/module.dart';
import 'screens.dart';
import 'store.dart';
import 'tabs.dart';

final habitsModule = Module(
  name: 'Bad habits',
  init: store.init,
  sync: store.sync,
  home: () => const Tabs(),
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
