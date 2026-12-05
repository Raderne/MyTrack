import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'breaks/breaks.dart';
import 'core/backup.dart';
import 'core/format.dart';
import 'core/module.dart';
import 'core/ph.dart';
import 'core/system.dart';
import 'core/theme.dart';
import 'core/update.dart';
import 'core/widgets.dart';
import 'habits/habits.dart';

/// Every module in the app, in bottom-bar order. Add a new one here; never by editing another module.
final modules = <Module>[habitsModule, breaksModule];

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: bg,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(
    MaterialApp(
      title: 'MyTrack',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: bg,
        colorScheme: const ColorScheme.dark(primary: accent, surface: surface, onSurface: text, error: fail),
        fontFamily: GoogleFonts.inter().fontFamily,
        splashFactory: InkSparkle.splashFactory,
      ),
      navigatorKey: nav,
      scaffoldMessengerKey: messenger,
      home: const Shell(),
    ),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  var splash = true;

  @override
  void initState() {
    super.initState();
    // Splash stays up for its full [splashTime] and until every module has loaded its data.
    Future.wait([for (final m in modules) m.init(), initBackup(), Future.delayed(splashTime)]).then((_) {
      setState(() => splash = false);
      initSystem(openUri).then((_) {
        for (final m in modules) {
          m.sync();
        }
      });
      checkForUpdate().then((r) {
        if (r != null) {
          messenger.currentState?.showSnackBar(
            SnackBar(
              content: Text('MyTrack ${r.version} is available'),
              action: SnackBarAction(label: 'Update', onPressed: () => showUpdate(nav.currentState!.overlay!.context)),
              duration: const Duration(seconds: 8),
            ),
          );
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedSwitcher(duration: const Duration(milliseconds: 300), child: splash ? const Splash() : const AppShell());
}

final nav = GlobalKey<NavigatorState>();
final messenger = GlobalKey<ScaffoldMessengerState>();

/// The bottom-bar tab on screen: 0 is Today, then one per module, then You.
final tab = ValueNotifier(0);

/// Deep links from notifications and widgets (`mytrack://…`); the first module that knows the link takes it,
/// and its tab comes up underneath whatever it opened.
void openUri(Uri u) {
  final ctx = nav.currentState?.overlay?.context;
  if (ctx == null) return;
  for (final (i, m) in modules.indexed) {
    if (m.open(ctx, u)) {
      tab.value = i + 1;
      return;
    }
  }
}

/// The one app: Today, a tab per module, You — and the bottom bar between them.
class AppShell extends StatefulWidget {
  const AppShell({super.key});
  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  @override
  void initState() {
    super.initState();
    showModule = (m) => tab.value = modules.indexOf(m) + 1;
  }

  @override
  Widget build(BuildContext context) {
    final items = [
      (Ph.clock, PhFill.clock, 'Today'),
      for (final m in modules) (m.icon, m.iconOn, m.tab),
      (Ph.gearSix, PhFill.gearSix, 'You'),
    ];
    return ListenableBuilder(
      // Every module's store ticks or changes here, so whichever tab is up stays live.
      listenable: Listenable.merge([
        tab,
        for (final m in modules) m.store,
        appVersion,
        updateStatus,
        lastBackup,
        undoUntil,
      ]),
      builder: (context, _) {
        final i = tab.value;
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: switch (i) {
              0 => _today(context),
              _ when i <= modules.length => modules[i - 1].page(context),
              _ => _you(context),
            },
          ),
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
              color: bg,
              border: Border(top: BorderSide(color: n900)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: 62,
                child: Row(
                  children: [
                    for (final (k, (off, on, label)) in items.indexed)
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => tab.value = k,
                          child: Semantics(
                            selected: i == k,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(i == k ? on : off, size: 22, color: i == k ? a300 : n500),
                                const SizedBox(height: 3),
                                Text(
                                  label,
                                  style: ts(11, w: w5, c: i == k ? a300 : n500),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Every module's pieces of today, things to act on first.
  Widget _today(BuildContext context) {
    final pieces = [
      for (final m in modules)
        if (m.today != null) ...m.today!(context),
    ];
    return page([
      pageTitle(dayLabel(DateTime.now()), 'Today'),
      for (final r in TodayRank.values)
        for (final (rank, w) in pieces)
          if (rank == r) w,
    ]);
  }

  /// Every module's stats, then every module's settings, then the app's own.
  Widget _you(BuildContext context) => page([
    pageTitle('Stats and settings', 'You'),
    for (final m in modules)
      if (m.stats != null) ...[groupLabel(m.name), ...m.stats!(context)],
    for (final m in modules)
      if (m.settings != null) ...[groupLabel('${m.name} settings'), ...m.settings!(context)],
    groupLabel('Backup'),
    ...backupSection(context, modules),
    groupLabel('App'),
    Card2(
      pad: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(
        children: [
          _InfoRow('Version', appVersion.value.isEmpty ? '—' : appVersion.value),
          const FadeRule(),
          InkWell(
            onTap: () => latest != null ? showUpdate(context) : checkForUpdate(),
            child: _InfoRow('Check for updates', updateStatus.value, icon: Ph.arrowsClockwise),
          ),
        ],
      ),
    ),
  ]);
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.sub, {this.icon});
  final String label, sub;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 13),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: ts(13.5, w: w5)),
              const SizedBox(height: 1),
              Text(sub, style: ts(11.5, c: latest != null && icon != null ? a300 : n500)),
            ],
          ),
        ),
        if (icon != null) Icon(icon, size: 18, color: n500),
      ],
    ),
  );
}

/// The launcher mark: three bars, each taller than the last. [s] scales from the 112px splash size.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.s = 1});
  final double s;
  @override
  Widget build(BuildContext context) => Container(
    width: 112 * s,
    height: 112 * s,
    padding: EdgeInsets.fromLTRB(26 * s, 0, 26 * s, 27 * s),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(32 * s),
      gradient: const LinearGradient(
        begin: Alignment(-0.5, -0.87),
        end: Alignment(0.5, 0.87),
        colors: [sectionGhost, section],
        stops: [0, 0.7],
      ),
      border: Border.all(color: a700),
      boxShadow: [BoxShadow(color: sectionGlow, blurRadius: 60 * s)],
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final (h, c) in [(21.0, a700), (37.0, a500), (58.0, a200)])
          Container(
            width: 15 * s,
            height: h * s,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(5 * s),
              boxShadow: c == a200 ? [BoxShadow(color: a500, blurRadius: 14 * s)] : null,
            ),
          ),
      ],
    ),
  );
}

/// How long the splash shows at least. It used to be 1.8 s, longer than loading takes; it only needs to not flash.
const splashTime = Duration(milliseconds: 600);

class Splash extends StatelessWidget {
  const Splash({super.key});
  @override
  Widget build(BuildContext context) => SizedBox.expand(
    // AnimatedSwitcher would otherwise shrink it to its content
    child: Material(
      color: bg,
      child: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.1),
            radius: 0.9,
            colors: [section, Color(0x00262A60)],
            stops: [0, 0.7],
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppMark(),
                const SizedBox(height: 22),
                Text(
                  'MyTrack',
                  style: ts(30, w: w5, ls: -0.025, c: text),
                ),
                const SizedBox(height: 4),
                Text('Make every gap longer.', style: ts(13, c: n400)),
              ],
            ),
            Positioned(
              bottom: 56,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(1),
                child: SizedBox(
                  width: 120,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: splashTime,
                    builder: (_, v, _) =>
                        LinearProgressIndicator(value: v, minHeight: 2, color: accent, backgroundColor: n800),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
