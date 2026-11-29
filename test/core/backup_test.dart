import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/breaks/logic.dart';
import 'package:mytrack/breaks/store.dart';
import 'package:mytrack/core/backup.dart';
import 'package:mytrack/core/widgets.dart';
import 'package:mytrack/habits/store.dart';
import 'package:mytrack/main.dart' show modules;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Backup files end to end, on both real stores over throwaway databases.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<void> fresh() async {
    final dir = Directory.systemTemp.createTempSync('backup').path;
    backupDir = dir;
    lastBackup.value = null;
    undoUntil.value = null;
    await store.init(path: '$dir/h.db', tick: false);
    await desk.init(path: '$dir/b.db', tick: false);
  }

  Future<Map<String, Object?>> sections() async => {'habits': await store.toBackup(), 'breaks': await desk.toBackup()};
  List<int> bytesOf(Object j) => utf8.encode(jsonEncode(j));

  Future<BackupError> refused(Object j) async {
    try {
      await readBackup(j is List<int> ? j : bytesOf(j), modules);
    } on BackupError catch (e) {
      return e;
    }
    fail('expected a BackupError');
  }

  test('back up, change everything, restore, undo', () async {
    await fresh();
    final t = DateTime.now().millisecondsSinceEpoch;
    final id = await store.addHabit('Smoking', 'ph-cigarette', t - 9 * 3600000);
    await store.logSlip(id, t - 3600000, ['stress', 'coffee'], 'after the meeting');
    await store.setPref('summary', true);
    await desk.reorder(4, 0); // horse stance first
    await desk.logBreak(t - 7200000, done: true, secs: 140);
    await desk.setPref('every', 45);
    final before = await sections();

    final file = await readBackup(encodeBackup(await makeBackup(modules)), modules);
    expect(file.sections.keys, {'habits', 'breaks'});

    // Life goes on after the backup.
    await store.deleteHabit(id);
    await store.addHabit('Sugar', 'ph-cookie', t);
    await desk.saveMove(const Move(name: 'Wall sit', area: 'Legs', timed: true, amount: 45));
    await desk.setPref('every', 90);
    await desk.snooze(t);
    final after = await sections();

    await applyRestore(modules, file, {'habits', 'breaks'});
    expect(await sections(), before);
    expect(store.habits.single.name, 'Smoking');
    expect(desk.moves.first.name, 'Horse stance');
    expect(desk.prefs['snoozeAt'], 0); // a snooze is about the moment; restoring drops it
    expect(undoUntil.value, greaterThan(t));

    await undoRestore(modules);
    final undone = await sections();
    expect(undone['habits'], after['habits']);
    expect((undone['breaks'] as Map)['moves'], (after['breaks'] as Map)['moves']);
    expect(undoUntil.value, isNull);
  });

  test('restoring one module leaves the other alone', () async {
    await fresh();
    await desk.setPref('perBreak', 2);
    final file = await readBackup(encodeBackup(await makeBackup(modules)), modules);
    await desk.setPref('perBreak', 5);
    await store.addHabit('Phone', 'ph-device-mobile', DateTime.now().millisecondsSinceEpoch);
    await applyRestore(modules, file, {'breaks'});
    expect(desk.prefs['perBreak'], 2);
    expect(store.habits.single.name, 'Phone');
  });

  test('files it refuses, without touching anything', () async {
    await fresh();
    final good = await makeBackup(modules);
    final before = await sections();
    Map<String, Object?> withHabits(Object? h) => {
      ...good,
      'modules': {...good['modules'] as Map, 'habits': h},
    };

    expect(await refused(utf8.encode('not json')), BackupError.notOurs);
    expect(await refused({'app': 'Other', 'format': 1}), BackupError.notOurs);
    expect((await refused({...good, 'format': 2})).newer, isTrue);
    expect((await refused(withHabits({...(good['modules'] as Map)['habits'] as Map, 'version': 9}))).newer, isTrue);
    expect(
      await refused(
        withHabits({
          'version': 1,
          'habits': [
            {'name': 'x', 'icon': 'y', 'slips': 'oops'},
          ],
          'prefs': {},
        }),
      ),
      BackupError.damaged,
    );
    expect(await refused({...good, 'exportedAt': 'yesterday'}), BackupError.damaged);
    expect(
      await refused({
        ...good,
        'modules': {'module3': {}},
      }),
      BackupError.nothing,
    );
    expect(await sections(), before);
  });

  testWidgets('backup screens render', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    late BackupFile file;
    await t.runAsync(() async {
      await fresh();
      await store.addHabit('Smoking', 'ph-cigarette', DateTime.now().millisecondsSinceEpoch);
      file = await readBackup(encodeBackup(await makeBackup(modules)), modules, name: 'mytrack-backup-2026-11-29.json');
    });
    undoUntil.value = DateTime.now().millisecondsSinceEpoch + 86400000;
    lastBackup.value = DateTime.now().millisecondsSinceEpoch;
    for (final w in <Widget>[
      Builder(builder: (c) => page(backupSection(c, modules))),
      RestorePage(file, modules),
      RefusedPage(BackupError.tooNew, modules),
      RefusedPage(BackupError.damaged, modules),
    ]) {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(body: w),
        ),
      );
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
      expect(t.takeException(), isNull, reason: '${w.runtimeType}');
    }
    expect(find.text('Check for updates'), findsNothing); // only a too-new file offers it
  });
}
