import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/breaks/store.dart';
import 'package:mytrack/habits/store.dart';
import 'package:mytrack/main.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// The app shell, outside any module.
void main() {
  testWidgets('splash renders', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: const Scaffold(body: Splash()),
      ),
    );
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  });

  testWidgets('splash fills the screen under loose constraints', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    // AnimatedSwitcher (as in Shell) centers its child with loose constraints.
    await t.pumpWidget(
      const MaterialApp(
        home: AnimatedSwitcher(duration: Duration.zero, child: Splash()),
      ),
    );
    expect(t.getSize(find.byType(Splash)), const Size(360, 760));
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('every tab of the one app renders, and Today links to its modules', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('shell').path;
    await t.runAsync(() async {
      await store.init(path: '$dir/h.db', tick: false);
      await store.addHabit('Smoking', 'ph-cigarette', DateTime.now().millisecondsSinceEpoch - 3600000);
      await desk.init(path: '$dir/b.db', tick: false);
    });
    tab.value = 0;
    await t.pumpWidget(MaterialApp(theme: ThemeData.dark(), home: const AppShell()));
    expect(find.text('Today'), findsWidgets);
    expect(find.text('Smoking'), findsOneWidget); // the habit card, on Today
    for (final label in ['Habits', 'Breaks', 'You', 'Today']) {
      await t.tap(find.text(label).last); // the bottom bar comes after the page
      await t.pump();
      expect(t.takeException(), isNull, reason: label);
    }
    await t.tap(find.text('You'));
    await t.pump();
    // Every settings page opens from its row and comes back.
    for (final row in ['Habit settings', 'Break reminders', 'Backup and restore']) {
      await t.ensureVisible(find.text(row));
      await t.tap(find.text(row));
      await t.pumpAndSettle();
      expect(find.byTooltip('Back'), findsOneWidget, reason: row);
      expect(t.takeException(), isNull, reason: row);
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
    }
    // Break reminders links to the schedule.
    await t.tap(find.text('Break reminders'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Times and work days'));
    await t.pumpAndSettle();
    expect(tab.value, 2); // Breaks
    expect(find.text('Working hours'), findsOneWidget);
    await t.tap(find.text('Today').last);
    await t.pump();
    await t.tap(find.text('Next break')); // the break block opens its tab
    await t.pump();
    expect(tab.value, 2);
  });
}
