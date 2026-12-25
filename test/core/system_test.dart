import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mytrack/core/system.dart';

// syncRange against a fake notification plugin: it must touch only what changed, and only in its own range.
void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
  final pending = <int, Map<String, Object?>>{}, shown = <int>{}, calls = <String>[];

  setUp(() {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    pending.clear();
    shown.clear();
    calls.clear();
    messenger.setMockMethodCallHandler(plugin, (c) async {
      switch (c.method) {
        case 'pendingNotificationRequests':
          return pending.values.toList();
        case 'getActiveNotifications':
          return [
            for (final id in shown) {'id': id},
          ];
        case 'canScheduleExactNotifications':
          return true;
        case 'cancel':
          final id = (c.arguments as Map)['id'] as int;
          calls.add('cancel $id');
          pending.remove(id);
          shown.remove(id);
        case 'zonedSchedule':
          final a = c.arguments as Map, id = a['id'] as int;
          calls.add('schedule $id');
          pending[id] = {'id': id, 'title': a['title'], 'body': a['body'], 'payload': a['payload']};
      }
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(plugin, null));

  final soon = DateTime.now().millisecondsSinceEpoch + 3600000;
  Planned at(int id, int when) => (
    id: id,
    when: when,
    title: 't',
    body: 'b',
    link: 'mytrack://open?id=$id',
    tag: '',
    details: const NotificationDetails(android: AndroidNotificationDetails('c', 'c')),
  );

  test('schedules what is new, leaves the same alone, moves what changed, drops the rest', () async {
    await syncRange(habitIds, [at(1, soon), at(2, soon)]);
    expect(calls, ['schedule 1', 'schedule 2']);
    expect(Uri.parse(pending[1]!['payload'] as String).queryParameters, {'id': '1'}); // the fragment stays out of it

    calls.clear();
    await syncRange(habitIds, [at(1, soon), at(2, soon)]);
    expect(calls, isEmpty);

    await syncRange(habitIds, [at(1, soon + 1000)]); // same words, new time
    expect(calls, ['cancel 2', 'schedule 1']);
  });

  test('clears a fired notification whose id is wanted again', () async {
    shown.add(1); // "interval beaten" still in the tray when the next slip reuses its id
    await syncRange(habitIds, [at(1, soon)]);
    expect(calls, ['cancel 1', 'schedule 1']);
  });

  test("never touches another module's range", () async {
    shown.add(breakIds.$1);
    pending[breakIds.$1 + 1] = {'id': breakIds.$1 + 1, 'title': 't', 'body': 'b', 'payload': ''};
    await syncRange(habitIds, []);
    expect(calls, isEmpty);
  });
}
