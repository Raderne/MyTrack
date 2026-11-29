import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sqflite/sqflite.dart';

import 'breaks/breaks.dart';
import 'core/module.dart';
import 'core/ph.dart';
import 'core/system.dart';
import 'core/theme.dart';
import 'core/update.dart';
import 'habits/habits.dart';

/// Every module in the app. Add a new one here; never by editing another module.
final modules = <Module>[habitsModule, breaksModule];

/// The module on screen. Remembered across launches in a one-line file next to the databases.
final current = ValueNotifier(0);
Future<File> get _lastFile async => File('${await getDatabasesPath()}/last_module');

void selectModule(int i) {
  if (i == current.value) return;
  current.value = i;
  _lastFile.then((f) => f.writeAsString(modules[i].name)).catchError((Object _) => File(''));
}

Future<void> _restoreModule() async {
  try {
    final name = await (await _lastFile).readAsString();
    current.value = modules.indexWhere((m) => m.name == name).clamp(0, modules.length - 1);
  } catch (_) {} // first launch: no file yet
}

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
    // Splash stays up for its full 1.8s and until every module has loaded its data.
    openSwitcher = showSwitcher;
    Future.wait([
      for (final m in modules) m.init(),
      _restoreModule(),
      Future.delayed(const Duration(milliseconds: 1800)),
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
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: current,
    builder: (_, i, _) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      child: splash ? const Splash() : KeyedSubtree(key: ValueKey(i), child: modules[i].home()),
    ),
  );
}

final nav = GlobalKey<NavigatorState>();
final messenger = GlobalKey<ScaffoldMessengerState>();

/// Deep links from notifications and widgets (`mytrack://…`); the first module that knows the link takes it,
/// and comes on screen underneath whatever it opened.
void openUri(Uri u) {
  final ctx = nav.currentState?.overlay?.context;
  if (ctx == null) return;
  for (final (i, m) in modules.indexed) {
    if (m.open(ctx, u)) return selectModule(i);
  }
}

/// The bottom sheet listing every module; a module opens it from its header via [openSwitcher].
void showSwitcher(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: surface,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Switch module', style: ts(16, w: w5)),
          const SizedBox(height: 14),
          for (final (i, m) in modules.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            Material(
              color: i == current.value ? a900 : Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: i == current.value ? accent : n800),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  Navigator.pop(c);
                  selectModule(i);
                },
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: i == current.value ? a800 : a900,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(m.icon ?? Ph.chartBar, size: 21, color: a200),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.name, style: ts(14, w: w5)),
                            if (m.status != null) Text(m.status!(), style: ts(11.5, c: n400)),
                          ],
                        ),
                      ),
                      Icon(i == current.value ? Ph.check : Ph.caretRight, size: 16, color: a300),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  ),
);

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
                    duration: const Duration(milliseconds: 1800),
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
