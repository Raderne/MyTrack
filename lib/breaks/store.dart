import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/backup.dart';
import '../core/system.dart' show systemReady;
import 'logic.dart';
import 'system.dart';

/// Desk Breaks state over its own SQLite file (`breaks.db`). Ticks once a second for the countdown.
class Desk extends ChangeNotifier {
  late Database _db;
  List<Move> moves = [];
  List<Taken> log = [];
  int now = DateTime.now().millisecondsSinceEpoch;

  /// Every setting is an int. Times are minutes after midnight, [Sched.days] a weekday bitmask, flags 0/1;
  /// `getReady` is seconds between two timed moves (0 = straight on); `pausedUntil`/`snoozeAt` are epoch ms (0 = none) and
  /// `snoozeSlot` the break a snooze belongs to.
  final prefs = {...defaults};
  static const defaults = <String, int>{
    'every': 50,
    'days': 0x1F,
    'start': 9 * 60,
    'end': 17 * 60 + 30,
    'lunchStart': 12 * 60 + 30,
    'lunchEnd': 13 * 60 + 30,
    'perBreak': 3,
    'vibrate': 1,
    'repeat': 1,
    'fullScreen': 1,
    'beeps': 1,
    'getReady': 10,
    'pausedUntil': 0,
    'snoozeAt': 0,
    'snoozeSlot': 0,
  };

  /// Prefs about this moment, not the person's setup: never backed up, reset by a restore.
  static const _momentary = {'pausedUntil', 'snoozeAt', 'snoozeSlot'};

  bool ticking = false;

  Future<void> init({String? path, bool tick = true}) async {
    _db = await openDatabase(
      path ?? p.join(await getDatabasesPath(), 'breaks.db'),
      version: 2,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE moves(id INTEGER PRIMARY KEY, name TEXT NOT NULL, area TEXT NOT NULL, '
          "timed INTEGER NOT NULL, amount INTEGER NOT NULL, how TEXT NOT NULL DEFAULT '', on_ INTEGER NOT NULL, "
          'pos INTEGER NOT NULL DEFAULT 0)',
        );
        await db.execute('CREATE TABLE breaks(at INTEGER PRIMARY KEY, done INTEGER NOT NULL, secs INTEGER NOT NULL)');
        await db.execute('CREATE TABLE prefs(key TEXT PRIMARY KEY, value INTEGER NOT NULL)');
        for (final (i, m) in defaultMoves.indexed) {
          await db.insert('moves', {..._row(m), 'pos': i});
        }
      },
      // v2: `pos`, the user's order of moves; existing moves keep the order they were added in.
      onUpgrade: (db, from, _) async {
        if (from < 2) {
          await db.execute('ALTER TABLE moves ADD COLUMN pos INTEGER NOT NULL DEFAULT 0');
          await db.execute('UPDATE moves SET pos = id');
        }
      },
    );
    await _load();
    if (!tick) return;
    ticking = true;
    Timer.periodic(const Duration(seconds: 1), (_) {
      now = DateTime.now().millisecondsSinceEpoch;
      notifyListeners();
    });
  }

  static Map<String, Object?> _row(Move m) => {
    'name': m.name,
    'area': m.area,
    'timed': m.timed ? 1 : 0,
    'amount': m.amount,
    'how': m.how,
    'on_': m.on ? 1 : 0,
  };

  Future<void> _load() async {
    moves = [
      for (final r in await _db.query('moves', orderBy: 'pos, id'))
        Move(
          id: r['id'] as int,
          name: r['name'] as String,
          area: r['area'] as String,
          timed: r['timed'] == 1,
          amount: r['amount'] as int,
          how: r['how'] as String,
          on: r['on_'] == 1,
        ),
    ];
    // ponytail: the whole history stays in memory; a break a few times a day is a few thousand rows a year.
    log = [
      for (final r in await _db.query('breaks', orderBy: 'at'))
        Taken(r['at'] as int, done: r['done'] == 1, secs: r['secs'] as int),
    ];
    for (final r in await _db.query('prefs')) {
      prefs[r['key'] as String] = r['value'] as int;
    }
    now = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    sync();
  }

  Timer? _soon;
  Future<void> _syncing = Future.value();

  /// Resyncs reminders 400 ms after the last change, so tapping three work days is one resync, not three; and one
  /// at a time, so a slow resync never interleaves with the next.
  void sync() {
    if (!systemReady) return; // also keeps tests free of pending timers
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 400), () {
      _syncing = _syncing.then((_) => syncBreaks(this)).catchError((Object e) => debugPrint('breaks sync failed: $e'));
    });
  }

  Sched get sched => Sched(
    every: prefs['every']!,
    days: prefs['days']!,
    start: prefs['start']!,
    end: prefs['end']!,
    lunchStart: prefs['lunchStart']!,
    lunchEnd: prefs['lunchEnd']!,
    perBreak: prefs['perBreak']!,
  );
  DayView get today => DayView(sched, moves, log, now);
  bool get paused => prefs['pausedUntil']! > now;
  Move? move(int id) => moves.where((m) => m.id == id).firstOrNull;

  /// The slot [at] (epoch ms) and its moves, if [at] is a break time on its day.
  (Slot, List<Move>)? slotAt(int at) {
    final d = DateTime.fromMillisecondsSinceEpoch(at);
    final i = sched.slotsOn(d).indexWhere((s) => s.millisecondsSinceEpoch == at);
    if (i < 0) return null;
    return (Slot(d, i, SlotState.next), movesFor(moves, d, i, sched.perBreak));
  }

  Future<void> saveMove(Move m) async {
    if (m.id == 0) {
      await _db.insert('moves', {..._row(m), 'pos': moves.length}); // new moves go last
    } else {
      await _db.update('moves', _row(m), where: 'id = ?', whereArgs: [m.id]);
    }
    await _load();
  }

  /// Moves the move at index [from] so it ends up at index [to] (onReorderItem). Breaks follow this order.
  /// Breaks follow this order.
  Future<void> reorder(int from, int to) async {
    final ms = [...moves];
    ms.insert(to, ms.removeAt(from));
    moves = ms; // show the drop at once; the write follows
    notifyListeners();
    await _db.transaction((tx) async {
      for (final (i, m) in ms.indexed) {
        await tx.update('moves', {'pos': i}, where: 'id = ?', whereArgs: [m.id]);
      }
    });
    await _load();
  }

  Future<void> deleteMove(int id) async {
    await _db.delete('moves', where: 'id = ?', whereArgs: [id]);
    await _load();
  }

  // ——— backup (core/backup.dart): section `breaks`, version 1 ———
  // {"version": 1, "moves": [{"name", "area", "timed", "amount", "how", "on"}] in the user's order,
  //  "breaks": [{"at", "done", "secs"}], "prefs": {key: int}}

  Future<Map<String, Object?>> toBackup() async => {
    'version': 1,
    'moves': [
      for (final m in moves)
        {'name': m.name, 'area': m.area, 'timed': m.timed, 'amount': m.amount, 'how': m.how, 'on': m.on},
    ],
    'breaks': [
      for (final b in log) {'at': b.at, 'done': b.done, 'secs': b.secs},
    ],
    'prefs': {
      for (final e in prefs.entries)
        if (!_momentary.contains(e.key)) e.key: e.value,
    },
  };

  static void checkBackup(Map<String, Object?> s) {
    checkVersion(s, 1);
    if (s case {'moves': final List ms, 'breaks': final List bs, 'prefs': final Map ps}) {
      for (final m in ms) {
        if (m case {
          'name': String _,
          'area': String _,
          'timed': bool _,
          'amount': int _,
          'how': String _,
          'on': bool _,
        }) {
          continue;
        }
        throw const FormatException('move');
      }
      for (final b in bs) {
        if (b case {'at': int _, 'done': bool _, 'secs': int _}) continue;
        throw const FormatException('break');
      }
      if (ps.values.every((v) => v is int)) return;
    }
    throw const FormatException('breaks section');
  }

  static String describeBackup(Map<String, Object?> s) {
    final ms = (s['moves'] as List).length, bs = (s['breaks'] as List).where((b) => (b as Map)['done'] == true).length;
    return '$ms move${ms == 1 ? '' : 's'} · $bs break${bs == 1 ? '' : 's'}';
  }

  /// Replaces every move, logged break and setting with a section [checkBackup] passed.
  Future<void> fromBackup(Map<String, Object?> s) async {
    final kept = {
      for (final e in (s['prefs'] as Map).entries)
        if (defaults.containsKey(e.key) && !_momentary.contains(e.key)) e.key as String: e.value as int,
    };
    await _db.transaction((tx) async {
      await tx.delete('moves');
      await tx.delete('breaks');
      await tx.delete('prefs');
      for (final (i, m) in (s['moves'] as List).cast<Map<String, Object?>>().indexed) {
        await tx.insert('moves', {
          ..._row(
            Move(
              name: m['name'] as String,
              area: m['area'] as String,
              timed: m['timed'] as bool,
              amount: m['amount'] as int,
              how: m['how'] as String,
              on: m['on'] as bool,
            ),
          ),
          'pos': i,
        });
      }
      for (final b in (s['breaks'] as List).cast<Map<String, Object?>>()) {
        await tx.insert('breaks', {
          'at': b['at'],
          'done': b['done'] == true ? 1 : 0,
          'secs': b['secs'],
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final e in kept.entries) {
        await tx.insert('prefs', {'key': e.key, 'value': e.value});
      }
    });
    prefs
      ..clear()
      ..addAll(defaults)
      ..addAll(kept);
    await _load();
  }

  /// Records break [at] as done (with [secs] spent moving) or skipped; a later entry for the same break wins.
  Future<void> logBreak(int at, {required bool done, int secs = 0}) async {
    await _db.insert('breaks', {
      'at': at,
      'done': done ? 1 : 0,
      'secs': secs,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    if (prefs['snoozeSlot'] == at) await _setPrefs({'snoozeAt': 0, 'snoozeSlot': 0});
    await _load();
  }

  /// Asks again in 10 minutes for break [at].
  Future<void> snooze(int at) async {
    await _setPrefs({'snoozeAt': DateTime.now().millisecondsSinceEpoch + 10 * minute, 'snoozeSlot': at});
    await _load();
  }

  /// No reminders until tomorrow; calling it again resumes.
  Future<void> togglePause() async {
    final t = DateTime.now();
    await _setPrefs({'pausedUntil': paused ? 0 : DateTime(t.year, t.month, t.day + 1).millisecondsSinceEpoch});
    await _load();
  }

  Future<void> setPref(String key, int value) async {
    await _setPrefs({key: value});
    await _load();
  }

  Future<void> _setPrefs(Map<String, int> kv) async {
    prefs.addAll(kv);
    await _db.transaction((tx) async {
      for (final e in kv.entries) {
        await tx.insert('prefs', {'key': e.key, 'value': e.value}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }
}

final desk = Desk();
