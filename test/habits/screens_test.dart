import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/core/widgets.dart';
import 'package:mytrack/habits/logic.dart';
import 'package:mytrack/habits/tabs.dart';
import 'package:mytrack/habits/screens.dart';
import 'package:mytrack/habits/store.dart';

// Renders every screen at phone size with in-memory habits (no DB) to catch layout errors.
void main() {
  testWidgets('screens render', (t) async {
    t.view.physicalSize = const Size(360, 760);
    t.view.devicePixelRatio = 1;
    final now = store.now;
    store.habits = [
      Habit(1, 'Smoking', 'ph-cigarette', [
        for (final h in [20, 18, 16, 13, 10, 6, 3]) now - h * hour,
      ]),
      Habit(2, 'Sugar', 'ph-cookie', [now - 5 * hour]),
    ];
    for (final w in [
      const Home(),
      const Stats(),
      Builder(builder: (c) => page(habitSettings(c))),
      Builder(builder: (c) => page(habitsToday(c))),
      passRate(),
      const HabitSettings(),
      const Detail(1),
      const AddHabit(),
      Result(store.view(1)!),
    ]) {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(body: w),
        ),
      );
      await t.pump(const Duration(seconds: 2));
      expect(t.takeException(), isNull, reason: '${w.runtimeType}');
    }
  });

  testWidgets('log sheet fits with the keyboard open', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    t.view.viewInsets = const FakeViewPadding(bottom: 320); // keyboard
    store.habits = [
      Habit(1, 'Smoking', 'ph-cigarette', [store.now - 5 * hour, store.now - 2 * hour]),
    ];
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(onPressed: () => logSlip(c, 1), child: const Text('log')),
        ),
      ),
    );
    await t.tap(find.text('log'));
    await t.pumpAndSettle();
    expect(find.text('Log slip now'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
