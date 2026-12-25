// The Bad Habits module's outside effects: its notifications (ids in habitIds) and the home-screen widget data.
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:home_widget/home_widget.dart';

import '../core/system.dart';
import 'icons.dart';
import 'logic.dart';

const _details = NotificationDetails(
  android: AndroidNotificationDetails(
    'intervals',
    'Intervals',
    channelDescription: 'Beaten intervals, danger-zone warnings and the daily summary',
    color: Color(0xFF9184D9),
  ),
);

const _widgets = ['RingWidget', 'StreakWidget', 'QuickWidget', 'ListWidget'];

/// What the home-screen widgets render (read by android/.../Widgets.kt).
Map<String, Object?> widgetState(List<HabitView> views, Map<String, bool> prefs) => {
  'seconds': prefs['seconds'],
  'habits': [
    for (final v in views)
      {
        'id': v.habit.id,
        'name': v.habit.name,
        'icon': iconOf(v.habit.icon).codePoint,
        'last': v.habit.slips.last,
        'target': v.target,
        'base': v.streak - (v.beat ? 1 : 0),
        'label': v.best ? 'Best' : 'Last',
      },
  ],
};

/// Pushes fresh state to the widgets and brings the habit notifications in line; called after any change.
Future<void> syncSystem(List<Habit> habits, Map<String, bool> prefs) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  final best = prefs['beatBest']!;
  final views = [for (final h in habits) HabitView(h, now, best: best)];

  await HomeWidget.saveWidgetData('state', jsonEncode(widgetState(views, prefs)));
  for (final w in _widgets) {
    await HomeWidget.updateWidget(qualifiedAndroidName: 'com.mytrack.mytrack.$w');
  }

  // Widgets don't depend on notifications: if initSystem failed they still get data.
  if (!systemReady) return; // initSystem's caller syncs once it's done
  final want = <Planned>[];
  void at(int id, int when, String title, String body, String link) =>
      want.add((id: id, when: when, title: title, body: body, link: link, tag: '', details: _details));

  for (final v in views) {
    final t = v.target, last = v.habit.slips.last, name = v.habit.name;
    if (t == null) continue;
    if (prefs['passAlert']! && last + t + 1000 > now) {
      at(
        v.habit.id * 4 + 1,
        last + t + 1000,
        '$name: interval beaten',
        'You passed ${fmt(t)}. Every minute from here raises the next bar.',
        'mytrack://open?id=${v.habit.id}',
      );
    }
    if (prefs['nearAlert']! && last + t - 30 * minute > now) {
      at(
        v.habit.id * 4 + 2,
        last + t - 30 * minute,
        '$name: 30 min to go',
        'Hold on — 30 more minutes beats your ${v.barName} (${fmt(t)}).',
        'mytrack://open?id=${v.habit.id}',
      );
    }
  }

  if (prefs['summary']! && habits.isNotEmpty) {
    // ponytail: a week of precomputed summaries; fine because any slip reschedules them all.
    final today = DateTime.now();
    for (var d = 0; d < 8; d++) {
      final when = DateTime(today.year, today.month, today.day + d, 9).millisecondsSinceEpoch;
      final dayNo = DateTime.utc(today.year, today.month, today.day + d).millisecondsSinceEpoch ~/ (24 * hour);
      if (when <= now) continue;
      final (beat, pass, fail) = summaryAt(habits, when, best: best);
      at(
        1000000 + dayNo % 8, // each date keeps its id from one sync to the next
        when,
        'Daily summary',
        '$beat/${habits.length} beating their ${best ? 'best' : 'last interval'}. Last 24h: $pass passed, $fail failed.',
        'mytrack://summary', // no module takes it: a tap just opens the app
      );
    }
  }
  await syncRange(habitIds, want);
}
