import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/backup.dart';
import '../core/format.dart';
import 'logic.dart';
import 'system.dart';

/// App state backed by SQLite. Ticks once a second so every clock on screen moves.
class Store extends ChangeNotifier {
  late Database _db;
  List<Habit> habits = [];
  int now = DateTime.now().millisecondsSinceEpoch;
  final prefs = <String, bool>{
    'beatBest': true,
    'passAlert': true,
    'nearAlert': true,
    'summary': false,
    'seconds': true,
    'haptics': true,
  };

  /// True once the live clock runs; tests never set it, so nothing animates under `pumpAndSettle`.
  bool ticking = false;

  /// [path] and [tick] exist for tests: a throwaway database, and no 1-second timer.
  Future<void> init({String? path, bool tick = true}) async {
    _db = await openDatabase(
      path ?? p.join(await getDatabasesPath(), 'mytrack.db'),
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE habits(id INTEGER PRIMARY KEY, name TEXT NOT NULL, icon TEXT NOT NULL)');
        await db.execute(
          'CREATE TABLE slips(id INTEGER PRIMARY KEY, '
          'habit_id INTEGER NOT NULL REFERENCES habits(id) ON DELETE CASCADE, '
          "at INTEGER NOT NULL, triggers TEXT NOT NULL DEFAULT '', note TEXT NOT NULL DEFAULT '')",
        );
        await db.execute('CREATE INDEX slips_habit_at ON slips(habit_id, at)');
        await db.execute('CREATE TABLE prefs(key TEXT PRIMARY KEY, value INTEGER NOT NULL)');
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

  Future<void> _load() async {
    final slips = <int, List<int>>{};
    for (final r in await _db.query('slips', columns: ['habit_id', 'at'], orderBy: 'at')) {
      slips.putIfAbsent(r['habit_id'] as int, () => []).add(r['at'] as int);
    }
    habits = [
      for (final r in await _db.query('habits', orderBy: 'id'))
        Habit(r['id'] as int, r['name'] as String, r['icon'] as String, slips[r['id']] ?? [now]),
    ];
    for (final r in await _db.query('prefs')) {
      prefs[r['key'] as String] = r['value'] == 1;
    }
    now = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    sync();
  }

  Future<void> _syncing = Future.value();

  /// One at a time, so a slow resync never interleaves with the next.
  void sync() => _syncing = _syncing
      .then((_) => syncSystem(habits, prefs))
      .catchError((Object e) => debugPrint('sync failed: $e'));

  List<HabitView> get views => [for (final h in habits) HabitView(h, now, best: prefs['beatBest']!)];
  HabitView? view(int id) => views.where((v) => v.habit.id == id).firstOrNull;

  Future<int> addHabit(String name, String icon, int startedAt) async {
    final id = await _db.transaction((tx) async {
      final id = await tx.insert('habits', {'name': name, 'icon': icon});
      await tx.insert('slips', {'habit_id': id, 'at': startedAt});
      return id;
    });
    await _load();
    return id;
  }

  Future<void> logSlip(int habitId, int at, List<String> triggers, String note) async {
    await _db.insert('slips', {'habit_id': habitId, 'at': at, 'triggers': triggers.join(';'), 'note': note});
    await _load();
  }

  Future<void> setPref(String key, bool value) async {
    prefs[key] = value;
    notifyListeners();
    await _db.insert('prefs', {'key': key, 'value': value ? 1 : 0}, conflictAlgorithm: ConflictAlgorithm.replace);
    sync();
  }

  Future<void> deleteHabit(int id) async {
    await _db.delete('habits', where: 'id = ?', whereArgs: [id]); // slips go with it (ON DELETE CASCADE)
    await _load();
  }

  /// Wipes every interval; each habit's clock restarts now.
  Future<void> resetAll() async {
    final at = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction((tx) async {
      await tx.delete('slips');
      for (final h in habits) {
        await tx.insert('slips', {'habit_id': h.id, 'at': at});
      }
    });
    await _load();
  }

  // ——— backup (core/backup.dart): section `habits`, version 1 ———
  // {"version": 1, "habits": [{"name", "icon", "slips": [{"at", "triggers": [..], "note"}]}], "prefs": {key: bool}}
  // The first slip of each habit is when its clock started, as in [Habit.slips].

  Future<Map<String, Object?>> toBackup() async {
    final rows = await _db.query('slips', orderBy: 'habit_id, at');
    return {
      'version': 1,
      'habits': [
        for (final h in habits)
          {
            'name': h.name,
            'icon': h.icon,
            'slips': [
              for (final r in rows.where((r) => r['habit_id'] == h.id))
                {
                  'at': r['at'],
                  'triggers': [
                    for (final t in (r['triggers'] as String).split(';'))
                      if (t.isNotEmpty) t,
                  ],
                  'note': r['note'],
                },
            ],
          },
      ],
      'prefs': {...prefs},
    };
  }

  static void checkBackup(Map<String, Object?> s) {
    checkVersion(s, 1);
    if (s case {'habits': final List hs, 'prefs': final Map ps}) {
      for (final h in hs) {
        if (h case {'name': String _, 'icon': String _, 'slips': final List sl} when sl.isNotEmpty) {
          for (final x in sl) {
            if (x case {'at': int _, 'triggers': final List t, 'note': String _} when t.every((e) => e is String)) {
              continue;
            }
            throw const FormatException('slip');
          }
        } else {
          throw const FormatException('habit');
        }
      }
      if (ps.values.every((v) => v is bool)) return;
    }
    throw const FormatException('habits section');
  }

  static String describeBackup(Map<String, Object?> s) {
    final hs = s['habits'] as List;
    final slips = hs.fold(0, (n, h) => n + ((h as Map)['slips'] as List).length - 1);
    return '${plural(hs.length, 'habit')} · ${plural(slips, 'slip')}';
  }

  /// Replaces every habit, slip and pref with a section [checkBackup] passed.
  Future<void> fromBackup(Map<String, Object?> s) async {
    await _db.transaction((tx) async {
      await tx.delete('slips');
      await tx.delete('habits');
      await tx.delete('prefs');
      for (final h in (s['habits'] as List).cast<Map<String, Object?>>()) {
        final id = await tx.insert('habits', {'name': h['name'], 'icon': h['icon']});
        for (final x in (h['slips'] as List).cast<Map<String, Object?>>()) {
          await tx.insert('slips', {
            'habit_id': id,
            'at': x['at'],
            'triggers': (x['triggers'] as List).join(';'),
            'note': x['note'],
          });
        }
      }
      for (final e in (s['prefs'] as Map).entries) {
        if (prefs.containsKey(e.key)) {
          await tx.insert('prefs', {'key': e.key, 'value': e.value == true ? 1 : 0});
        }
      }
    });
    await _load();
  }

  Future<String> exportCsv() async {
    String q(Object? v) => '"${'$v'.replaceAll('"', '""')}"';
    final rows = await _db.rawQuery(
      'SELECT h.name, s.at, s.triggers, s.note FROM slips s '
      'JOIN habits h ON h.id = s.habit_id ORDER BY h.id, s.at',
    );
    return [
      'habit,time,triggers,note',
      for (final r in rows)
        [
          q(r['name']),
          DateTime.fromMillisecondsSinceEpoch(r['at'] as int).toIso8601String(),
          q(r['triggers']),
          q(r['note']),
        ].join(','),
    ].join('\n');
  }
}

final store = Store();
