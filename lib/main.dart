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
  for (final w in [FontWeight.w400, w5, w6, w7, w8, w9]) {
    GoogleFonts.archivo(fontWeight: w); // starts loading it; ts() then finds it by name
  }
  runApp(
    MaterialApp(
      title: 'MyTrack',
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      navigatorKey: nav,
      scaffoldMessengerKey: messenger,
      // Around every page, so one that changes it (a slip's result) gives it back on closing.
      builder: (_, child) => AnnotatedRegion(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: bar,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: child!,
      ),
      home: const Shell(),
    ),
  );
}

/// What Material's own pieces (dialogs, sheets, snackbars, time pickers) look like.
final appTheme = ThemeData(
  brightness: Brightness.dark,
  scaffoldBackgroundColor: bg,
  colorScheme: ColorScheme.dark(primary: lilac.bright, onPrimary: ink, surface: surface, onSurface: text, error: fail),
  fontFamily: archivo(FontWeight.w400),
  splashFactory: InkSparkle.splashFactory,
  dialogTheme: DialogThemeData(
    backgroundColor: surface,
    titleTextStyle: ts(22, w: w8, c: text, ls: -0.01, h: 1.15),
    contentTextStyle: ts(16, c: n300, h: 1.45),
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: surface,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(36))),
  ),
  snackBarTheme: SnackBarThemeData(
    backgroundColor: text,
    contentTextStyle: ts(16, w: w5, c: ink),
    actionTextColor: lilac.fill,
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: lilac.bright,
      textStyle: ts(16, w: w7),
    ),
  ),
);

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
    Future.wait([
      for (final m in modules) m.init(),
      initBackup(),
      Future.delayed(splashTime),
      // Only the first launch downloads the font; offline it falls back to the phone's own.
      GoogleFonts.pendingFonts().timeout(const Duration(seconds: 3)).catchError((_) => <void>[]),
    ]).then((_) {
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
    // Shared tabs are white; a module's tab lights up in its own colour.
    final items = [
      (Ph.clock, PhFill.clock, 'Today', text),
      for (final m in modules) (m.icon, m.iconOn, m.tab, m.tone.bright),
      (Ph.user, PhFill.user, 'You', text),
    ];
    return ListenableBuilder(
      // Every module's store ticks or changes here, so whichever tab is up stays live.
      listenable: Listenable.merge([tab, for (final m in modules) m.store, appVersion, updateStatus]),
      builder: (context, _) {
        final i = tab.value;
        return Scaffold(
          body: KeyedSubtree(
            key: ValueKey(i), // each tab starts at its own top
            child: switch (i) {
              0 => _today(context),
              _ when i <= modules.length => Toned(modules[i - 1].tone, child: modules[i - 1].page(context)),
              _ => _you(context),
            },
          ),
          bottomNavigationBar: Material(
            color: bar,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Row(
                  children: [
                    for (final (k, (off, on, label, color)) in items.indexed)
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => tab.value = k,
                          child: Semantics(
                            selected: i == k,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  width: 60,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: i == k ? color : color.withValues(alpha: 0),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(i == k ? on : off, size: 24, color: i == k ? ink : n500),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  label,
                                  style: ts(13, w: i == k ? w7 : w5, c: i == k ? text : n500),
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

  /// Every module's blocks for today, things to act on first.
  Widget _today(BuildContext context) {
    final pieces = [for (final m in modules) ...?m.today?.call(context)];
    return BlockPage(
      head: pageTitle(
        'Today',
        trailing: Text(dayLabel(DateTime.now()), style: ts(15, w: w5)),
      ),
      blocks: [
        for (final r in TodayRank.values)
          for (final (rank, b) in pieces)
            if (rank == r) b,
      ],
    );
  }

  /// Every module's stats, then a row to each settings page.
  Widget _you(BuildContext context) {
    void open(WidgetBuilder b) => Navigator.push(context, MaterialPageRoute<void>(builder: b));
    return BlockPage(
      head: pageTitle('You'),
      blocks: [
        for (final m in modules) ...?m.stats?.call(context),
        Block.sheet(
          pad: const EdgeInsets.fromLTRB(24, 10, 24, 16),
          child: lined([
            for (final m in modules)
              if (m.settings case (final label, final b)?) LinkRow(label, onTap: () => open(b)),
            LinkRow('Backup and restore', onTap: () => open((_) => BackupPage(modules))),
            LinkRow(
              'App updates',
              value: appVersion.value.split(' ').first,
              sub: updateStatus.value,
              onTap: () => latest != null ? showUpdate(context) : checkForUpdate(),
            ),
          ]),
        ),
      ],
    );
  }
}

// The launcher icon's own indigo, kept so the mark matches it.
const _mark = [Color(0xFF4C5397), Color(0xFF262A60)], _glow = Color(0xFF353B80);
const _bars = [(21.0, Color(0xFF5D5294)), (37.0, Color(0xFF968AE0)), (58.0, Color(0xFFE7E5FE))];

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
        colors: _mark,
        stops: [0, 0.7],
      ),
      border: Border.all(color: _bars[0].$2),
      boxShadow: [BoxShadow(color: _glow, blurRadius: 60 * s)],
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final (h, c) in _bars)
          Container(
            width: 15 * s,
            height: h * s,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(5 * s),
              boxShadow: h == 58 ? [BoxShadow(color: _bars[1].$2, blurRadius: 14 * s)] : null,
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
                style: ts(36, w: w9, ls: -0.035, c: text),
              ),
              const SizedBox(height: 4),
              Text(
                'Make every gap longer.',
                style: ts(17, w: w5, c: n400),
              ),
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
                      LinearProgressIndicator(value: v, minHeight: 4, color: lilac.bright, backgroundColor: n800),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
