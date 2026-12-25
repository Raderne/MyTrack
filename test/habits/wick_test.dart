import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/habits/logic.dart';
import 'package:mytrack/habits/screens.dart';
import 'package:mytrack/habits/store.dart';
import 'package:mytrack/habits/tabs.dart';
import 'package:mytrack/habits/wick.dart';

// Wick and the Murk on the Habits tab: who is shown when, and what plays after a slip or a new best.
void main() {
  final now = store.now;
  int ago(double h) => now - (h * hour).round();

  /// A habit whose last slip was [el] hours ago, after a gap of [best] hours.
  Habit habit(int id, double el, [double? best]) =>
      Habit(id, 'Habit $id', 'ph-hand', [if (best != null) ago(el + best), ago(el)]);
  Look look(double el, [double? best]) => lookOf(HabitView(habit(1, el, best), now));

  tearDown(() => store.ticking = false);

  test('the look follows the gap', () {
    expect(look(3), Look.first);
    expect(look(.5, 100), Look.slipped);
    expect(look(1.5, 100), Look.way);
    expect(look(.5, 2), Look.way); // half an hour is a lot of a two-hour best
    expect(look(100.5, 100), Look.past);
  });

  /// Shows the tab with [habits] and returns how to change them.
  Future<Future<void> Function(List<Habit>)> open(WidgetTester t, List<Habit> habits, {double scale = 1}) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    store.habits = habits;
    late StateSetter rebuild;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, set) {
              rebuild = set;
              return Home(); // ignore: prefer_const_constructors
            },
          ),
        ),
      ),
    );
    // The drawings load for real, once.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await t.pump();
    return (habits) async {
      store.habits = habits;
      rebuild(() {});
      await t.pump();
    };
  }

  Future<void> play(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 25; i++) {
      await t.pump(const Duration(milliseconds: 40));
    }
  }

  Fight fight(WidgetTester t) => t.widget<Fight>(find.byType(Fight));
  Finder scene(String label) => find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label);

  testWidgets('every state draws, also with large text', (t) async {
    for (final scale in [1.0, 1.6]) {
      store.ticking = true;
      final show = await open(t, [], scale: scale);
      expect(find.text('Start your first clock'), findsOneWidget);
      for (final l in [
        [habit(1, 14)],
        for (final el in [.2, 3.0, 20.0, 80.0, 150.0, 212.0, 230.0]) [habit(1, el, 213)],
        [habit(1, 80, 213), habit(2, .5, 30), habit(3, 40, 30), habit(4, 5)],
      ]) {
        await show(l);
        await play(t, .4);
        expect(find.byType(Fight), findsOneWidget);
        expect(t.takeException(), isNull, reason: '${l.length} at $scale');
      }
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the habit nearest its best gets the fight', (t) async {
    final show = await open(t, [habit(1, 10, 100), habit(2, 80, 100), habit(3, 120, 100), habit(4, 5)]);
    expect(fight(t).v.habit.id, 2);
    expect(find.text('1 of 4 past your best'), findsOneWidget);
    await show([habit(3, 120, 100), habit(4, 5)]); // past its best, and a first gap: the one still going
    expect(fight(t).v.habit.id, 4);
    await show([habit(3, 120, 100)]);
    expect(fight(t).v.habit.id, 3);
  });

  testWidgets('a slip plays on the habit it ended, then the fight goes back', (t) async {
    store.ticking = true;
    final show = await open(t, [habit(1, 50, 100), habit(2, 80, 100)]);
    await show([
      Habit(1, 'Habit 1', 'ph-hand', [ago(150), ago(50), ago(0)]),
      habit(2, 80, 100),
    ]);
    expect(fight(t).v.habit.id, 1);
    expect(fight(t).turn!.slip, isTrue);
    expect(fight(t).turn!.from, closeTo(.5, .01));
    await play(t, 2);
    expect(fight(t).v.habit.id, 1);
    await play(t, 2);
    expect(fight(t).v.habit.id, 2);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('passing the best while watching shows what the Murk is', (t) async {
    store.ticking = true;
    final show = await open(t, [habit(1, 99.9, 100)]);
    await show([habit(1, 100.1, 100)]);
    expect(fight(t).turn!.slip, isFalse);
    await play(t, 3);
    expect(fight(t).turn, isNull);
    expect(scene('Wick sweeps up around a small dust bunny'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Today, detail, a slip\'s result and You draw, also small and with large text', (t) async {
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    t.view.devicePixelRatio = 1;
    store.ticking = true;
    HabitView v(double el, [double? best]) => HabitView(habit(1, el, best), now);
    for (final (size, scale) in [
      (const Size(390, 844), 1.0),
      (const Size(320, 568), 1.0),
      (const Size(360, 640), 1.6),
    ]) {
      t.view.physicalSize = size;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      store.habits = [habit(1, 80, 213), habit(2, 40, 30), habit(3, 5)];
      for (final (name, w) in [
        (
          'today',
          Builder(
            builder: (c) => SingleChildScrollView(child: Column(children: habitsToday(c))),
          ),
        ),
        ('you', SingleChildScrollView(child: passRate())),
        ('detail', const Detail(1)),
        ('short', Result(v(80, 213))),
        ('beat', Result(v(230, 213))),
        ('first', Result(v(5))),
      ]) {
        await t.pumpWidget(MaterialApp(home: Scaffold(body: w)));
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await play(t, .4);
        expect(t.takeException(), isNull, reason: '$name at $size, text $scale');
        if (name == 'beat') expect(scene('Wick cheers beside a small dust bunny'), findsOneWidget);
        if (name == 'short' || name == 'first') expect(scene('Wick shelters one ember in his hands'), findsOneWidget);
        if (name == 'short') expect(find.text('Shorter than your best'), findsOneWidget);
      }
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('with animations off nothing plays or keeps drawing', (t) async {
    store.ticking = true;
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final show = await open(t, [habit(1, 50, 100)]);
    await show([
      Habit(1, 'Habit 1', 'ph-hand', [ago(150), ago(50), ago(0)]),
    ]);
    expect(fight(t).turn, isNull);
    await t.pumpAndSettle(); // would time out if anything still moved
    expect(scene('Wick shelters one ember while the Murk looks on'), findsOneWidget);
  });

  testWidgets('the light ends exactly where the gap is', (t) async {
    await open(t, [habit(1, 50, 100)]);
    final light = t
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<LightPainter>()
        .single;
    expect(light.edge(360), closeTo(180, .1));
  });
}
