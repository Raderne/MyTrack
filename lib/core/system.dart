// The app's one notification plugin and its deep links, shared by every module.
// Each module schedules only inside its own id range (below) and clears only that range,
// so one module's resync never wipes another's reminders.
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:home_widget/home_widget.dart';

final notes = FlutterLocalNotificationsPlugin();
AndroidFlutterLocalNotificationsPlugin? get android =>
    notes.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

/// Notification ids per module: `[start, end)`. New modules take the next free range.
const habitIds = (0, 1 << 24), breakIds = (1 << 24, 2 << 24);

/// False until [initSystem] has run; modules skip scheduling before that.
var systemReady = false;

/// [onOpen] gets the `mytrack://…` payload of a tapped notification or home-screen widget.
/// A tapped notification button arrives as the payload plus `action=<button id>`.
Future<void> initSystem(void Function(Uri) onOpen) async {
  void open(String? s, [String? action]) {
    if (s == null) return;
    final u = Uri.parse(s);
    onOpen(action == null ? u : u.replace(queryParameters: {...u.queryParameters, 'action': action}));
  }

  await notes.initialize(
    settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
    onDidReceiveNotificationResponse: (r) => open(r.payload, r.actionId),
  );
  final launch = await notes.getNotificationAppLaunchDetails();
  if (launch?.didNotificationLaunchApp ?? false) {
    open(launch!.notificationResponse?.payload, launch.notificationResponse?.actionId);
  }

  HomeWidget.widgetClicked.listen((u) => open(u?.toString()));
  open((await HomeWidget.initiallyLaunchedFromHomeWidget())?.toString());

  await android?.requestNotificationsPermission();
  await checkFullScreen();
  systemReady = true;
}

/// Cancels every scheduled and shown notification whose id is in [range].
Future<void> cancelRange((int, int) range) async {
  final (lo, hi) = range;
  final ids = {
    for (final p in await notes.pendingNotificationRequests()) p.id,
    for (final a in await notes.getActiveNotifications()) ?a.id,
  };
  for (final id in ids) {
    if (id >= lo && id < hi) await notes.cancel(id: id);
  }
}

const _lock = MethodChannel('mytrack/lock');

/// Lets the current screen show over the lock screen (an alarm-style reminder). Turn it off again when it closes,
/// or the whole app would open without unlocking.
Future<void> showOverLock(bool on) => _lock.invokeMethod('showWhenLocked', on).catchError((Object _) => null);

/// Whether Android lets the app's notifications open full screen. Since Android 14 that's a per-app switch the
/// person grants in Settings (Play only pre-grants alarm and calling apps). Rechecked whenever the app comes back.
final fullScreenOk = ValueNotifier(true);
AppLifecycleListener? _resume;

Future<void> checkFullScreen() async {
  _resume ??= AppLifecycleListener(onResume: checkFullScreen);
  fullScreenOk.value = await _lock.invokeMethod<bool>('canFullScreen').catchError((Object _) => true) ?? true;
}

/// Opens Android's "Full-screen notifications" switch for the app; [fullScreenOk] updates on the way back.
Future<void> askFullScreen() =>
    android?.requestFullScreenIntentPermission().catchError((Object _) => null) ?? Future.value();

const _sound = MethodChannel('mytrack/sound');

/// A short beep on the media volume; [long] for the last one of a countdown.
Future<void> beep({bool long = false}) => _sound.invokeMethod('beep', long ? 450 : 120).catchError((Object _) => null);
