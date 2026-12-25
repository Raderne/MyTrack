import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/breaks/logic.dart';
import 'package:mytrack/core/system.dart';
import 'package:mytrack/core/widgets.dart';
import 'package:mytrack/breaks/screens.dart';
import 'package:mytrack/breaks/store.dart';
import 'package:mytrack/breaks/tabs.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Every Desk Breaks screen at phone size, on a throwaway database seeded with the default moves.
void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await t.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('screens render', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    await t.runAsync(() => desk.init(path: '${Directory.systemTemp.createTempSync('breaks').path}/t.db', tick: false));
    expect(desk.moves.map((m) => m.name), defaultMoves.map((m) => m.name));
    final at = DateTime.now().millisecondsSinceEpoch, ms = desk.moves.take(3).toList();
    fullScreenOk.value = false; // Android blocking full-screen reminders: Today and settings show the banner
    for (final w in [
      for (var v = 0; v < 3; v++) // Today, Moves, Schedule
        Builder(
          builder: (_) {
            breaksView.value = v;
            return const BreaksPage();
          },
        ),
      page([breaksToday(() {})]),
      page([breaksStats()]),
      BreakSettings(onSchedule: () {}),
      BreakRun(at, ms),
      BreakRun(at, [desk.moves.last]), // timed hold
      Reminder(at, ms),
      MoveEdit(desk.moves.first),
      const MoveEdit(null),
    ]) {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(body: w),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull, reason: '${w.runtimeType}');
    }
    await t.pumpWidget(MaterialApp(home: Scaffold(body: page(breaksSettings()))));
    expect(find.text('Allow full-screen reminders'), findsOneWidget);
    fullScreenOk.value = true;
    await t.pumpWidget(const SizedBox()); // drop BreakRun's timer
  });

  testWidgets('the reminder is one big Start, no move list, and Start opens the whole break', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    await t.runAsync(() => desk.init(path: '${Directory.systemTemp.createTempSync('breaks').path}/t.db', tick: false));
    final at = DateTime.now().millisecondsSinceEpoch, ms = [...desk.moves, ...desk.moves.take(4)]; // 9 moves
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(onPressed: () => openReminder(c, at, ms), child: const Text('fire')),
        ),
      ),
    );
    await t.tap(find.text('fire'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Push-ups'), findsNothing);
    await t.tap(find.text('Start'));
    await t.pumpAndSettle();
    expect(find.text('Move 1 of 9'), findsOneWidget);
    await t.pumpWidget(const SizedBox()); // drop BreakRun's timer
  });

  testWidgets('a finished break is logged and a new move saves', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    await t.runAsync(() => desk.init(path: '${Directory.systemTemp.createTempSync('breaks').path}/t.db', tick: false));
    final at = DateTime(2026, 11, 27, 9, 50).millisecondsSinceEpoch;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) =>
              TextButton(onPressed: () => startBreak(c, at, desk.moves.take(2).toList()), child: const Text('go')),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.tap(find.text('Done, next move'));
    await t.pump();
    expect(find.text('Get ready, up next'), findsNothing); // reps set their own pace
    await t.tap(find.text('Finish break'));
    await settle(t);
    expect(desk.log.single.at, at);
    expect(desk.log.single.done, isTrue);

    await t.pumpWidget(MaterialApp(key: UniqueKey(), home: const MoveEdit(null))); // fresh: no snackbar over Save
    await t.enterText(find.byType(TextField).first, 'Wall sit');
    await t.pump();
    await t.tap(find.text('Time'));
    await t.pump();
    await t.tap(find.text('Save'));
    await settle(t);
    expect(desk.moves.last.name, 'Wall sit');
    expect(desk.moves.last.amountText, '45 s');
  });

  testWidgets('the next break fits at any time of day', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    await t.runAsync(() => desk.init(path: '${Directory.systemTemp.createTempSync('breaks').path}/t.db', tick: false));
    breaksView.value = 0;
    for (final (at, big) in [
      (DateTime(2026, 11, 27, 6), '3:50'), // hours to go
      (DateTime(2026, 11, 27, 9, 20), '30'),
      (DateTime(2026, 11, 27, 9, 55), 'Now'), // due
      (DateTime(2026, 11, 27, 20), 'Done'),
      (DateTime(2026, 11, 29, 12), 'Free'), // Sunday
    ]) {
      desk.now = at.millisecondsSinceEpoch;
      for (final w in [
        page([breaksToday(() {})]),
        BreaksPage(key: UniqueKey()),
      ]) {
        await t.pumpWidget(MaterialApp(home: Scaffold(body: w)));
        expect(t.takeException(), isNull, reason: '$at');
        expect(find.text(big), findsOneWidget, reason: '$at');
      }
    }
  });

  testWidgets('a timed move starts the next one by itself, with get-ready only before another timed move', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    await t.runAsync(() => desk.init(path: '${Directory.systemTemp.createTempSync('breaks').path}/t.db', tick: false));
    const hold = Move(name: 'Plank', area: 'Core', timed: true, amount: 1);
    const reps = Move(name: 'Squats', area: 'Legs', amount: 10);
    // The countdown runs on the real clock, so let the 1 s hold really pass.
    Future<void> holdOver() async {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
      await t.pump(const Duration(milliseconds: 250));
    }

    final at = DateTime(2026, 11, 27, 9, 50).millisecondsSinceEpoch;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) =>
              TextButton(onPressed: () => startBreak(c, at, const [hold, hold, reps, hold]), child: const Text('go')),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await holdOver();
    expect(find.text('Move 2 of 4'), findsOneWidget);
    expect(find.text('Get ready, up next'), findsOneWidget); // timed to timed
    await t.tap(find.text('Start now'));
    await t.pump();
    await holdOver();
    expect(find.text('Move 3 of 4'), findsOneWidget);
    expect(find.text('Get ready, up next'), findsNothing); // timed to reps
    await t.tap(find.text('Done, next move'));
    await t.pump();
    expect(find.text('Move 4 of 4'), findsOneWidget);
    expect(find.text('Get ready, up next'), findsNothing); // reps to timed
    expect(desk.log, isEmpty);
    await holdOver(); // the last hold finishes the break
    await t.tap(find.text('Finish break'), warnIfMissed: false); // a tap at the same moment changes nothing
    await settle(t);
    expect(find.byType(BreakRun), findsNothing);
    expect(find.text('go'), findsOneWidget); // back where it started, not a page further
    expect(desk.log.single.at, at);
    expect(desk.log.single.done, isTrue);
  });

  testWidgets("moves keep the order you drag them into, also after upgrading a v1 database", (t) async {
    final path = "${Directory.systemTemp.createTempSync("breaks").path}/t.db";
    await t.runAsync(() async {
      final v1 = await openDatabase(
        path,
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            "CREATE TABLE moves(id INTEGER PRIMARY KEY, name TEXT NOT NULL, area TEXT NOT NULL, "
            "timed INTEGER NOT NULL, amount INTEGER NOT NULL, how TEXT NOT NULL DEFAULT '', on_ INTEGER NOT NULL)",
          );
          await db.execute("CREATE TABLE breaks(at INTEGER PRIMARY KEY, done INTEGER NOT NULL, secs INTEGER NOT NULL)");
          await db.execute("CREATE TABLE prefs(key TEXT PRIMARY KEY, value INTEGER NOT NULL)");
          for (final n in ["A", "B", "C"]) {
            await db.insert("moves", {"name": n, "area": "Core", "timed": 0, "amount": 5, "on_": 1});
          }
        },
      );
      await v1.close();
      await desk.init(path: path, tick: false);
      expect(desk.moves.map((m) => m.name), ["A", "B", "C"]);
      await desk.reorder(0, 2); // A to the end
      await desk.reorder(2, 0); // ...and back to the top
      await desk.reorder(2, 1); // C between A and B
      await desk.saveMove(const Move(name: "D", area: "Legs", amount: 30, timed: true));
      await desk.init(path: path, tick: false); // reopen: the order was saved
    });
    expect(desk.moves.map((m) => m.name), ["A", "C", "B", "D"]);
  });
}
