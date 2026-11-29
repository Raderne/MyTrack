// The Bad Habits module's outside effects: its notifications (ids in habitIds) and the home-screen widget data.
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:home_widget/home_widget.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/system.dart';

import 'logic.dart';
import 'tabs.dart' show iconOf;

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

/// Rebuilds every habit notification and pushes fresh state to the widgets.
/// Called after any change, so nothing here has to be incremental.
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
  await cancelRange(habitIds);
  final exact = await android?.canScheduleExactNotifications() ?? false;
  Future<void> at(int id, int when, String title, String body, int habitId) => notes.zonedSchedule(
    id: id,
    scheduledDate: tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, when),
    notificationDetails: _details,
    androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
    title: title,
    body: body,
    payload: habitId < 0 ? null : 'mytrack://open?id=$habitId',
  );

  for (final v in views) {
    final t = v.target, last = v.habit.slips.last, name = v.habit.name;
    if (t == null) continue;
    if (prefs['passAlert']! && last + t + 1000 > now) {
      await at(
        v.habit.id * 4 + 1,
        last + t + 1000,
        '$name: interval beaten',
        'You passed ${fmt(t)}. Every minute from here raises the next bar.',
        v.habit.id,
      );
    }
    if (prefs['nearAlert']! && last + t - 30 * minute > now) {
      await at(
        v.habit.id * 4 + 2,
        last + t - 30 * minute,
        '$name: 30 min to go',
        'Hold on — 30 more minutes beats your ${v.barName} (${fmt(t)}).',
        v.habit.id,
      );
    }
  }

  if (prefs['summary']! && habits.isNotEmpty) {
    // ponytail: a week of precomputed summaries; fine because any slip reschedules them all.
    final today = DateTime.now();
    for (var d = 0; d < 8; d++) {
      final when = DateTime(today.year, today.month, today.day + d, 9).millisecondsSinceEpoch;
      if (when <= now) continue;
      final (beat, pass, fail) = summaryAt(habits, when, best: best);
      await at(
        1000000 + d,
        when,
        'Daily summary',
        '$beat/${habits.length} beating their ${best ? 'best' : 'last interval'}. Last 24h: $pass passed, $fail failed.',
        -1,
      );
    }
  }
}
