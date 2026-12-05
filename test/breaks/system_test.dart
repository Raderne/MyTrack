import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/breaks/logic.dart';
import 'package:mytrack/breaks/store.dart';
import 'package:mytrack/breaks/system.dart';
import 'package:mytrack/core/system.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// The reminder plan resyncs diff against: ids must be stable and unique, or every resync reschedules everything.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('plan: stable unique ids, follow-ups, logged and paused breaks left out, capped', () async {
    await desk.init(path: '${Directory.systemTemp.createTempSync('plan').path}/t.db', tick: false);
    final now = DateTime(2026, 12, 7, 8).millisecondsSinceEpoch; // a Monday, before work
    final plan = planBreaks(desk, now);

    expect(plan.map((b) => b.id).toSet().length, plan.length, reason: 'unique ids');
    expect(plan.every((b) => b.id >= breakIds.$1 && b.id < breakIds.$2), isTrue);
    expect(plan.length, lessThanOrEqualTo(150));
    final first = plan.first;
    expect(DateTime.fromMillisecondsSinceEpoch(first.when), DateTime(2026, 12, 7, 9, 50));
    expect(plan[1].title, 'Still sitting?');
    expect(plan[1].when, first.when + 5 * minute);

    // Logging the first break drops it and its follow-up; every other reminder keeps its id.
    await desk.logBreak(first.slot, done: true, secs: 60);
    final after = planBreaks(desk, now);
    expect(after.any((b) => b.slot == first.slot), isFalse);
    expect(
      after.map((b) => b.id).toSet(),
      plan.skip(2).map((b) => b.id).toSet().intersection(after.map((b) => b.id).toSet()),
    );
    expect(after.first.id, plan[2].id);

    // Pausing until tomorrow leaves today out.
    await desk.setPref('pausedUntil', DateTime(2026, 12, 8).millisecondsSinceEpoch);
    expect(planBreaks(desk, now).every((b) => b.when >= DateTime(2026, 12, 8).millisecondsSinceEpoch), isTrue);
  });

  test('ids: a break, its follow-up and a snooze in the same minute never collide', () {
    final t = DateTime(2026, 12, 7, 10).millisecondsSinceEpoch;
    expect({breakId(t, 0), breakId(t, 1), breakId(t, 2), breakId(t + minute, 0)}.length, 4);
  });
}
