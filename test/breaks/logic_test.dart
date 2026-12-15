import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/breaks/logic.dart';

void main() {
  const s = Sched(); // every 50 min, 9:00–17:30, lunch 12:30–13:30, Mon–Fri
  final fri = DateTime(2026, 11, 27), sat = DateTime(2026, 11, 28);

  test('breaks fall every interval after work starts and again after lunch', () {
    expect(s.slotsOn(fri).map(clock), ['9:50', '10:40', '11:30', '12:20', '14:20', '15:10', '16:00', '16:50']);
    expect(perDay(s), 8);
  });

  test('no breaks on days off', () {
    expect(s.slotsOn(sat), isEmpty);
    expect(const Sched(days: 0x7F).slotsOn(sat), hasLength(8));
  });

  test('a lunch outside working hours is ignored', () {
    expect(const Sched(lunchStart: 18 * 60, lunchEnd: 19 * 60).slotsOn(fri), hasLength(10));
  });

  test('each break takes the next moves in the rotation, skipping ones turned off', () {
    final ms = [for (var i = 0; i < 5; i++) Move(id: i, name: 'm$i', area: 'Core', amount: 10, on: i != 2)];
    final a = movesFor(ms, fri, 0, 3), b = movesFor(ms, fri, 1, 3);
    expect(a, hasLength(3));
    expect(a.map((m) => m.id).toSet(), hasLength(3)); // no repeats inside one break
    expect([...a, ...b].any((m) => m.id == 2), isFalse);
    expect(movesFor(ms, fri, 0, 3).map((m) => m.id), a.map((m) => m.id)); // same answer every time
    expect(movesFor(ms, fri, 0, 9), hasLength(4)); // never more than the rotation has
    expect(movesFor([], fri, 0, 3), isEmpty);
  });

  test('"All" (0) moves per break is every move in rotation, in the user\'s order', () {
    final ms = [for (var i = 0; i < 9; i++) Move(id: i, name: 'm$i', area: 'Core', amount: 10, on: i != 4)];
    for (var i = 0; i < 4; i++) {
      expect(movesFor(ms, fri, i, 0).map((m) => m.id), [0, 1, 2, 3, 5, 6, 7, 8], reason: 'break $i');
    }
  });

  test('today: done, skipped, missed, next, later', () {
    final slots = s.slotsOn(fri).map((d) => d.millisecondsSinceEpoch).toList();
    final now = slots[3] - 10 * minute; // 11:20
    final v = DayView(s, defaultMoves, [Taken(slots[0], done: true, secs: 120), Taken(slots[1], done: false)], now);
    expect(v.slots.map((x) => x.state), [
      SlotState.done,
      SlotState.skipped,
      SlotState.missed, // 10:40+30 min passed with nothing logged
      SlotState.next,
      ...List.filled(4, SlotState.later),
    ]);
    expect(v.taken, 1);
    expect(v.movingSecs, 120);
    expect(v.pct, closeTo(0.8, 0.001)); // 40 of 50 min gone
  });

  test('the streak counts work days with a break and skips weekends', () {
    final mon = DateTime(2026, 11, 30, 12);
    int at(DateTime d) => DateTime(d.year, d.month, d.day, 10).millisecondsSinceEpoch;
    final log = [
      for (final d in [26, 27]) Taken(at(DateTime(2026, 11, d)), done: true),
    ];
    expect(DayView(s, defaultMoves, log, mon.millisecondsSinceEpoch).streak, 2); // Thu, Fri; today not yet
    log.add(Taken(at(mon), done: true));
    expect(DayView(s, defaultMoves, log, mon.millisecondsSinceEpoch).streak, 3);
  });

  test('formatting', () {
    expect(defaultMoves.map((m) => m.amountText), ['10 reps', '15 reps', '45 s', '8 reps', '1 min hold']);
    expect(countdown(18 * minute + 42000), '18:42');
    expect(countdown(65 * minute), '1:05:00');
    expect(moveList(defaultMoves.take(2).toList()), 'Push-ups, sit-ups');
    expect(schedSummary(s), '8 breaks a day — every 50 min from 9:00 to 17:30, Monday to Friday, none during lunch.');
    expect(dayLabel(fri), 'Friday, Nov 27');
  });

  test("a break that wraps around the rotation still lists its moves in the user's order", () {
    final ms = [for (var i = 0; i < 5; i++) Move(id: i, name: "m$i", area: 'Core', amount: 10)];
    for (var i = 0; i < 20; i++) {
      final ids = movesFor(ms, DateTime(2026, 11, 27), i, 3).map((m) => m.id).toList();
      expect(ids, [...ids]..sort(), reason: "break $i");
    }
    expect(inOrder(ms, [ms[4], ms[1]]).map((m) => m.id), [1, 4]);
  });
}
