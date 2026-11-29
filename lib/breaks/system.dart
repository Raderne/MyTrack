// Desk Breaks' outside effects: its reminders, all inside breakIds. Rebuilt from scratch on every change.
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/system.dart';
import 'logic.dart';
import 'store.dart';

// Android fixes vibration per channel once it's created, so the "Vibrate" setting picks one of two channels.
NotificationDetails _details({required bool vibrate, required bool fullScreen}) => NotificationDetails(
  android: AndroidNotificationDetails(
    vibrate ? 'breaks' : 'breaks_quiet',
    vibrate ? 'Desk breaks' : 'Desk breaks (silent)',
    channelDescription: 'Reminders to get up and move',
    importance: Importance.high,
    priority: Priority.high,
    playSound: false,
    enableVibration: vibrate,
    category: AndroidNotificationCategory.alarm,
    fullScreenIntent: fullScreen,
    color: const Color(0xFF9184D9),
    // ponytail: every button opens the app (showsUserInterface); handling them in the background would need its
    // own isolate with database access.
    actions: const [
      AndroidNotificationAction('start', 'Start', showsUserInterface: true),
      AndroidNotificationAction('snooze', 'Snooze 10 min', showsUserInterface: true),
      AndroidNotificationAction('done', 'Done already', showsUserInterface: true),
    ],
  ),
);

/// At most this many pending reminders; Android caps an app at 500 alarms and Bad Habits needs some too.
const _cap = 150;

/// Schedules every break in the coming week that isn't logged, paused or over, plus the "repeat if ignored"
/// follow-ups and a pending snooze. Opening the app (any tapped reminder does) rolls the week forward.
Future<void> syncBreaks(Desk d) async {
  if (!systemReady) return;
  await cancelRange(breakIds);
  final now = DateTime.now().millisecondsSinceEpoch, p = d.prefs, s = d.sched;
  final details = _details(vibrate: p['vibrate'] == 1, fullScreen: p['fullScreen'] == 1);
  final exact = await android?.canScheduleExactNotifications() ?? false;
  final logged = {for (final b in d.log) b.at};
  var id = breakIds.$1;

  Future<void> at(int when, int slot, String title, String body) => notes.zonedSchedule(
    id: id++,
    scheduledDate: tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, when),
    notificationDetails: details,
    androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
    title: title,
    body: body,
    payload: 'mytrack://break?at=$slot',
  );

  String body(int slot) {
    final (_, ms) = d.slotAt(slot) ?? (null, <Move>[]);
    return '${s.every} min at the desk. ${breakMin(ms)} min: ${moveList(ms).toLowerCase()}.';
  }

  if (p['snoozeAt']! > now) await at(p['snoozeAt']!, p['snoozeSlot']!, 'Time to stand up', body(p['snoozeSlot']!));

  final t = DateTime.now();
  for (var k = 0; k < 8 && id - breakIds.$1 < _cap; k++) {
    for (final slot in s.slotsOn(DateTime(t.year, t.month, t.day + k))) {
      final ms = slot.millisecondsSinceEpoch;
      if (ms <= now || ms < p['pausedUntil']! || logged.contains(ms) || ms == p['snoozeSlot']) continue;
      if (id - breakIds.$1 >= _cap) break;
      await at(ms, ms, 'Time to stand up', body(ms));
      if (p['repeat'] == 1) await at(ms + 5 * minute, ms, 'Still sitting?', body(ms));
    }
  }
}
