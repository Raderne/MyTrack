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
    // A break counts as missed after 30 min, so its reminder goes too: ignored ones don't pile up in the tray.
    timeoutAfter: 30 * 60 * 1000,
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

/// A reminder's id, the same every resync so an unchanged one is left alone (see [syncRange]): its minute, times 3
/// kinds (0 the break, 1 its follow-up, 2 a snooze). Minutes wrap after ~10 years; the window is 8 days.
int breakId(int when, int kind) => breakIds.$1 + (when ~/ minute) % ((breakIds.$2 - breakIds.$1) ~/ 3) * 3 + kind;

/// Every break in the coming week that isn't logged, paused or over, plus the "repeat if ignored" follow-ups and a
/// pending snooze. Opening the app (any tapped reminder does) rolls the week forward. Pure, so it's testable.
List<({int id, int when, int slot, String title, String body})> planBreaks(Desk d, int now) {
  final p = d.prefs, s = d.sched, logged = {for (final b in d.log) b.at};
  String body(int slot) {
    final (_, ms) = d.slotAt(slot) ?? (null, <Move>[]);
    return '${s.every} min at the desk. ${breakMin(ms)} min: ${moveList(ms).toLowerCase()}.';
  }

  final plan = <({int id, int when, int slot, String title, String body})>[
    if (p['snoozeAt']! > now)
      (
        id: breakId(p['snoozeAt']!, 2),
        when: p['snoozeAt']!,
        slot: p['snoozeSlot']!,
        title: 'Time to stand up',
        body: body(p['snoozeSlot']!),
      ),
  ];
  final t = DateTime.fromMillisecondsSinceEpoch(now);
  for (var k = 0; k < 8; k++) {
    for (final slot in s.slotsOn(DateTime(t.year, t.month, t.day + k))) {
      final ms = slot.millisecondsSinceEpoch;
      if (ms <= now || ms < p['pausedUntil']! || logged.contains(ms) || ms == p['snoozeSlot']) continue;
      if (plan.length >= _cap) return plan;
      plan.add((id: breakId(ms, 0), when: ms, slot: ms, title: 'Time to stand up', body: body(ms)));
      if (p['repeat'] == 1 && plan.length < _cap) {
        final f = ms + 5 * minute;
        plan.add((id: breakId(f, 1), when: f, slot: ms, title: 'Still sitting?', body: body(ms)));
      }
    }
  }
  return plan;
}

/// Brings the scheduled break reminders in line with [planBreaks], touching only what changed.
Future<void> syncBreaks(Desk d) async {
  if (!systemReady) return;
  final p = d.prefs, vibrate = p['vibrate'] == 1, fullScreen = p['fullScreen'] == 1;
  final details = _details(vibrate: vibrate, fullScreen: fullScreen);
  final exact = await android?.canScheduleExactNotifications() ?? false;
  final mode = exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;
  await syncRange(breakIds, [
    for (final b in planBreaks(d, DateTime.now().millisecondsSinceEpoch))
      // The #fragment carries what the plugin doesn't report back (time, channel, full screen, exactness, t: expires);
      // links ignore it.
      if ('mytrack://break?at=${b.slot}#${b.when}.${vibrate ? 1 : 0}${fullScreen ? 1 : 0}${exact ? 1 : 0}t'
          case final payload)
        (
          id: b.id,
          title: b.title,
          body: b.body,
          payload: payload,
          schedule: () => notes.zonedSchedule(
            id: b.id,
            scheduledDate: tz.TZDateTime.fromMillisecondsSinceEpoch(tz.UTC, b.when),
            notificationDetails: details,
            androidScheduleMode: mode,
            title: b.title,
            body: b.body,
            payload: payload,
          ),
        ),
  ]);
}
