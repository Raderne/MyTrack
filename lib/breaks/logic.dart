// Desk Breaks rules: when breaks fall, which moves each one gets, and today's tallies. No Flutter imports.
import 'dart:math';

const minute = 60000, day = 24 * 60 * minute;

/// One exercise. [timed] moves last [amount] seconds; the rest are [amount] reps.
class Move {
  const Move({
    this.id = 0,
    required this.name,
    required this.area,
    this.timed = false,
    required this.amount,
    this.how = '',
    this.on = true,
  });
  final int id, amount;
  final String name, area, how;
  final bool timed, on;

  Move copy({String? name, String? area, bool? timed, int? amount, String? how, bool? on}) => Move(
    id: id,
    name: name ?? this.name,
    area: area ?? this.area,
    timed: timed ?? this.timed,
    amount: amount ?? this.amount,
    how: how ?? this.how,
    on: on ?? this.on,
  );

  /// "10 reps", "45 s", "1 min hold"
  String get amountText => !timed
      ? '$amount reps'
      : amount % 60 == 0
      ? '${amount ~/ 60} min${area == 'Legs' ? ' hold' : ''}'
      : '$amount s';

  /// Rough time it takes: holds as written, about 3 s a rep.
  int get secs => timed ? amount : amount * 3;
}

const areas = ['Chest', 'Core', 'Shoulders', 'Legs', 'Back', 'Arms', 'Full body'];

const defaultMoves = [
  Move(
    name: 'Push-ups',
    area: 'Chest',
    amount: 10,
    how: 'Hands under your shoulders, body in one straight line. Lower your chest to a fist above the floor, push back up.',
  ),
  Move(
    name: 'Sit-ups',
    area: 'Core',
    amount: 15,
    how: 'Knees bent, feet flat. Curl up until your chest meets your knees, then roll back down slowly.',
  ),
  Move(
    name: 'Ab workout',
    area: 'Core',
    timed: true,
    amount: 45,
    how: '20 s of crunches, then hold a plank for the rest. Keep your hips level and breathe.',
  ),
  Move(
    name: 'Shoulder push-ups',
    area: 'Shoulders',
    amount: 8,
    how: 'Hips high in an upside-down V. Bend your elbows to bring the top of your head toward the floor, press back.',
  ),
  Move(
    name: 'Horse stance',
    area: 'Legs',
    timed: true,
    amount: 60,
    how:
        'Feet wider than your shoulders, toes forward. Sink until your thighs are close to level, back straight, '
        'fists at your chest. Breathe and hold.',
  ),
];

/// The break schedule. Times are minutes after midnight; [days] has bit 0 for Monday … bit 6 for Sunday.
class Sched {
  const Sched({
    this.every = 50,
    this.days = 0x1F,
    this.start = 9 * 60,
    this.end = 17 * 60 + 30,
    this.lunchStart = 12 * 60 + 30,
    this.lunchEnd = 13 * 60 + 30,
    this.perBreak = 3,
  });
  final int every, days, start, end, lunchStart, lunchEnd, perBreak;

  bool workday(DateTime d) => days >> (d.weekday - 1) & 1 == 1;

  /// Break times on [d]'s date: one every [every] minutes after work starts and again after lunch, never inside lunch
  /// or after work ends. You've just sat down at 9:00, so the first break is at 9:50, not 9:00.
  List<DateTime> slotsOn(DateTime d) {
    if (!workday(d)) return [];
    final lunch = lunchStart < lunchEnd && lunchStart > start && lunchEnd < end;
    final runs = lunch ? [(start, lunchStart), (lunchEnd, end)] : [(start, end)];
    return [
      for (final (a, b) in runs)
        for (var m = a + every; m <= b; m += every) DateTime(d.year, d.month, d.day, m ~/ 60, m % 60),
    ];
  }
}

/// Days since 1970 for [d]'s calendar date, free of DST.
int dayNo(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ day;

/// The moves for break [i] of the day [d]: walks the rotation so each break starts where the last left off.
/// Deterministic, so the notification and the break screen agree without storing anything.
List<Move> movesFor(List<Move> moves, DateTime d, int i, int count) {
  final pool = moves.where((m) => m.on).toList();
  if (pool.isEmpty) return [];
  final n = min(count, pool.length), from = (dayNo(d) * 7 + i) * n;
  final picks = [for (var k = 0; k < n; k++) (from + k) % pool.length]..sort();
  return [for (final k in picks) pool[k]]; // always in the user's order, even when the turn wraps around
}

/// [ms] in the order of [moves] (the user's order).
List<Move> inOrder(List<Move> moves, Iterable<Move> ms) {
  final ids = {for (final m in ms) m.id};
  return moves.where((m) => ids.contains(m.id)).toList();
}

/// A break that happened: [at] is its slot time (or when it started, for an unscheduled one).
class Taken {
  const Taken(this.at, {required this.done, this.secs = 0});
  final int at, secs;
  final bool done;
}

enum SlotState { done, skipped, missed, next, later }

/// A break slot on today's list.
class Slot {
  const Slot(this.at, this.i, this.state);
  final DateTime at;
  final int i;
  final SlotState state;
}

/// Today as the Today tab shows it. A break counts as missed 30 min after its time if nothing was logged.
class DayView {
  DayView(this.sched, this.moves, this.log, this.now) {
    final t = DateTime.fromMillisecondsSinceEpoch(now), byAt = {for (final b in log) b.at: b};
    var next = false;
    slots = [];
    for (final (i, at) in sched.slotsOn(t).indexed) {
      final b = byAt[at.millisecondsSinceEpoch];
      final s = b != null
          ? (b.done ? SlotState.done : SlotState.skipped)
          : at.millisecondsSinceEpoch + 30 * minute < now
          ? SlotState.missed
          : next
          ? SlotState.later
          : SlotState.next;
      next |= s == SlotState.next;
      slots.add(Slot(at, i, s));
    }
    final today = log.where((b) => b.done && dayNo(DateTime.fromMillisecondsSinceEpoch(b.at)) == dayNo(t));
    taken = today.length;
    movingSecs = today.fold(0, (n, b) => n + b.secs);
    streak = _streak(t);
  }
  final Sched sched;
  final List<Move> moves;
  final List<Taken> log;
  final int now;
  late final List<Slot> slots;
  late final int taken, movingSecs, streak;

  Slot? get next => slots.where((s) => s.state == SlotState.next).firstOrNull;
  List<Move> movesOf(Slot s) => movesFor(moves, s.at, s.i, sched.perBreak);

  /// Fraction of the wait to [next] that has gone by, for the ring.
  double get pct {
    final n = next;
    if (n == null) return 0;
    final left = n.at.millisecondsSinceEpoch - now;
    return (1 - left / (sched.every * minute)).clamp(0, 1).toDouble();
  }

  /// Work days in a row with at least one break done; today counts once it has one.
  int _streak(DateTime t) {
    final days = {for (final b in log.where((b) => b.done)) dayNo(DateTime.fromMillisecondsSinceEpoch(b.at))};
    var n = 0;
    for (var k = 0; k < 366; k++) {
      final d = DateTime(t.year, t.month, t.day - k);
      if (!sched.workday(d)) continue;
      if (days.contains(dayNo(d))) {
        n++;
      } else if (k > 0) {
        break;
      }
    }
    return n;
  }
}

String _p(int n) => n.toString().padLeft(2, '0');

/// "9:05" from minutes after midnight.
String hm(int m) => '${m ~/ 60}:${_p(m % 60)}';
String clock(DateTime d) => hm(d.hour * 60 + d.minute);

/// "18:42" or "1:05:00" for a countdown.
String countdown(int ms) {
  final s = max(0, ms) ~/ 1000, h = s ~/ 3600;
  return h > 0 ? '$h:${_p(s ~/ 60 % 60)}:${_p(s % 60)}' : '${s ~/ 60}:${_p(s % 60)}';
}

/// "Push-ups, horse stance, sit-ups"
String moveList(List<Move> ms) {
  final s = ms.map((m) => m.name.toLowerCase()).join(', ');
  return s.isEmpty ? 'No moves in rotation' : s[0].toUpperCase() + s.substring(1);
}

/// Minutes a break takes, counting 15 s to get into each move.
int breakMin(List<Move> ms) => max(1, (ms.fold(0, (n, m) => n + m.secs + 15) / 60).round());

/// "About 3 min"
String aboutMin(List<Move> ms) => 'About ${breakMin(ms)} min';

const weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Friday, Nov 27"
String dayLabel(DateTime d) => '${weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}';

/// "8 breaks a day — every 50 min from 9:00 to 17:30, Monday to Friday, none during lunch."
String schedSummary(Sched s) {
  final n = perDay(s);
  final on = [for (var i = 0; i < 7; i++) s.days >> i & 1 == 1];
  final run = on.indexOf(true), last = on.lastIndexOf(true);
  final days = run < 0
      ? 'no days picked'
      : on.sublist(run, last + 1).every((v) => v) && last > run
      ? '${weekdays[run]} to ${weekdays[last]}'
      : [
          for (var i = 0; i < 7; i++)
            if (on[i]) weekdays[i].substring(0, 3),
        ].join(', ');
  final lunch = s.lunchStart < s.lunchEnd ? ', none during lunch' : '';
  return '$n break${n == 1 ? '' : 's'} a day — every ${s.every} min from ${hm(s.start)} to ${hm(s.end)}, $days$lunch.';
}

/// Breaks on a work day.
int perDay(Sched s) => Sched(
  every: s.every,
  start: s.start,
  end: s.end,
  lunchStart: s.lunchStart,
  lunchEnd: s.lunchEnd,
  days: 0x7F,
).slotsOn(DateTime(2024)).length;
